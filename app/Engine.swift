// Engine.swift: record, play, the slots and the keys. macro.lua ported.
// One event tap writes down keys, clicks, drags and scrolls with the time between them; the moment it stops, the
// recording is written down as a script (Script.fromEvents). The player runs a script on its own thread through the
// host below, which posts the clicks and keys; Sleep sleeps that thread, and the stop key makes the next host call
// throw, so a loop with no Sleep is still stopped (the interpreter calls sleep(0) every few hundred statements).
import AppKit
import ApplicationServices
import Combine
import IOKit.hid

let REDC = NSColor(srgbRed: 0.95, green: 0.2, blue: 0.2, alpha: 1)
let GREENC = NSColor(srgbRed: 0x33/255.0, green: 0xD1/255.0, blue: 0x7A/255.0, alpha: 1)
let ONC = NSColor(srgbRed: 0xE9/255.0, green: 0x85/255.0, blue: 0x3B/255.0, alpha: 1)          // v64: on, playing (= Color.on)
let IDLEC = NSColor(srgbRed: 0xA5/255.0, green: 0x99/255.0, blue: 0x8A/255.0, alpha: 1)        // v64: off (= Color.idle)
let GREYC = NSColor(white: 0.6, alpha: 1)

final class Engine: ObservableObject {
    static let shared = Engine()
    let settings = Settings()
    var quick = QuickKeys(file: DIR + "/quick.json", read: { Macros.read($0).text })      // v59: the 16 keypad keys
    let history = History(dir: Engine.HIST_DIR, rawDir: REC_DIR, read: { Macros.read($0).text })      // v63
    @Published var recording = false { didSet { KeyRemap.shared.recording = recording } }
    @Published var playing = false
    @Published var activeRuns: [RunningMacro] = []
    var quickOpen: String?                     // v64: the quick key whose own copy (its macro is deleted) stands in the player
    @Published var current: String? { didSet { if current != nil { quickOpen = nil } } }      // the macro in the player; nil = the plain last recording
    @Published var note = ""                   // one line for the window and the status line
    @Published var lastError: (name: String, line: Int?, msg: String)?
    @Published var capturing: String?          // the action whose key is being caught
    @Published var tick = 0                    // anything on disk changed: the window reads again
    var text: String?                          // the script in the player
    var chosen = ""                            // v18: the macro shown in the window's drop-down (outlives .id(tick))
    var pending: String?                       // the name a New Macro recording is saved under
    var playName = ""
    struct RunningMacro: Identifiable {
        let id: Int
        let name: String
        let started: Date
        let usesInput: Bool
        let caller: Caller
        var state: String
        var source = ""                        // v41: what started it (visual trigger, api, inbox, slot key, dashboard ...)
    }
    private struct RunJob {
        let host: MacHost
        let usesInput: Bool
        let overrides: Int
    }
    private struct QueuedRun {
        let id: Int
        let text: String
        let name: String
        let by: Caller
        let source: String
        let done: ((Bool, String?, Int?) -> Void)?
    }

    // MARK: start and stop (ON and OFF)

    func start() {
        mkdirs(DIR, MAC_DIR, IMG_DIR)
        settings.load()
        quick.load(); quick.refresh()
        startHistory()                           // v63
        if let c = settings.current { _ = loadMacro(c, quiet: true) }
        armAutoRunKeys()
        KeyRemap.shared.onMacro = { [unowned self] n in
            if let t = self.settings.triggers[n] { self.hotkeyFired(n, t) }
        }
        KeyRemap.shared.onPad = { [unowned self] id in self.quickFired(id, alone: true) }       // v60
        bindKeys()
        PauseGate.shared.load()                  // v29: paused before a restart stays paused
        Inbox.shared.start()
        LockServer.shared.start()
        VisualTriggerWatch.shared.start()
    }
    func stop() {
        if recording { stopRecording() }
        if playing { stopPlaying() }
        capture.stop()
        InputCapture.shared.cancel()
        Hotkeys.shared.unbindAll()
        KeyRemap.shared.stopTap()               // v45: the keys are the Mac's again
        Inbox.shared.stop()
        LockServer.shared.stop(); InputLock.shared.off()
        VisualTriggerWatch.shared.stop()
        Overlay.shared.off(); Overlay.shared.spinKill()
    }
    func changed() { DispatchQueue.main.async { self.tick += 1 } }

    // MARK: a word for a moment, bottom middle (his request 6.9.2026); while recording or playing the line is theirs

    func say(_ t: String, _ c: NSColor = GREYC, _ secs: Double = 1.4) {
        DispatchQueue.main.async {
            self.note = t
            if self.recording || self.playing { return }
            Overlay.shared.show(t, c, for: secs)
        }
    }
    func sayWhilePlaying(_ t: String, _ secs: Double) {
        DispatchQueue.main.async {
            guard self.playing else { return self.say(t, GREYC, secs) }
            self.note = t
            Overlay.shared.show(t, ONC, for: secs) { [weak self] in
                guard let s = self, s.playing else { return }
                Overlay.shared.show("PLAY  " + s.playName, ONC)
            }
        }
    }
    // the star's colour: red while recording, green while playing (the Swift star listens if it can)
    func tint(_ c: String) {
        DistributedNotificationCenter.default().postNotificationName(.init("community.auroville.star.tint"), object: c, userInfo: nil, deliverImmediately: true)
    }

    // MARK: recording

    var tap: CFMachPort?
    var events: [RecEvent] = []
    let view = RecordingView()            // v8: the windows clicked in, for RECALIBRATE
    var t0 = 0.0
    static let KINDS: [CGEventType: String] = [
        .keyDown: "keyDown", .keyUp: "keyUp", .leftMouseDown: "leftMouseDown", .leftMouseUp: "leftMouseUp",
        .rightMouseDown: "rightMouseDown", .rightMouseUp: "rightMouseUp", .otherMouseDown: "otherMouseDown",
        .otherMouseUp: "otherMouseUp", .mouseMoved: "mouseMoved", .leftMouseDragged: "leftMouseDragged",
        .rightMouseDragged: "rightMouseDragged", .otherMouseDragged: "otherMouseDragged", .scrollWheel: "scrollWheel",
    ]

    // the keys that start and stop a recording are not part of it: record, stop, play, and any of their keys in the
    // first second, while the fingers are still coming off the chord (LESSONS 2)
    func isOurHotkey(_ code: Int, _ mods: [String], _ since: Double) -> Bool {
        for id in ["record", "stop", "play"] {
            guard let b = settings.keys[id], KeyMap.codes[b.key] == code else { continue }
            if sameMods(b.mods, mods.filter { $0 != "fn" }) || since < 1 { return true }
        }
        return false
    }

    func onEvent(_ type: CGEventType, _ e: CGEvent) {
        guard recording, let kind = Engine.KINDS[type] else { return }
        let t = Date().timeIntervalSince1970 - t0
        var ev = RecEvent(kind: kind, t: t, mods: KeyMap.mods(e.flags, fn: true))
        switch type {
        case .keyDown, .keyUp:
            let code = Int(e.getIntegerValueField(.keyboardEventKeycode))
            if isOurHotkey(code, ev.mods ?? [], t) { return }
            if type == .keyDown && e.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return }   // LESSONS 4
            ev.code = code
        case .scrollWheel:
            ev.dy = Double(e.getIntegerValueField(.scrollWheelEventPointDeltaAxis1))
            ev.dx = Double(e.getIntegerValueField(.scrollWheelEventPointDeltaAxis2))
            ev.x = e.location.x; ev.y = e.location.y
        default:
            ev.x = e.location.x; ev.y = e.location.y
            if kind.hasPrefix("other") { ev.button = Int(e.getIntegerValueField(.mouseEventButtonNumber)) }
            // v8: the window under the pointer, pictured before it is clicked (RECALIBRATE's view)
            if kind == "mouseMoved" || kind.hasSuffix("MouseDown") { view.pointer(e.location, click: kind.hasSuffix("MouseDown")) }
        }
        events.append(ev)
    }

    /// v66: the name of a macro that has none yet
    func untitled() -> String { Macros.untitled(history.rows.map(\.name)) }

    func startRecording() {
        if playing { stopPlaying() }
        guard tap == nil else { return }
        if let p = pending, Macros.exists(p) { pending = nil }          // v66: the name was given a while ago and is taken by now: never over it
        var mask: CGEventMask = 0
        for t in Engine.KINDS.keys { mask |= 1 << t.rawValue }
        let cb: CGEventTapCallBack = { _, type, e, ref in
            let me = Unmanaged<Engine>.fromOpaque(ref!).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let t = me.tap { CGEvent.tapEnable(tap: t, enable: true) }
            } else { me.onEvent(type, e) }
            return Unmanaged.passUnretained(e)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                        eventsOfInterest: mask, callback: cb, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            say("cannot listen to the keyboard: allow Input Monitoring for Macro Recorder (Mantra)", GREYC, 5)
            pending = nil
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        tap = t
        events = []; t0 = Date().timeIntervalSince1970
        view.reset()
        // the window under the pointer now is pictured at once (the first click may come before any move)
        view.pointer(CGEvent(source: nil)?.location ?? .zero, click: false)
        recording = true
        Overlay.shared.show("REC" + (pending.map { "  " + $0 } ?? ""), REDC)
        tint("red")
    }

    @discardableResult func stopRecording() -> Int {
        recording = false
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        tap = nil
        Overlay.shared.off(); tint("")
        // the chord pressed to stop is not part of it: our keys at the very end are dropped
        let ours = Set(["record", "stop", "play"].compactMap { settings.keys[$0].flatMap { KeyMap.codes[$0.key] } })
        while let l = events.last, l.kind == "keyDown" || l.kind == "keyUp", ours.contains(l.code ?? -1) { events.removeLast() }
        mkdirs(DIR, REC_DIR)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let ended = Date(), recorded = f.string(from: ended)
        // v63: two recordings in one minute no longer share a file
        let base = Macros.croName(ended)
        var raw = base, nth = 2
        while has(REC_DIR + "/" + raw + ".json") { raw = base + " (\(nth))"; nth += 1 }
        var rawKept = false
        // the raw events are kept by date, always; the macro itself is a script
        let enc = JSONEncoder()
        if let evd = try? enc.encode(events), let evj = try? JSONSerialization.jsonObject(with: evd),
           let d = try? JSONSerialization.data(withJSONObject: ["version": 1, "recorded": recorded, "events": evj]) {
            try? d.write(to: URL(fileURLWithPath: LAST_JSON))
            rawKept = (try? d.write(to: URL(fileURLWithPath: REC_DIR + "/" + raw + ".json"), options: .atomic)) != nil
        }
        // v72: it is a macro of the Library at once, under its name or the next free Untitled Macro; nothing recorded, nothing made
        let named = pending, name = named ?? (events.isEmpty ? nil : untitled())
        let title = (pending ?? "last recording") + ", recorded " + recorded
        let t = Script.fromEvents(events, keyNames: KeyMap.names,
                                  header: [title, "Edit freely: Click x, y  ·  Send \"text\"  ·  Sleep ms  ·  ClickImage \"button.png\""],
                                  recordMousePaths: settings.recordMousePaths,
                                  minMouseMovement: settings.minMouseMovement,
                                  mouseSensitivity: settings.mouseSensitivity,
                                  combineText: settings.combineText,
                                  minWaitMs: settings.minWaitMs)
        _ = writeText(LAST_AHK, t)
        text = t; quickOpen = nil
        let refused = name.flatMap { Macros.write($0, t) }
        // v63: its row: the date, the length, the raw events; a macro that could not be written comes in from the row at the next start
        let row = events.isEmpty ? nil : history.add(name: name ?? "", recorded: ended, seconds: ended.timeIntervalSince1970 - t0, text: t,
                                                     macro: refused == nil ? name : nil, raw: rawKept ? raw + ".json" : nil)
        pending = nil
        settings.historyRow = refused == nil ? nil : row
        if let n = name, refused == nil {
            current = n
            let slot = named == nil ? nil : Slots.autoPlace(&settings.slots, n)          // a slot is for a macro he named
            say(slot.map { "saved \(n)  in slot \($0)" } ?? "in the Library: " + n, GREENC, 2)
            view.store(n) { [weak self] v in if v != nil { self?.changed() } }
        } else {
            current = nil
            say(refused.map { $0 + (row == nil ? "" : ": it stays in the player") } ?? "nothing recorded", refused == nil ? GREYC : ORANGEC, refused == nil ? 1.4 : 5)
        }
        settings.current = current; settings.save()
        changed()
        return events.count
    }
    func toggleRecording() { recording ? { _ = stopRecording() }() : startRecording() }

    // MARK: macros

    /// v67: what he typed in the window a moment ago is in its file before a macro is read, played or renamed
    func flushWindow() { if Thread.isMainThread { _ = UIBridge.shared.flush?() } }
    func loadMacro(_ n: String, quiet: Bool = false) -> Bool {
        flushWindow()
        let r = Macros.read(n)
        guard let t = r.text else { if !quiet { say(r.why, GREYC, 2) }; return false }
        if !recording { pending = nil }                          // v66: the name of an empty new macro goes with it
        text = t; current = n; settings.current = n; settings.save()
        if !quiet { say("in the player: " + n) }
        changed(); return true
    }
    // a new macro with its name: record until the record key, saved under that name
    func newMacroNamed(_ s: String) {
        if recording { stopRecording() }
        if playing { stopPlaying() }
        var n = Macros.clean(s); if n.isEmpty { n = untitled() }
        if Macros.exists(n) { return say("there is already a macro called " + n, GREYC, 2) }
        pending = n; startRecording()
    }
    // the New Macro key: a box asks the name
    func newMacro() {
        if recording { stopRecording() }
        if playing { stopPlaying() }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "New macro"
        a.informativeText = "Name it, then press \(keyLabel(settings.keys["record"])) when you are done recording."
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24)); f.stringValue = untitled()
        a.accessoryView = f; a.addButton(withTitle: "Record"); a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = f
        if a.runModal() == .alertFirstButtonReturn { newMacroNamed(f.stringValue) }
    }
    // a new, empty script to write in the editor; it takes the first free slot
    func newScript(_ s: String) -> String? {
        var n = Macros.clean(s); if n.isEmpty { n = untitled() }
        if Macros.exists(n) { say("there is already a macro called " + n, GREYC, 2); return nil }
        Macros.write(n, "; \(n)\n; Click x, y  ·  Send \"text\"  ·  Sleep ms  ·  ClickImage \"button.png\"\n\n")
        Slots.autoPlace(&settings.slots, n); settings.save(); changed()
        return n
    }
    // save from the editor: the text is kept whatever it says; a parse error comes back as a warning with its line
    func saveScript(_ n: String, _ t: String) -> (ok: Bool, warn: String?, line: Int?) {
        let n = Macros.clean(n)
        guard !n.isEmpty else { return (false, "no name", nil) }
        if let e = Macros.write(n, t) { return (false, e, nil) }
        if current == n { text = t }
        quick.refresh()                                          // v59: a quick key's copy follows the edit
        history.refresh()                                        // v63: and its row in the History
        changed()
        if case .failure(let e) = Script.parse(t) { return (true, "saved, but " + e.text, e.line) }
        return (true, nil, nil)
    }
    func rename(_ old: String, _ s: String) {
        let n = Macros.clean(s)
        guard !n.isEmpty, n != old else { return }
        flushWindow()
        if Macros.exists(n) { return say("there is already a macro called " + n, GREYC, 2) }
        if let e = Macros.rename(old, n) { return say(e, GREYC, 2) }
        Slots.rename(&settings.slots, old, n)
        quick.renamed(old, n)                                    // v59
        history.macroRenamed(old, n)                             // v63
        Refs.rename(old, n)
        if current == old { current = n; settings.current = n }
        if let trigger = settings.visualTriggers.removeValue(forKey: old) { settings.visualTriggers[n] = trigger }
        if settings.autorun.remove(old) != nil { settings.autorun.insert(n) }                                 // v45: and its AUTO-RUN
        if let key = settings.triggers.removeValue(forKey: old) { settings.triggers[n] = key; bindKeys() }      // v43: its F key follows the new name
        settings.save(); say("renamed to " + n); changed()
    }
    @discardableResult func trash(_ n: String) -> String? {          // nil = gone
        quick.refresh()                                          // v59: a quick key keeps its copy of a macro that goes
        history.refresh()                                        // v63: the History too
        // v68: a macro no recording made gets a row too, so every deleted macro can come back (the Library's Deleted menu)
        if !history.rows.contains(where: { $0.macro == n }), let t = Macros.read(n).text,
           history.add(name: n, recorded: Macros.info(n).created, seconds: 0, text: t, macro: n, raw: nil) == nil { say("cannot write the History, not deleted", ORANGEC, 4); return "cannot write the History, not deleted" }
        if let e = Macros.trash(n) { say(e, GREYC, 2); return e }
        quick.willDelete(n)
        history.macroDeleted(n)
        Refs.trash(n)
        Slots.remove(&settings.slots, n)
        if current == n { current = nil; settings.current = nil; text = nil }
        settings.visualTriggers[n] = nil
        settings.autorun.remove(n)
        if settings.triggers.removeValue(forKey: n) != nil { bindKeys() }                                       // v43: no key left for a macro that is gone
        settings.save(); say(n + " deleted: Deleted in the Library brings it back", GREYC, 3); changed()
        return nil
    }
    func slotsChanged() { settings.save(); changed() }

    // MARK: the slots from the keyboard

    func loadSlot(_ s: String) {
        guard let n = settings.slots[s] else { return say("slot \(s) is empty") }
        _ = loadMacro(n)
    }
    func runSlot(_ s: String) {
        guard let n = settings.slots[s] else { return say("slot \(s) is empty") }
        if recording { stopRecording() }
        runNamed(n, source: "slot key")
    }
    func runNamed(_ n: String, source: String = "window") { runMacro(n, source: source) }
    // v8: a stored macro is played; when its window stands elsewhere now (or has another size) and AUTO is on, it is
    // recalibrated first, then played from the corrected file
    // v14: "trigger: <name> | <key> | on|off" from the inbox; with only the name, the state is reported
    /// v68: chord = a key he pressed himself for this macro: any key, also one that types
    func setTrigger(_ n: String, key: String?, on: Bool?, chord: Binding? = nil) -> (Bool, String) {
        guard has(MAC_DIR + "/" + n + ".ahk") else { return (false, "no macro called " + n) }
        var t = settings.triggers[n] ?? Trigger(mods: [], key: "", on: false)
        var types = false
        if chord != nil || key?.isEmpty == false {
            let parts = (key ?? "").lowercased().split(separator: "+").map(String.init)
            guard let name = chord?.key ?? parts.last else { return (false, "no key in " + (key ?? "")) }
            let mods = chord?.mods ?? cleanMods(Array(parts.dropLast()))
            types = !FnRow.safeTrigger(mods, name)
            guard KeyMap.codes[name] != nil || FnRow.keyForm(name) != nil else {
                return (false, "no key called " + name + " (f1 … f12, a letter with ctrl/alt/cmd, or " + FnRow.KEYS.map { $0.name }.joined(separator: ", ") + ")")
            }
            // v45: a plain letter would eat his typing; the top-row keys and chords with ctrl, alt or cmd only
            if types, chord == nil { return (false, keyLabel(Binding(mods: mods, key: name)) + " alone would eat your typing: add ctrl, alt or cmd, or use a top-row key") }
            let behind = macroBehind(mods, name)
            if let u = settings.usedBy(mods, name, except: nil) { return (false, keyLabel(Binding(mods: mods, key: name)) + " is already " + u + (behind.map { " (" + $0 + ")" } ?? "")) }
            if mods.isEmpty, let m = behind { return (false, keyLabel(Binding(mods: mods, key: name)) + " already plays " + m + " (KEYPAD)") }
            if let other = settings.triggers.first(where: { $0.key != n && $0.value.key == name && sameMods($0.value.mods, mods) }) {
                return (false, keyLabel(Binding(mods: mods, key: name)) + " already plays " + other.key)
            }
            t.mods = mods; t.key = name
        }
        if let o = on { t.on = o }
        guard !t.key.isEmpty else { return (false, n + " has no key yet: trigger: " + n + " | f1 | on") }
        if !t.on { settings.autorun.remove(n) }                 // v45: off is off (AUTO-RUN keeps a key on, so it goes too)
        settings.triggers[n] = t; settings.save(); bindKeys(); changed()
        let warn = FnRow.conflicts(t.mods, t.key) + (types ? [keyLabel(Binding(mods: t.mods, key: t.key)) + " only plays this macro now, it no longer types"] : [])
        return (true, n + ": " + keyLabel(Binding(mods: t.mods, key: t.key)) + " " + (t.on ? "on" : "off") + (warn.isEmpty ? "" : ". NOTE: " + warn.joined(separator: "; ")))
    }
    // v18 (Marko, 8.11.2026: "load, unload, edit, shortcut key ... only use F keys ... also none"): the top row of the window.
    // The key lives in the list (settings.json "triggers"), never in the script. LOAD = in the player and its key plays it;
    // UNLOAD = out of the player and its key does nothing (kept, so LOAD brings it back).
    func isLoaded(_ n: String) -> Bool { settings.triggers[n]?.on == true || current == n }
    func loadForTop(_ n: String) {
        _ = loadMacro(n, quiet: true)
        if var t = settings.triggers[n], !t.key.isEmpty { t.on = true; settings.triggers[n] = t; settings.save(); bindKeys() }
        say("loaded: " + n + (settings.triggers[n].map { ", " + keyLabel(Binding(mods: $0.mods, key: $0.key)) + " plays it" } ?? ""))
        changed()
    }
    func unload(_ n: String) {
        settings.autorun.remove(n)                               // v45: UNLOAD also ends AUTO-RUN (nothing intercepted)
        if var t = settings.triggers[n] { t.on = false; settings.triggers[n] = t; settings.save(); bindKeys() }
        if current == n { current = nil; text = nil; settings.current = nil; settings.save() }
        say("unloaded: " + n + ", its key does nothing now")
        changed()
    }
    // "" = NONE: the key taken away; "f1" … "f12": that key plays it (on at once)
    func setFKey(_ n: String, _ key: String) {
        if key.isEmpty {
            settings.autorun.remove(n)            // v45: no key, no AUTO-RUN (it would turn into "runs once at start")
            settings.triggers[n] = nil; settings.save(); bindKeys(); changed()
            say(n + ": no key"); return
        }
        guard Macros.kind(n) == "script" else { say(n + " is a recording: EDIT it once to make it a script, then give it a key", GREYC, 3); return }
        let r = setTrigger(n, key: key, on: true)
        say(r.1, GREYC, r.0 ? 1.6 : 3)
    }

    func runMacro(_ n: String, by: Caller = .macro, source: String = "", done: ((Bool, String?, Int?) -> Void)? = nil) {
        flushWindow()
        let go = { [weak self] (note: String?) in
            guard let s = self else { return }
            guard s.loadMacro(n, quiet: true), let t = s.text else { done?(false, "no macro called " + n, nil); return }
            s.runScript(t, n, by: by, source: source, done: done)
            if let m = note { s.sayWhilePlaying("recalibrated first: " + m, 3) }
        }
        guard settings.autoRecal, Macros.kind(n) == "script", has(Refs.dir(n) + "/view.json") else { return go(nil) }
        DispatchQueue.global(qos: .userInitiated).async {
            var note: String?
            if Recal.differs(n) { note = Recal.recalibrate(n).summary }
            DispatchQueue.main.async { go(note) }
        }
    }
    // v8: RECALIBRATE from the window: the clicks follow the window to where it is now
    func recalibrate(_ n: String) {
        if recording { return say("stop the recording first", GREYC, 2) }
        say("recalibrating " + n + "…", GREYC, 8)
        Overlay.shared.spinStart()
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Recal.recalibrate(n)
            DispatchQueue.main.async {
                Overlay.shared.spinEnd()
                if self.current == n { _ = self.loadMacro(n, quiet: true) }
                self.say(r.summary, r.ok ? GREENC : GREYC, 5); self.changed()
            }
        }
    }
    // v8: VIEW from the window: the macro fits the screen as it is now; store that as its view
    func storeView(_ n: String) {
        if recording { return say("stop the recording first", GREYC, 2) }
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Recal.reference(n)
            DispatchQueue.main.async { self.say(r.summary, r.ok ? GREENC : GREYC, 4); self.changed() }
        }
    }

    // MARK: playing

    var host = MacHost()
    var runId = 0
    private var runJobs: [Int: RunJob] = [:]
    private var queuedRuns: [QueuedRun] = []

    // v24: every run takes the input lock for its length (Lock.swift), whoever started it; `by` says who the bar names
    var runHoldsLock = false
    func releaseRunLock() { if runHoldsLock { runHoldsLock = false; InputLock.shared.runEnd() } }
    /// v46: a macro's own watchdog, "; max-hold: N" (seconds, 1 to 300)
    static func maxHold(_ t: String) -> Int? {
        guard let r = t.range(of: #"(?m)^\s*;\s*max-hold:\s*(\d+)"#, options: .regularExpression),
              let n = Int(t[r].filter { $0.isNumber }), n > 0 else { return nil }
        return min(Int(InputLock.CEILING), n)
    }
    /// v71 (Marko, 27.12.2026: "in the UI, I need to have playback speed. When I play any macro, there should be speed applied"): kept in
    /// settings.json; the next run takes it, one that runs keeps its own. false = no speed
    @discardableResult func setSpeed(_ v: Double) -> Bool {
        guard Settings.SPEED_RANGE.contains(v) else { return false }
        if settings.speed != v { settings.speed = v; settings.save() }
        changed(); return true
    }
    /// the length of a script in seconds, when it can be told: a "; lock-seconds: N" line, else its Sleeps and steps. v71: at the speed it is
    /// played with, else the watchdog would cut a slow run off; a length the macro names itself is only made longer, never shorter
    static func estimateSeconds(_ t: String, speed: Double = 1) -> (secs: Int?, explicit: Bool) {
        if let r = t.range(of: #"(?m)^\s*;\s*lock-seconds:\s*(\d+)"#, options: .regularExpression),
           let n = Int(t[r].filter { $0.isNumber }), n > 0 { return (Int((Double(n) / min(1, speed)).rounded(.up)), true) }
        var ms = 0.0, steps = 0.0
        for line in t.split(separator: "\n") {
            let l = line.trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l.hasPrefix(";") { continue }
            steps += 1
            if let r = l.range(of: #"(?i)^sleep\s*\(?\s*(\d+)"#, options: .regularExpression) { ms += Double(l[r].filter { $0.isNumber }) ?? 0 }
        }
        let s = Int((ms / 1000 / speed + steps * 0.35).rounded(.up))
        return (s >= 3 ? s : nil, false)
    }
    func stopPlayingByOverride() {
        for (_, job) in runJobs { job.host.stopped = true }
        Overlay.shared.spinKill(); Overlay.shared.off(); tint("")
        releaseRunLock()
    }
    static func usesInput(_ text: String) -> Bool {
        let commands = #"(Click|MouseClick|MouseMove|MouseClickDrag|Send|SendInput|SendEvent|SendPlay|SendText|AXClick|AXPress|AXType|AXMenu|AXWindow|WinActivate|WinWaitActive|MenuSelect|WinMove|WinSnap|WinMinimize|WinMaximize|WinRestore|WinMoveTop|WinMoveBottom|ClickImage|WaitImage|ClickText|WaitText|KeyWait|BlockInput)"#
        return text.range(of: "(?im)^\\s*(?:" + commands + ")\\b", options: .regularExpression) != nil
    }

    @discardableResult
    func runScript(_ t: String, _ name: String, by: Caller = .macro, source: String = "", done: ((Bool, String?, Int?) -> Void)? = nil) -> Int? {
        // v29: while paused nothing new starts (the inbox keeps its files; a key, a slot or PLAY is refused here)
        if PauseGate.shared.paused {
            let why = "paused: Macro Recorder is paused, nothing starts until RESUME (macro resume)"
            say(why, ORANGEC, 3); done?(false, why, nil); return nil
        }
        let usesInput = Self.usesInput(t)
        if usesInput, activeRuns.contains(where: { $0.usesInput && $0.state != "queued" }) {      // v41: a paused run still holds its place
            runId += 1
            let id = runId
            queuedRuns.append(QueuedRun(id: id, text: t, name: name, by: by, source: source, done: done))
            activeRuns.append(RunningMacro(id: id, name: name, started: Date(), usesInput: true, caller: by, state: "queued", source: source))
            say("queued \(name): it will use the keyboard/mouse after the current macro", GREYC, 2)
            changed()
            return id
        }
        return launchScript(t, name, usesInput: usesInput, by: by, source: source, done: done, id: nil)
    }

    @discardableResult
    private func launchScript(_ t: String, _ name: String, usesInput: Bool, by: Caller, source: String,
                              done: ((Bool, String?, Int?) -> Void)?, id: Int?) -> Int? {
        switch Script.parse(t) {
        case .failure(let e):
            if let id { activeRuns.removeAll { $0.id == id } }
            lastError = (name, e.line, e.text); say(e.text, GREYC, 4); done?(false, e.text, e.line)
            return nil
        case .success(let prog):
            let est = Engine.estimateSeconds(t, speed: settings.speed)
            // v46: the run's watchdog. "; max-hold: N" (N <= 300) is the macro's own; else its known length with room, at
            // least 60 s; a run whose length cannot be told gets 60 s. Never beyond 300 s (it was 600 until v45).
            let hard: Int
            if let m = Engine.maxHold(t) { hard = m }
            else { hard = max(Int(InputLock.RUN_DEFAULT_MAX), est.secs.map { est.explicit ? $0 + 30 : $0 * 2 + 30 } ?? 0) }
            if usesInput, let why = InputLock.shared.runBegin(name: name, by: by, seconds: est.secs, hard: min(Int(InputLock.CEILING), hard),
                                                                       dim: t.range(of: #"(?m)^\s*;\s*no-dim\b"#, options: .regularExpression) == nil,
                                                                       tutorial: t.range(of: #"(?m)^\s*;\s*tutorial\s*$"#, options: .regularExpression) != nil) {
                if let id { activeRuns.removeAll { $0.id == id } }
                say(why, GREYC, 4); done?(false, why, nil); return nil
            }
            let runner = MacHost()
            host = runner
            let ov0 = InputLock.shared.overrides
            if id == nil { runId += 1 }
            let id = id ?? runId
            runJobs[id] = RunJob(host: runner, usesInput: usesInput, overrides: ov0)
            if let i = activeRuns.firstIndex(where: { $0.id == id }) {
                activeRuns[i].state = "running"
            } else {
                activeRuns.append(RunningMacro(id: id, name: name, started: Date(), usesInput: usesInput, caller: by, state: "running", source: source))
            }
            // v41: every run is written to the run log (RunLog, Dashboard.swift): who started it, when, and how it ended
            let t0 = Date()
            runner.jobId = id; runner.jobName = name
            RunLog.shared.add(["event": "run_start", "kind": "run", "name": name, "id": id,
                               "by": Dashboard.sourceLabel(source, by), "uses_input": usesInput])
            playing = true
            lastError = nil
            playName = name
            runner.stopped = false
            runner.lastClickAt = 0
            runner.speed = settings.speed
            runner.clickDelay = settings.clickDelay
            if usesInput { runHoldsLock = true; InputLock.shared.setLabel(name) }
            Overlay.shared.show(activeRuns.count == 1 ? "PLAY  " + name : "PLAY  \(activeRuns.count) macros", ONC)
            tint("green")
            let speed = runner.speed
            Thread.detachNewThread {
                // v75: the place is checked around every input line of a macro started in the app (Where.swift); it starts while the screen goes dark
                let place = WhereCheck.wanted(t, usesInput: usesInput, source: source) ? WhereCheck.begin(t, name) : nil
                if usesInput { Spotlight.shared.waitReady() }       // v51: dark first, 2 s for Marko to notice, then the first step
                let r = place.map { Engine.runChecked($0, prog, runner, speed) } ?? Script.run(prog, host: runner, speed: speed)
                DispatchQueue.main.async {
                    guard let job = self.runJobs.removeValue(forKey: id) else { return }
                    let stopped = runner.stopped
                    var endLog: [String: Any] = ["event": "run_end", "kind": "run", "name": name, "id": id,
                                                 "result": r.ok ? "done" : (stopped ? "stopped" : "error"),
                                                 "seconds": (Date().timeIntervalSince(t0) * 10).rounded() / 10,
                                                 "clicks_posted": runner.clicks]
                    if let lc = runner.lastClick { endLog["last_click"] = [Int(lc.x.rounded()), Int(lc.y.rounded())] }
                    if !r.ok && !stopped { endLog["error"] = r.message ?? "error" }
                    RunLog.shared.add(endLog)
                    self.activeRuns.removeAll { $0.id == id }
                    self.playing = !self.activeRuns.isEmpty
                    if job.usesInput {
                        self.releaseRunLock()
                    }
                    if self.activeRuns.isEmpty {
                        Overlay.shared.spinKill(); Overlay.shared.off(); self.tint("")
                    } else {
                        Overlay.shared.show("PLAY  \(self.activeRuns.count) macros", ONC)
                    }
                    self.changed()
                    if job.usesInput && InputLock.shared.overrides != job.overrides {
                        done?(false, "overridden by Marko: he took the Mac back (TAKE OVER); the macro stopped at its next step", r.line)
                        self.note = "overridden by Marko"      // v48: no pop-up at the end of a run
                        self.cancelQueued("cancelled after TAKE OVER")
                        return
                    }
                    done?(r.ok, r.ok ? nil : (stopped ? "stopped" : (r.message ?? "error")), r.line)
                    if r.ok { self.note = "done: " + name }      // v48 (5.12.2026): no "done" pop-up, the bar going away says it
                    else if !stopped {
                        self.lastError = (name, r.line, r.message ?? "error")
                        self.note = r.message ?? "error"      // v48: in the run log and the menu, no pop-up
                    }
                    self.resumeQueued()
                }
            }
            return id
        }
    }

    /// v75: a run with the place check; the words of its stop take the place of the engine's
    private static func runChecked(_ c: WhereCheck.Start, _ prog: Program, _ host: MacHost, _ speed: Double) -> (ok: Bool, message: String?, line: Int?) {
        switch c {
        case .plain: return Script.run(prog, host: host, speed: speed)
        case .refused(let why): return (false, why, nil)
        case .go(let w):
            guard case .success(let checked) = Script.parse(w.text) else { _ = w.end(); return (false, "the place check wrote a text that cannot run: nothing was done", nil) }
            let r = Script.run(checked, host: host, speed: speed)
            let stop = w.end()
            return (r.ok, r.ok ? nil : stop ?? w.original(r.message, r.line), w.original(r.line))
        }
    }

    func resumeQueued() {
        guard !PauseGate.shared.paused,
              !activeRuns.contains(where: { $0.usesInput && $0.state != "queued" }),
              !queuedRuns.isEmpty else { return }
        let next = queuedRuns.removeFirst()
        _ = launchScript(next.text, next.name, usesInput: true, by: next.by, source: next.source, done: next.done, id: next.id)
    }

    private func cancelQueued(_ why: String) {
        let queued = queuedRuns
        queuedRuns.removeAll()
        let ids = Set(queued.map(\.id))
        activeRuns.removeAll { ids.contains($0.id) }
        for item in queued { item.done?(false, why, nil) }
        changed()
    }
    // PLAY: what is in the player, else the last recording
    func play() {
        if recording { stopRecording() }
        flushWindow()
        var t = text, n = current ?? "last recording"
        if t?.isEmpty ?? true { t = readText(LAST_AHK); n = "last recording" }
        guard let s = t, !s.isEmpty else { return say("nothing in the player yet") }
        if let c = current, n == c, Macros.kind(c) == "script" { return runMacro(c) }
        runScript(s, n)
    }
    func stopPlaying() {
        for (_, job) in runJobs { job.host.stopped = true }
        cancelQueued("stopped")
        Overlay.shared.spinKill(); Overlay.shared.off(); tint("")
        releaseRunLock()
    }
    /// v46: the emergency way out and the watchdog stop every run that uses the keyboard or mouse (and the queued ones),
    /// so nothing goes on clicking after Marko's hands are free. Runs that only read (OCR, captures) go on.
    func stopInputRuns() {
        var any = false
        for (_, job) in runJobs where job.usesInput { job.host.stopped = true; any = true }
        let q = queuedRuns.filter { Self.usesInput($0.text) }
        for job in q { stopRun(job.id) }
        if any || !q.isEmpty { releaseRunLock() }
    }
    func stopRun(_ id: Int) {
        if let i = queuedRuns.firstIndex(where: { $0.id == id }) {
            let job = queuedRuns.remove(at: i)
            activeRuns.removeAll { $0.id == id }
            job.done?(false, "removed from the queue", nil)
            changed()
            return
        }
        runJobs[id]?.host.stopped = true
    }
    // v41 (the Dashboard): one run paused or resumed on its own, at the safe point between script lines (MacHost.check),
    // and its input lock given back to Marko while it is paused
    @discardableResult func pauseRun(_ id: Int) -> Bool {
        guard let job = runJobs[id], let i = activeRuns.firstIndex(where: { $0.id == id }), activeRuns[i].state == "running" else { return false }
        job.host.paused = true
        activeRuns[i].state = "paused"
        if job.usesInput && runHoldsLock { InputLock.shared.pauseLock() }
        changed(); return true
    }
    @discardableResult func resumeRun(_ id: Int) -> Bool {
        guard let job = runJobs[id], let i = activeRuns.firstIndex(where: { $0.id == id }), activeRuns[i].state == "paused" else { return false }
        if job.usesInput && runHoldsLock { InputLock.shared.resumeLock() }
        job.host.paused = false
        activeRuns[i].state = "running"
        changed(); return true
    }
    func stopRunOrAll(_ id: Int?) -> [String: Any] {
        if let id {
            let found = runJobs[id] != nil || queuedRuns.contains(where: { $0.id == id })
            if found { stopRun(id) }
            return ["ok": found, "id": id]
        }
        stopPlaying()
        return ["ok": true, "stopped": activeRuns.map(\.id)]
    }
    func apiRuns() -> [[String: Any]] {
        let now = Date()
        return activeRuns.map {
            ["id": $0.id, "name": $0.name, "started": ISO8601DateFormatter().string(from: $0.started),
             "elapsed": now.timeIntervalSince($0.started), "usesInput": $0.usesInput,
             "state": $0.state, "source": $0.source,
             "caller": $0.caller == .claude ? "api" : "macro"] as [String: Any]
        }
    }
    @discardableResult
    func apiRun(_ name: String, script: String? = nil) -> [String: Any] {
        let text = script ?? Macros.read(name).text
        guard let text else { return ["ok": false, "error": "no macro called " + name] }
        if let id = runScript(text, name, by: .claude, source: "api") {
            return ["ok": true, "id": id, "name": name, "running": apiRuns()]
        }
        return ["ok": false, "error": lastError?.msg ?? "macro did not start", "running": apiRuns()]
    }

    func togglePlay() { playing ? stopPlaying() : play() }
    // the stop key: whatever runs stops; a recording stopped this way is saved
    func stopAll() {
        if recording { stopRecording() }
        if playing { stopPlaying() }
    }

    // MARK: pictures and zones

    func regionFor(_ file: String, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> CGRect? {
        if x2 > x1 && y2 > y1 { return CGRect(x: x1, y: y1, width: x2 - x1, height: y2 - y1) }
        if let z = settings.zones[file] { return CGRect(x: z.x, y: z.y, width: z.w, height: z.h) }
        return nil
    }
    // the system's own cross-hair, then the file lands in the images folder
    func snap(_ s: String, then: ((String?) -> Void)? = nil) {
        mkdirs(DIR, IMG_DIR)
        var n = Macros.clean(s); if n.lowercased().hasSuffix(".png") { n = String(n.dropLast(4)) }
        if n.isEmpty { n = "button " + Macros.croName() }
        var path = IMG_DIR + "/" + n + ".png", i = 2
        while has(path) { path = IMG_DIR + "/\(n) \(i).png"; i += 1 }
        let file = (path as NSString).lastPathComponent
        say("drag over the button on the screen. Esc cancels", GREYC, 12)
        crosshair(path) {
            if has(path) { self.say("picture saved: " + file, GREENC, 2.5); self.changed(); then?(file) }
            else { self.say("no picture taken", GREYC, 1.6); then?(nil) }
        }
    }
    func crosshair(_ path: String, _ done: @escaping () -> Void) {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-i", "-x", path]
        p.terminationHandler = { _ in DispatchQueue.main.async(execute: done) }
        try? p.run()
    }
    // a zone is drawn with the same cross-hair; its place is recovered by finding the capture back (LESSONS 29, 30)
    func captureZone(_ prompt: String, _ cb: @escaping (CGRect?) -> Void) {
        mkdirs(DIR, TMP_DIR)
        let tmp = TMP_DIR + "/zone.png"; try? fm.removeItem(atPath: tmp)
        say(prompt, GREYC, 12)
        crosshair(tmp) {
            guard has(tmp) else { return cb(nil) }
            self.say("placing the zone…", GREYC, 3)
            Overlay.shared.spinStart()
            DispatchQueue.global().async {
                let r = Eye.search(tmp, region: nil, threshold: 0.7)
                try? fm.removeItem(atPath: tmp)
                DispatchQueue.main.async {
                    Overlay.shared.spinEnd()
                    cb(r.map { CGRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h) })
                }
            }
        }
    }
    func setZone(_ file: String) {
        captureZone("drag the SEARCH ZONE for \(file) (over the button, a little around it). Esc keeps all screens") { r in
            guard let r = r else { return self.say("zone unchanged (could not place it, or cancelled)", GREYC, 2) }
            self.settings.zones[file] = Zone(x: r.minX, y: r.minY, w: r.width, h: r.height); self.settings.save()
            self.say("zone for \(file): \(Int(r.width)) × \(Int(r.height))", GREENC, 2.2); self.changed()
        }
    }
    func clearZone(_ file: String) {
        settings.zones[file] = nil; settings.save(); say(file + " searches all screens", GREYC, 1.6); changed()
    }
    // the two steps he asked for: snap the button, then its search zone; Esc on the second keeps every screen
    func newPattern(_ s: String) {
        snap(s) { file in
            guard let file = file else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.captureZone("now drag the SEARCH ZONE for \(file), or Esc to search all screens") { r in
                    if let r = r {
                        self.settings.zones[file] = Zone(x: r.minX, y: r.minY, w: r.width, h: r.height); self.settings.save()
                        self.say("\(file) ready, zone \(Int(r.width)) × \(Int(r.height))", GREENC, 2.5)
                    } else { self.say(file + " ready, searches all screens", GREENC, 2.2) }
                    self.changed()
                }
            }
        }
    }
    func setupVisualTrigger(_ macro: String) {
        guard Macros.exists(macro) else { return say("choose a macro first", GREYC, 2) }
        snap(macro + " visual trigger") { file in
            guard let file else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.captureZone("drag the SEARCH AREA for the visual trigger; Esc searches all displays") { region in
                    if let region {
                        self.settings.zones[file] = Zone(x: region.minX, y: region.minY, w: region.width, h: region.height)
                    }
                    self.settings.visualTriggers[macro] = VisualTrigger(image: file, on: true)
                    self.settings.save()
                    VisualTriggerWatch.shared.changed(macro)
                    self.say("visual trigger armed for \(macro): \(file)", GREENC, 3)
                    self.changed()
                }
            }
        }
    }
    func toggleVisualTrigger(_ macro: String) {
        guard var trigger = settings.visualTriggers[macro] else { setupVisualTrigger(macro); return }
        trigger.on.toggle()
        settings.visualTriggers[macro] = trigger
        settings.save()
        VisualTriggerWatch.shared.changed(macro)
        say(trigger.on ? "visual trigger on: " + macro : "visual trigger off: " + macro, trigger.on ? ONC : IDLEC, 2)
        changed()
    }
    func removeVisualTrigger(_ macro: String) {
        settings.visualTriggers[macro] = nil
        settings.save()
        VisualTriggerWatch.shared.changed(macro)
        say("visual trigger removed from " + macro, GREYC, 2)
        changed()
    }
    func apiVisualTriggers() -> [[String: Any]] {
        settings.visualTriggers.map { macro, trigger in
            var row: [String: Any] = ["macro": macro, "image": trigger.image, "on": trigger.on]
            if let z = settings.zones[trigger.image] {
                row["zone"] = ["x": z.x, "y": z.y, "w": z.w, "h": z.h]
            }
            return row
        }.sorted { ($0["macro"] as? String ?? "") < ($1["macro"] as? String ?? "") }
    }
    func apiSetVisualTrigger(_ macro: String, image: String, on: Bool, zone: CGRect?) -> [String: Any] {
        guard Macros.exists(macro) else { return ["ok": false, "error": "no macro called " + macro] }
        guard !image.isEmpty, has(Pictures.path(image)) else { return ["ok": false, "error": "no picture called " + image] }
        if let zone {
            settings.zones[image] = Zone(x: zone.minX, y: zone.minY, w: zone.width, h: zone.height)
        }
        settings.visualTriggers[macro] = VisualTrigger(image: image, on: on)
        settings.save()
        VisualTriggerWatch.shared.changed(macro)
        changed()
        return ["ok": true, "macro": macro, "image": image, "on": on]
    }
    // find it now: look (in its own zone), move the mouse there, say the score
    func findTest(_ file: String) {
        Overlay.shared.spinStart()
        let region = regionFor(file, 0, 0, 0, 0)
        DispatchQueue.global().async {
            let r = Eye.search(Pictures.path(file), region: region)
            DispatchQueue.main.async {
                Overlay.shared.spinEnd()
                guard let r = r else { return self.say("not on the screen now: " + file, GREYC, 2.5) }
                CGWarpMouseCursorPosition(CGPoint(x: r.x + r.w / 2, y: r.y + r.h / 2))
                self.say(String(format: "found %@ at %d, %d (%.0f%%)", file, Int(r.x), Int(r.y), r.score * 100), GREENC, 2.5)
            }
        }
    }
    func trashPicture(_ file: String) {
        mkdirs(TRASH_DIR)
        var dest = TRASH_DIR + "/" + file
        if has(dest) { dest = TRASH_DIR + "/" + Macros.stamp() + " " + file }
        do { try fm.moveItem(atPath: IMG_DIR + "/" + file, toPath: dest) } catch { return say("could not move: \(error.localizedDescription)", GREYC, 2) }
        settings.zones[file] = nil; settings.save()
        say(file + " moved to the trash folder", GREYC, 1.6); changed()
    }

    // MARK: the keys

    var openWindow: () -> Void = {}
    let capture = KeyCapture()

    func bindKeys() {
        let H = Hotkeys.shared
        H.unbindAll()
        let fns: [String: () -> Void] = [
            "record": { [unowned self] in self.toggleRecording() },
            "play": { [unowned self] in self.togglePlay() },
            "stop": { [unowned self] in self.stopAll() },
            "newMacro": { [unowned self] in self.newMacro() },
            "settings": { [unowned self] in self.openWindow() },
        ]
        for a in ACTIONS { if let b = settings.keys[a.id] { H.bind(b, fns[a.id]!) } }
        for d in Slots.ORDER { H.bind(Binding(mods: settings.loadMods, key: d)) { [unowned self] in self.loadSlot(d) } }
        if !sameMods(settings.runMods, settings.loadMods) {
            for d in Slots.ORDER { H.bind(Binding(mods: settings.runMods, key: d)) { [unowned self] in self.runSlot(d) } }
        }
        // v59: ⌃⌥⌘ + a keypad key (a digit also on the number row) runs the macro stored there; an empty key stays the Mac's
        for k in QuickKeys.KEYS where quick.slots[k.id] != nil {
            for code in [k.pad, k.row].compactMap({ $0 }) { H.bind(code: code, mods: QuickKeys.MODS) { [unowned self] in self.quickFired(k.id) } }
        }
        // v14: each macro's own key, while it is switched on; the key is taken from the system (a hot key)
        // v45: a macro that is only FnKey lines REPLACES its key (done at once, through the event tap), and a key in its
        // media form (Fn+F1 in his mode) can only be caught by the tap; every other key stays a Carbon hot key as before
        var remap: [KeyRemap.Entry] = []
        for (n, t) in settings.triggers where t.on && has(MAC_DIR + "/" + n + ".ahk") {
            let fns = FnRow.functionsOnly(Macros.read(n).text)
            if fns != nil || FnRow.keyForm(t.key) != nil {
                remap.append(KeyRemap.Entry(macro: n, mods: t.mods, key: t.key, functions: fns)); continue
            }
            H.bind(Binding(mods: t.mods, key: t.key)) { [unowned self] in self.hotkeyFired(n, t) }
        }
        // v60: KEYPAD ALONE goes through the tap, not a hot key: a macro that types a keypad key still types it
        KeyRemap.shared.pads = padsTaken()
        if !KeyRemap.shared.arm(remap) {
            // no Accessibility: the plain keys still work as hot keys (the media forms cannot be caught without the tap)
            for r in remap where KeyMap.codes[r.key] != nil {
                let fns = r.functions
                H.bind(Binding(mods: r.mods, key: r.key)) { [unowned self] in
                    if let fs = fns { for f in fs { FnRow.perform(f) } } else if let t = self.settings.triggers[r.macro] { self.hotkeyFired(r.macro, t) }
                }
            }
        }
    }
    func hotkeyFired(_ n: String, _ t: Trigger) {
        if playing || recording { return }
        if Dashboard.shared.sessionPaused.contains("hk:" + n) { return }       // v41: paused from the Dashboard
        RunLog.shared.add(["event": "trigger_fired", "kind": "hotkey trigger", "name": n, "by": "hotkey " + keyLabel(Binding(mods: t.mods, key: t.key))])
        runMacro(n, source: "hotkey trigger")
    }

    // MARK: v59, the 16 quick keys (QuickKeys.swift)

    static func quickLabel(_ k: QuickKeys.Key) -> String { modsLabel(QuickKeys.MODS) + k.label }
    func quickAssign(_ id: String, _ n: String, overwrite: Bool) -> QuickKeys.Answer {
        let r = quick.assign(id, n, overwrite: overwrite)
        if r == .stored, let k = QuickKeys.key(id) {
            bindKeys(); changed()
            say(n + " is on " + Engine.quickLabel(k), GREENC, 2)
        }
        return r
    }
    /// the key itself: nothing starts while a macro plays, a recording runs or anyone holds the input lock
    func quickFired(_ id: String, alone: Bool = false) {
        if playing || recording || InputLock.shared.locked { return }
        guard let k = QuickKeys.key(id) else { return }
        guard let s = quick.slots[id] else {          // v69: a digit that neither types nor runs anything says why
            if alone { say(k.label + " has no macro (KEYPAD holds the number row)", ORANGEC, 2) }
            return
        }
        RunLog.shared.add(["event": "trigger_fired", "kind": "quick key", "name": s.name, "by": "quick key " + (alone ? (settings.keypadRow ? "number row " : "keypad ") + k.label : Engine.quickLabel(k))])
        quickRun(id, by: .macro, source: "quick key", done: nil)
    }
    /// v60 (Marko, 27.12.2026: "my numeric key become a hotkey trigger without any of modifier keys. So there should be a switch.")
    func setKeypadAlone(_ on: Bool) {
        settings.keypadAlone = on; settings.save(); bindKeys(); changed()
        if on, let p = KeyRemap.shared.problem { say(p, ORANGEC, 4); return }
        say(!on ? "KEYPAD off: every key types" : settings.keypadRow ? "KEYPAD, NUMBER ROW: the digits run macros, they do not type"
            : "KEYPAD, NUMPAD: a keypad key with a macro runs it", on ? ONC : IDLEC, 2)
    }
    /// v69 (Marko, 27.12.2026: "Is it numeric keypad, or above the letters? Because MacBook Pro doesnt have numeric part.")
    func setKeypadRow(_ row: Bool) {
        settings.keypadRow = row
        setKeypadAlone(settings.keypadAlone)          // saved, the keys changed over, and said
    }
    /// what KEYPAD takes now, key code -> quick key. NUMPAD: the keys of the block that hold a macro. NUMBER ROW: all ten digits, so
    /// none of them types; only an empty one that is a macro's own hot key is left to that macro
    func padsTaken() -> [Int: String] {
        guard settings.keypadAlone else { return [:] }
        if !settings.keypadRow { return Dictionary(uniqueKeysWithValues: QuickKeys.KEYS.filter { quick.slots[$0.id] != nil }.map { ($0.pad, $0.id) }) }
        let own = Set(settings.triggers.values.filter { $0.on && $0.mods.isEmpty }.compactMap { KeyMap.codes[$0.key] })
        return Dictionary(uniqueKeysWithValues: QuickKeys.KEYS.compactMap { k in
            guard let r = k.row, quick.slots[k.id] != nil || !own.contains(r) else { return nil }
            return (r, k.id)
        })
    }
    func quickRun(_ id: String, by: Caller, source: String, done: ((Bool, String?, Int?) -> Void)?) {
        guard let p = quick.play(id) else { done?(false, "quick key " + id + " is empty", nil); return }
        if p.live { runMacro(p.name, by: by, source: source, done: done) }          // recalibrated first, as every stored macro
        else { runScript(p.text, p.name, by: by, source: source, done: done) }      // deleted from the list: the key's own copy
    }
    /// v64: what is on that key comes into the player; nil = done. Its macro, or the key's own copy when the macro is gone
    func quickEdit(_ id: String) -> String? {
        guard let p = quick.play(id) else { return "quick key " + id + " is empty" }
        if recording { stopRecording() }
        if p.live { return loadMacro(p.name, quiet: true) ? nil : "cannot read " + p.name }
        settings.historyRow = nil; settings.current = nil; settings.save()
        pending = nil; current = nil; text = p.text; quickOpen = id
        changed(); return nil
    }
    /// v64: the copy in the player changed in the window: the key has it at once. false = the key holds something else by now
    func quickEdited(_ id: String, _ t: String) -> Bool {
        guard current == nil, quickOpen == id, let was = text, quick.setCopy(id, from: was, to: t) else { return false }
        text = t; return true
    }
    /// GET /ui/quick
    func quickSlots() -> [[String: Any]] {
        QuickKeys.KEYS.map { k in
            let p = quick.play(k.id)
            return ["key": k.id, "name": p?.name ?? "", "empty": p == nil, "live": p?.live ?? false]
        }
    }
    /// `macro quick ...` (Inbox.swift), arguments as a JSON list; nil = the run answers by `done` itself
    func quickCommand(_ a: [String], done: @escaping (Bool, String?, Int?) -> Void) {
        let k = a.count > 1 ? QuickKeys.key(a[1]) : nil
        switch a.first ?? "list" {
        case "list":
            quick.load(); quick.refresh(); bindKeys(); changed()                    // the file is the truth: read again
            done(true, QuickKeys.KEYS.map { k in
                guard let s = quick.slots[k.id] else { return k.id + "\t-" }
                return k.id + "\t" + s.name + (quick.play(k.id)?.live == true ? "" : "\t(not in the list any more: the key's own copy)")
            }.joined(separator: "\n"), nil)
        case "assign":
            guard a.count > 2, let k else { return done(false, "quick assign <0-9 . enter + - * /> \"<macro>\" [--overwrite]", nil) }
            switch quickAssign(k.id, a[2], overwrite: a.dropFirst(3).contains("--overwrite")) {
            case .stored: done(true, a[2] + " is on " + Engine.quickLabel(k), nil)
            case .taken(let w): done(false, "Do you want to overwrite macro " + w + "? Say it with --overwrite", nil)
            case .refused(let why): done(false, why, nil)
            }
        case "run":
            guard let k else { return done(false, "no such quick key", nil) }
            quickRun(k.id, by: .claude, source: "quick key", done: done)      // v75: not "inbox": nobody checked its place yet
        case "alone":       // v60: quick alone [on|off]; v69: quick alone numpad|row
            if a.count > 1 {
                switch a[1] {
                case "on", "off": setKeypadAlone(a[1] == "on")
                case "numpad", "row": setKeypadRow(a[1] == "row")
                default: return done(false, "quick alone on|off|numpad|row", nil)
                }
            }
            done(true, "keypad alone is " + (settings.keypadAlone ? "on" : "off") + ", keys: " + settings.keypadKeys, nil)
        case "press":       // the real chord, through macOS, for tests: quick press <key> [row]
            guard let k, quick.slots[k.id] != nil else { return done(false, "that quick key is empty: nothing pressed", nil) }
            if playing || recording || InputLock.shared.locked { return done(false, "busy: a macro, a recording or the input lock", nil) }
            guard let code = a.count > 2 && a[2] == "row" ? k.row : k.pad else { return done(false, "not on the number row", nil) }
            MacHost.pressChord(code, QuickKeys.MODS, keypad: code == k.pad)
            done(true, "pressed " + Engine.quickLabel(k) + " (key code \(code))", nil)
        default: done(false, "quick list | quick assign <key> \"<macro>\" [--overwrite] | quick run <key> | quick alone [on|off|numpad|row] | quick press <key> [row]", nil)
        }
    }

    // MARK: v45, AUTO-RUN (Marko, 30.11.2026: "one switch for macro ... auto-run ... it's going to be active")

    func isAutoRun(_ n: String) -> Bool { settings.autorun.contains(n) }
    func isKeyReplacement(_ n: String) -> Bool { FnRow.functionsOnly(Macros.read(n).text) != nil }
    /// at start: every AUTO-RUN macro with a key has its key armed (LOAD by itself)
    func armAutoRunKeys() {
        var changedAny = false
        for n in settings.autorun where has(MAC_DIR + "/" + n + ".ahk") {
            if var t = settings.triggers[n], !t.key.isEmpty, !t.on { t.on = true; settings.triggers[n] = t; changedAny = true }
        }
        if changedAny { settings.save() }
    }
    /// once, a few seconds after the app started: the AUTO-RUN macros without a key run (through the engine, as any run;
    /// the player is not changed)
    func startAutoRuns() {
        let once = settings.autorun.filter { (settings.triggers[$0]?.key ?? "").isEmpty && has(MAC_DIR + "/" + $0 + ".ahk") }.sorted()
        guard !once.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let s = self else { return }
            for n in once where s.settings.autorun.contains(n) {
                guard let text = Macros.read(n).text else { continue }
                RunLog.shared.add(["event": "trigger_fired", "kind": "auto-run", "name": n, "by": "auto-run at app start"])
                s.runScript(text, n, source: "auto-run at app start")
            }
        }
    }
    /// the AUTO-RUN switch: on = active now and at every start; off = its key does nothing (nothing intercepted)
    @discardableResult func setAutoRun(_ n: String, _ on: Bool) -> (Bool, String) {
        guard has(MAC_DIR + "/" + n + ".ahk") else { return (false, "no macro called " + n) }
        if on {
            settings.autorun.insert(n)
            if var t = settings.triggers[n], !t.key.isEmpty { t.on = true; settings.triggers[n] = t }
        } else {
            settings.autorun.remove(n)
            if var t = settings.triggers[n], !t.key.isEmpty { t.on = false; settings.triggers[n] = t }
        }
        settings.save(); bindKeys(); changed()
        let line = autoRunLine(n)
        say(n + ": " + line, on ? ONC : IDLEC, 2.5)
        return (true, n + ": " + line)
    }
    /// the tag: how it runs
    func autoRunLine(_ n: String) -> String {
        let t = settings.triggers[n]
        var key: String? = nil
        if let t = t, !t.key.isEmpty { key = keyLabel(Binding(mods: t.mods, key: t.key)) }
        let what = FnRow.functionsOnly(Macros.read(n).text).map { $0.compactMap { FnRow.function($0)?.label }.joined(separator: ", ") }
        if isAutoRun(n) {
            if let k = key { return "AUTO-RUN · " + k + (what.map { " does " + $0 } ?? " plays it") + " whenever the app runs" }
            return "AUTO-RUN · runs once each time the app starts"
        }
        if let k = key, t?.on == true { return k + (what.map { " does " + $0 } ?? " plays it") + " (loaded, AUTO-RUN off)" }
        return "AUTO-RUN off" + (key.map { ": " + $0 + " works as usual" } ?? "")
    }
    /// PRESS: the next key he presses (an F key, its Fn form, or a chord) becomes the macro's key
    func learnKey(_ n: String) {
        guard Macros.kind(n) == "script" else { say(n + " is a recording: EDIT it once to make it a script, then give it a key", GREYC, 3); return }
        say("press the key now (Esc keeps the old one)", GREYC, 10)
        capturing = "learn:" + n; changed()
        Hotkeys.shared.unbindAll()        // a key already bound as a hot key would be taken before the tap sees it
        KeyRemap.shared.learn { [weak self] mods, key in
            guard let s = self else { return }
            s.capturing = nil
            guard let k = key else { s.bindKeys(); s.say("no key taken, the old one stays", GREYC, 2); s.changed(); return }
            s.hotkeyPressed(n, mods, k)          // v68: any key
        }
    }
    /// FUNCTION KEYS: a new macro that replaces a key with a top-row function ("Brightness − key to Keyboard backlight down")
    func makeKeyReplacement(key: String, mods: [String] = [], function: String, autoRun: Bool) -> (Bool, String) {
        guard let f = FnRow.function(function) else { return (false, "no function " + function + " (" + FnRow.idList + ")") }
        let kl = keyLabel(Binding(mods: mods, key: key))
        let base = Macros.clean(kl + " to " + f.label)
        guard !Macros.exists(base) else { return (false, "there is already a macro called " + base) }
        guard writeText(MAC_DIR + "/" + base + ".ahk", "; key replacement (v45): " + kl + " does " + f.label + "\nFnKey \"" + f.id + "\"\n") else {
            return (false, "could not write the macro")
        }
        let r = setTrigger(base, key: (mods + [key]).joined(separator: "+"), on: autoRun)
        if !r.0 { try? fm.removeItem(atPath: MAC_DIR + "/" + base + ".ahk"); return r }
        if autoRun { settings.autorun.insert(base); settings.save() }
        chosen = base; changed()
        let note = r.1.components(separatedBy: ". NOTE: ")
        return (true, base + ": " + autoRunLine(base) + (note.count > 1 ? ". NOTE: " + note[1] : ""))
    }

    // the next chord pressed (with a modifier, or a function key) becomes the action's key; Esc keeps the old one
    func captureKey(_ id: String) {
        capturing = id
        say("press the keys now. Esc keeps " + keyLabel(settings.keys[id]), GREYC, 15)
        capture.start(id, { [unowned self] mods, name in
            if name == "escape" { self.captureDone("kept " + keyLabel(self.settings.keys[id])); return true }
            if mods.isEmpty && !(name.hasPrefix("f") && Int(name.dropFirst()) != nil) {
                self.say("hold a modifier, or use a function key", GREYC, 2); return false
            }
            if let e = self.settings.setKey(id, mods, name) { self.say(e, GREYC, 2.5); return false }
            self.captureDone("the key is now " + keyLabel(self.settings.keys[id])); return true
        }, { [unowned self] in self.captureDone("no key pressed, kept " + keyLabel(self.settings.keys[id])) })
    }
    func captureDone(_ t: String) {
        capturing = nil; bindKeys(); say(t, GREYC, 2); changed()
    }
    func setMods(_ which: String, _ m: [String]) {
        if let e = settings.setMods(which, m) { say(e, GREYC, 2.5) } else { bindKeys() }
        changed()
    }
    func resetKeys() { settings.resetKeys(); bindKeys(); say("keys back to the defaults", GREYC, 1.6); changed() }
}

// MARK: the three permissions: what is allowed, and the way to the page that allows the rest

enum Permissions {
    static func state() -> (access: Bool, input: Bool, screen: Bool, all: Bool) {
        let a = AXIsProcessTrusted()
        // a listen-only tap is allowed with Accessibility too (measured 30.10.2026: the recording worked with only that)
        let i = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted || a
        let s = CGPreflightScreenCaptureAccess()
        return (a, i, s, a && i && s)
    }
    // the page of the first permission still missing
    static func openMissing() {
        let p = state()
        ask(!p.access ? "Accessibility" : !p.screen ? "ScreenCapture" : "ListenEvent")
    }
    // asks once through the system (which adds the app to the list), then opens the page itself
    static func ask(_ pane: String) {
        switch pane {
        case "ScreenCapture": _ = CGRequestScreenCaptureAccess()
        case "ListenEvent": _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        default: _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane)!)
    }
}

// MARK: the host the language runs on

final class MacHost: ScriptHost {
    var stopped = false
    var paused = false                       // v41: this one run paused from the Dashboard (the global PauseGate is separate)
    var jobId = 0, jobName = ""              // v41: for the run log
    var clicks = 0, lastClick: CGPoint?      // v41: clicks this run posted, and where the last one went
    var speed = 1.0, clickDelay = 0.0
    var lastClickAt = 0.0
    let src = CGEventSource(stateID: .hidSystemState)
    var e: Engine { Engine.shared }

    // v29: check() is the step boundary: it stops (the stop key, TAKE OVER) and it holds while paused (Pause.swift)
    func check() throws {
        if stopped { throw ScriptStopped() }
        if PauseGate.shared.paused { PauseGate.shared.gate { self.stopped } }
        if paused { holdOwn() }
        if stopped { throw ScriptStopped() }
    }
    /// v41: this run's own pause: waits between steps until it is resumed or stopped; returns the seconds waited
    @discardableResult func holdOwn() -> Double {
        guard paused else { return 0 }
        let t0 = Date()
        while paused && !stopped { Thread.sleep(forTimeInterval: 0.02) }
        return Date().timeIntervalSince(t0)
    }
    func checkStop() throws { if stopped { throw ScriptStopped() } }
    func now() -> Double { Date().timeIntervalSince1970 }
    // Sleep sleeps this thread in small steps, so the stop key is felt within a hundredth of a second.
    // v29: a Sleep (pausable) holds while paused and keeps the time it still had; the short waits inside one click, drag
    // or key (pausable false) never pause, so no button or key is left half pressed while Marko has the Mac
    func wait(_ s: Double, pausable: Bool = true) throws {
        if pausable { try check() } else { try checkStop() }
        var end = now() + max(0, s)
        while now() < end {
            Thread.sleep(forTimeInterval: max(0, min(0.01, end - now())))
            try checkStop()
            if pausable && PauseGate.shared.paused { end += PauseGate.shared.gate { self.stopped }; try checkStop() }
            if pausable && paused { end += holdOwn(); try checkStop() }
        }
    }
    func sleep(_ seconds: Double) throws { try wait(seconds > 0 ? seconds / speed : 0) }

    // v24: while the input lock is on, the macro's pointer is where the macro put it, not where Marko's hand has drifted it
    func pos() -> CGPoint { InputLock.shared.pointer() ?? CGEvent(source: nil)?.location ?? .zero }
    static let BUTTONS: [String: (CGEventType, CGEventType, CGEventType, CGMouseButton)] = [
        "left": (.leftMouseDown, .leftMouseUp, .leftMouseDragged, .left),
        "right": (.rightMouseDown, .rightMouseUp, .rightMouseDragged, .right),
        "middle": (.otherMouseDown, .otherMouseUp, .otherMouseDragged, .center),
    ]
    func mouse(_ t: CGEventType, _ p: CGPoint, _ b: CGMouseButton, _ mods: [String], _ clicks: Int? = nil) {
        guard let ev = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: b) else { return }
        ev.flags = KeyMap.flags(mods)
        if b == .center { ev.setIntegerValueField(.mouseEventButtonNumber, value: 2) }
        if let c = clicks { ev.setIntegerValueField(.mouseEventClickState, value: Int64(c)) }
        ev.markedPost()
    }
    func move(_ p: CGPoint) {
        InputLock.shared.notePointer(p)
        CGWarpMouseCursorPosition(p); CGAssociateMouseAndMouseCursorPosition(1)
        mouse(.mouseMoved, p, .left, [])
    }
    func mouseMove(_ x: Double, _ y: Double) throws { try check(); move(CGPoint(x: x, y: y)) }
    func click(_ button: String, _ x: Double?, _ y: Double?, _ times: Int, _ mods: [String]) throws {
        try check()
        let b = MacHost.BUTTONS[button] ?? MacHost.BUTTONS["left"]!
        let p = (x != nil && y != nil) ? CGPoint(x: x!, y: y!) : pos()
        // the rhythm setting: every click at least this long after the last one
        if clickDelay > 0 { let since = now() - lastClickAt; if since < clickDelay { try wait(clickDelay - since) } }
        Spotlight.shared.focusPoint(p)        // v51: the spotlight's hole goes to what is clicked first
        move(p); try wait(0.01, pausable: false)
        let n = max(1, times)
        for i in 1...n {
            mouse(b.0, p, b.3, mods, i); mouse(b.1, p, b.3, mods, i)
            if i < n { try wait(0.06, pausable: false) }
        }
        clicks += 1; lastClick = p
        lastClickAt = now()
    }
    func buttonDownUp(_ button: String, _ down: Bool, _ x: Double?, _ y: Double?, _ mods: [String]) throws {
        try check()
        let b = MacHost.BUTTONS[button] ?? MacHost.BUTTONS["left"]!
        let p = (x != nil && y != nil) ? CGPoint(x: x!, y: y!) : pos()
        move(p); mouse(down ? b.0 : b.1, p, b.3, mods)
    }
    func drag(_ button: String, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ mods: [String]) throws {
        try check()
        let b = MacHost.BUTTONS[button] ?? MacHost.BUTTONS["left"]!
        move(CGPoint(x: x1, y: y1)); try wait(0.02, pausable: false)
        mouse(b.0, CGPoint(x: x1, y: y1), b.3, mods)
        for i in 1...12 {
            let t = Double(i) / 12
            mouse(b.2, CGPoint(x: x1 + (x2 - x1) * t, y: y1 + (y2 - y1) * t), b.3, mods)
            try wait(0.015, pausable: false)
        }
        mouse(b.1, CGPoint(x: x2, y: y2), b.3, mods)
        lastClickAt = now()
    }
    func mousePos() -> (Int, Int) { let p = pos(); return (Int(p.x.rounded()), Int(p.y.rounded())) }
    func code(_ name: String) throws -> CGKeyCode {
        guard let c = KeyMap.codes[name] else { throw ScriptError(line: nil, msg: "no key called {\(name)}") }
        return CGKeyCode(c)
    }
    func keyEvent(_ c: CGKeyCode, _ down: Bool, _ mods: [String]) {
        guard let ev = CGEvent(keyboardEventSource: src, virtualKey: c, keyDown: down) else { return }
        ev.flags = KeyMap.keyFlags(c, mods); ev.markedPost()
    }
    /// v59: one chord with no script running, as the keyboard sends it (`macro quick press`, for tests)
    static func pressChord(_ code: Int, _ mods: [String], keypad: Bool) {
        let src = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let ev = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: down) else { continue }
            var f = KeyMap.keyFlags(CGKeyCode(code), mods); if keypad { f.insert(.maskNumericPad) }
            ev.flags = f; ev.markedPost()
        }
    }
    func key(_ mods: [String], _ name: String) throws {
        try check()
        let c = try code(name)
        keyEvent(c, true, mods); keyEvent(c, false, mods)
        try wait(0.012, pausable: false)
    }
    func keyDownUp(_ name: String, _ down: Bool, _ mods: [String]) throws { try check(); keyEvent(try code(name), down, mods) }
    // any character, including ones with no key: typed as text, like hs.eventtap.keyStrokes
    func type(_ text: String) throws {
        for ch in text {
            try check()
            let u = Array(String(ch).utf16)
            for down in [true, false] {
                guard let ev = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: down) else { continue }
                ev.flags = []
                ev.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
                ev.markedPost()
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }
    func wheel(_ dir: String, _ times: Int, _ mods: [String]) throws {
        try check()
        var dx: Int32 = 0, dy: Int32 = 0
        switch dir { case "down": dy = -Int32(times); case "up": dy = Int32(times)
        case "left": dx = Int32(times); case "right": dx = -Int32(times); default: break }
        if let ev = CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0) {
            ev.flags = KeyMap.flags(mods); ev.markedPost()
        }
        try wait(0.05)
    }
    // the search runs on this thread (the player's own), so the main thread is free and the spinner turns
    func imageSearch(_ file: String, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) throws -> ImageHit? {
        try check()
        let path = Pictures.path(file)
        guard has(path) else { e.say("no picture called " + file, GREYC, 2); return nil }
        let region = e.regionFor(file, x1, y1, x2, y2)
        DispatchQueue.main.async { Overlay.shared.spinStart() }
        defer { DispatchQueue.main.async { Overlay.shared.spinEnd() } }
        let r = Eye.search(path, region: region)
        try check()
        return r
    }
    func ocrLines(_ spec: String) -> [OcrLine] { Ocr.read(spec).lines }
    func noteImageClick(_ file: String, _ hit: ImageHit?, _ button: String, _ x: Double, _ y: Double, _ clicked: Bool) {
        var o: [String: Any] = ["event": "click_image", "name": jobName, "id": jobId, "image": file, "clicked": clicked, "button": button]
        if let h = hit { o["score"] = (h.score * 1000).rounded() / 1000; o["match"] = [Int(h.x), Int(h.y), Int(h.w), Int(h.h)] }
        if clicked { o["point"] = [Int(x.rounded()), Int(y.rounded())] }
        else { o["note"] = "second search found nothing: no click posted" }
        RunLog.shared.add(o)
    }
    func searchHold(_ on: Bool) { DispatchQueue.main.async { on ? Overlay.shared.spinStart() : Overlay.shared.spinEnd() } }
    func pixel(_ x: Double, _ y: Double) -> String { Eye.pixel(x, y) }
    func say(_ text: String, _ long: Bool) { e.sayWhilePlaying(text, long ? 3 : 1.6) }
    func run(_ what: String) {
        let w = what.hasPrefix("~") ? HOME + what.dropFirst() : what
        PauseGate.shared.gate { self.stopped }; if stopped { return }      // v29
        DispatchQueue.main.async {
            if w.hasPrefix("http://") || w.hasPrefix("https://") || w.hasPrefix("file:") { NSWorkspace.shared.open(URL(string: w)!); return }
            // v9 (1.11.2026, for Elevate Media Project Monitor's ▶ FINISH): an executable file (a script, a .command) is RUN,
            // as AutoHotkey's Run does, with any words after it as its arguments; a document or an app is opened as before
            let parts = w.split(separator: " ", maxSplits: 1).map(String.init)
            let exe = FileManager.default.isExecutableFile(atPath: w) ? w : parts[0]
            var dir: ObjCBool = false
            if exe.hasPrefix("/"), !exe.hasSuffix(".app"), FileManager.default.fileExists(atPath: exe, isDirectory: &dir), !dir.boolValue,
               FileManager.default.isExecutableFile(atPath: exe) {
                let p = Process(); p.executableURL = URL(fileURLWithPath: exe)
                if exe != w, parts.count > 1 { p.arguments = parts[1].split(separator: " ").map(String.init) }
                p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
                try? p.run(); return
            }
            if w.hasPrefix("/") { NSWorkspace.shared.open(URL(fileURLWithPath: w)); return }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = ["-a", w]
            try? p.run()
        }
    }
    func onMain<T>(_ f: () -> T) -> T { Thread.isMainThread ? f() : DispatchQueue.main.sync(execute: f) }
    func findApp(_ title: String) -> NSRunningApplication? {
        let t = title.lowercased()
        return NSWorkspace.shared.runningApplications.first { ($0.localizedName ?? "").lowercased() == t }
            ?? NSWorkspace.shared.runningApplications.first { ($0.localizedName ?? "").lowercased().contains(t) && $0.activationPolicy == .regular }
    }
    func windowOwner(_ title: String) -> pid_t? {
        let t = title.lowercased()
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.first { (($0[kCGWindowName as String] as? String) ?? "").lowercased().contains(t) }
            .flatMap { ($0[kCGWindowOwnerPID as String] as? Int).map { pid_t($0) } }
    }
    func activate(_ title: String) -> Bool {
        PauseGate.shared.gate { self.stopped }; if stopped { return false }      // v29
        return onMain {
            if let a = findApp(title) { return a.activate() }
            if let pid = windowOwner(title), let a = NSRunningApplication(processIdentifier: pid) { return a.activate() }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = ["-a", title]
            try? p.run(); p.waitUntilExit()
            return p.terminationStatus == 0
        }
    }
    func winExists(_ title: String) -> Bool { onMain { findApp(title) != nil || windowOwner(title) != nil } }
    // WinActive (v17, 4.11.2026): the front app's name contains the title, without case
    func winActive(_ title: String) -> Bool {
        onMain { (NSWorkspace.shared.frontmostApplication?.localizedName ?? "").lowercased().contains(title.lowercased()) }
    }
    // MenuSelect (v6, 31.10.2026): the app's menu bar through Accessibility, each name matched without case, "…" = "..."
    func menuSelect(_ title: String, _ path: [String]) -> Bool {
        PauseGate.shared.gate { self.stopped }; if stopped { return false }      // v29
        guard let app = onMain({ findApp(title) ?? windowOwner(title).flatMap { NSRunningApplication(processIdentifier: $0) } }) else { return false }
        func clean(_ s: String) -> String { s.replacingOccurrences(of: "…", with: "...").lowercased().trimmingCharacters(in: .whitespaces) }
        func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
        func kids(_ e: AXUIElement) -> [AXUIElement] { (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        guard let bar = attr(ax, kAXMenuBarAttribute) else { return false }
        var level = [bar as! AXUIElement]
        for (n, name) in path.enumerated() {
            // the items of this level: the bar's items, or the items of the open menu under the last item
            let items = level.flatMap { kids($0) }.flatMap { (attr($0, kAXRoleAttribute) as? String) == "AXMenu" ? kids($0) : [$0] }
            guard let hit = items.first(where: { clean((attr($0, kAXTitleAttribute) as? String) ?? "") == clean(name) })
                ?? items.first(where: { clean((attr($0, kAXTitleAttribute) as? String) ?? "").hasPrefix(clean(name)) }) else { return false }
            if n == path.count - 1 { return AXUIElementPerformAction(hit, kAXPressAction as CFString) == .success }
            level = [hit]
        }
        return false
    }
    // WinGetPos (v6): a window whose title contains the text, else the app's biggest window (CGWindowList, screen points)
    func winGetPos(_ title: String) -> (Double, Double, Double, Double)? {
        let t = title.lowercased()
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        func rect(_ w: [String: Any]) -> CGRect? { (w[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
        if let w = list.first(where: { (($0[kCGWindowName as String] as? String) ?? "").lowercased().contains(t) }), let r = rect(w) {
            return (Double(r.minX), Double(r.minY), Double(r.width), Double(r.height))
        }
        guard let app = onMain({ findApp(title) }) else { return nil }
        let mine = list.filter { ($0[kCGWindowOwnerPID as String] as? Int).map { pid_t($0) } == app.processIdentifier && ($0[kCGWindowLayer as String] as? Int) == 0 }
        guard let r = mine.compactMap(rect).max(by: { $0.width * $0.height < $1.width * $1.height }) else { return nil }
        return (Double(r.minX), Double(r.minY), Double(r.width), Double(r.height))
    }
    func winOp(_ op: String, _ args: [String]) -> (Bool, String) { PauseGate.shared.gate { self.stopped }; if stopped { return (false, "stopped") }; return op.hasPrefix("layout") ? Layouts.fromInbox(op + ":", args.first ?? "") : WinMgr.fromInbox(op + ":", args.joined(separator: " | ")) }
    // Recalibrate "name" (v8): runs on the player's thread, so the pictures it takes do not stop the window
    func recalibrate(_ name: String) -> (Bool, String) {
        let r = Recal.recalibrate(name.isEmpty ? e.playName : name)
        return (r.ok, r.summary)
    }
    func clipboard() -> String { onMain { NSPasteboard.general.string(forType: .string) ?? "" } }
    func setClipboard(_ v: String) { onMain { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(v, forType: .string) } }
    func screen() -> (Double, Double) { onMain { let f = NSScreen.main?.frame ?? .zero; return (Double(f.width), Double(f.height)) } }
    func expand(_ p: String) -> String { p.hasPrefix("~/") ? HOME + p.dropFirst(1) : p }
    func fileExist(_ p: String) -> Bool { has(expand(p)) }
    func fileRead(_ p: String) -> String { readText(expand(p)) ?? "" }
    func fileAppend(_ text: String, _ p: String) {
        let path = expand(p)
        if !has(path) { fm.createFile(atPath: path, contents: nil) }
        if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(text.data(using: .utf8)!); h.closeFile() }
    }
}

// MARK: the status line and the spinner, bottom middle of the screen with the pointer (his request 6.9.2026)

final class Overlay {
    static let shared = Overlay()
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    let label = NSTextField(labelWithString: "")
    let dot = NSView()
    let spin = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    let spinView = SpinnerView()
    var hide: DispatchWorkItem?
    var depth = 0

    init() {
        for p in [panel, spin] {
            p.level = .statusBar; p.isOpaque = false; p.backgroundColor = .clear; p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .stationary]; p.hasShadow = false; p.canHide = false     // v34
        }
        let v = NSView(); v.wantsLayer = true
        v.layer?.backgroundColor = NSColor(srgbRed: 0.04, green: 0.05, blue: 0.06, alpha: 0.92).cgColor
        v.layer?.cornerRadius = 5
        dot.wantsLayer = true; dot.layer?.cornerRadius = 4; dot.frame = NSRect(x: 8, y: 9, width: 8, height: 8)
        label.font = .systemFont(ofSize: 11); label.textColor = .white
        v.addSubview(dot); v.addSubview(label); panel.contentView = v
        spin.contentView = spinView
    }
    func place(_ p: NSPanel, w: CGFloat, h: CGFloat) {
        let m = NSEvent.mouseLocation
        let f = (NSScreen.screens.first { $0.frame.contains(m) } ?? NSScreen.main!).frame
        // centred along the bottom edge, a little above it to clear the Dock
        p.setFrame(NSRect(x: f.midX - w / 2, y: f.minY + 46, width: w, height: h), display: true)
    }
    // v15 (Marko, 3.11.2026: "reprogram the Macro Recorder to write its messages and statuses on the menu bar, not on
    // the nose of the user"): every word goes beside the menu bar icon (a coloured dot and the text), nothing on screen
    // v70 (27.12.2026): not beside the icon any more: whole in the card under the pointer and in the first line of the menu (App.statusWords)
    var text = "", busy = false
    func show(_ t: String, _ c: NSColor, for secs: Double? = nil, after: (() -> Void)? = nil) {
        text = t
        hide?.cancel(); hide = nil
        if let s = secs {
            let job = DispatchWorkItem { [weak self] in
                if let a = after { a() } else { self?.text = "" }
            }
            hide = job; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: job)
        }
    }
    func off() { hide?.cancel(); hide = nil; text = "" }
    // reference counted, so a ClickImage that looks again and again keeps one steady "…" in the menu bar
    func spinStart() { depth += 1; if depth == 1 { busy = true } }
    func spinEnd() { depth = max(0, depth - 1); if depth == 0 { busy = false } }
    func spinKill() { depth = 0; busy = false }
}

final class SpinnerView: NSView {
    var angle: CGFloat = 0
    var timer: Timer?
    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in self?.angle -= 0.5; self?.needsDisplay = true }
    }
    func stop() { timer?.invalidate(); timer = nil }
    override func draw(_ r: NSRect) {
        NSColor(srgbRed: 0.04, green: 0.05, blue: 0.06, alpha: 0.92).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        let cx: CGFloat = 15, cy: CGFloat = bounds.midY, rad: CGFloat = 8
        // a turning arc of short segments, brightest at the head
        for i in 0..<12 {
            let a = angle - CGFloat(i) * (2 * .pi / 12)
            ONC.withAlphaComponent(0.15 + 0.85 * (1 - CGFloat(i) / 12)).setStroke()
            let p = NSBezierPath(); p.lineWidth = 2.4; p.lineCapStyle = .round
            p.move(to: NSPoint(x: cx + cos(a) * (rad - 3), y: cy + sin(a) * (rad - 3)))
            p.line(to: NSPoint(x: cx + cos(a) * rad, y: cy + sin(a) * rad)); p.stroke()
        }
        ("searching for a pattern" as NSString).draw(at: NSPoint(x: 30, y: cy - 8),
            withAttributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.white.withAlphaComponent(0.95)])
    }
}
