// UIApi.swift: v43 (28.11.2026). The recorder window's own API on 127.0.0.1:8829, in the style of /dashboard/open: so a test or a
// screenshot can bring up the window, a stored macro, a dialog, without a click or a key on Marko's screen.
//   POST /ui/open {focus: false}       the window on the screen without taking the keyboard; answers its window number;
//                                      v65: a closed window always comes up on the Mac's own display and that place is not
//                                      saved; {display: "saved"} = where he left it, as when he opens it himself
//   POST /ui/preview {macro: "name"}   shows that stored macro in the script view WITHOUT loading it into the player
//                                      (settings.json is not touched); ends by itself after 5 minutes without a call, or /ui/reset
//   POST /ui/dialog {kind}             opens the insert dialog: key, click, move, drag, wheel, text, image, waittext, window
//   POST /ui/select {line} / /ui/edit {line}   selects line N (from 1) / opens its Edit dialog
//   GET  /ui/text                      v61: the text of the editor, its line numbers as drawn ("!3" = line 3 cannot run), locked
//   POST /ui/key {chars}               v61: these keys pressed in the text (\t = Tab, \r = Return); /ui/undo; /ui/play; /ui/lock {on}
//   POST /ui/double-click {line}, /ui/sleep {ms, all}   v61: the Sleep dialog of that line, and its OK
//   POST /ui/close-dialog              closes the dialog (a capture that waits in it is cancelled)
//   POST /ui/reset                     the window shows the player's macro again
//   GET /ui                            v60: version, quick_keys ("7 8"), keypad_alone, update_status, unsaved, shown_macro;
//                                      v65 frame [x, y, w, h] from the top left, display (built-in or its name), place (his, test)
//                                      v61 row: {control: x, w, mid} of the command row
//   POST /ui/update                    v60: the click on the version; POST /ui/keypad-alone {on}: the switch;
//   POST /ui/keypad-keys {keys: numpad|row}, /ui/keypad-event {code, mods}   v69: which keys KEYPAD takes; a made-up key for tests;
//                                      GET /ui: keypad_keys, menu_icon, menu_colour, menu_icon_width, menu_title, menu_status (v70)
//                                      POST /ui/load {macro}: a stored macro into the player
//   POST /ui/tab {tab}                 v66: macro or library; POST /ui/record {on}: the Record button; the rows: /history (History.swift)
//   GET /ui/quick                      v64: the 16 keypad keys: key, name, empty, live (false = the key's own copy, its macro is deleted)
//   POST /ui/quick-edit {key}          v64: a pick in the Quick Assign Editor: that key's macro in the editor, unlocked
//   POST /ui/save                      v64: cmd S; v67: every edit is saved 2 s after the last key anyway, and before any route that
//                                      brings another macro; GET /ui: save_state (unsaved, saved)
//   POST /ui/name {name}               v66: typed into the name box and the box left; /ui/new: New macro; /ui/library-open {macro}: a click
//                                      in the Library; GET /ui: name, name_box
//   GET  /ui/library, POST /ui/library/open|run|hotkey|delete {name}   v68: the buttons of a LIBRARY row (Library.swift)
//   GET  /ui/library?sort=name|created|hotkey&order=asc|desc, POST /ui/library/sort {by}: a click on that header   v72
//   POST /ui/speed {speed: 2} or {typed: "2x"}   v71: the playback speed; typed = as into the box, and the box left; GET /ui: speed, speed_box
//   POST /ui/close                     the window off the screen (a capture that waits is cancelled)
// A screenshot of the window without a click: `screencapture -l <window_number> file.png`.
import SwiftUI

final class UIBridge: ObservableObject {
    static let shared = UIBridge()
    @Published var seq = 0
    @Published var updateStatus = ""         // v60: the updater's short line, beside the version
    var shown: String?                       // v60: the macro the window shows
    var unsaved = false                      // v60: changes in the window that are in no file
    var saveState = ""                       // v67: the word in the status line: unsaved, saved, or nothing
    var flush: (() -> Bool)?                 // v67: what is typed is written now; false = something could not be kept
    /// v67: the edits are saved first; true = something is left (an open dialog, an emptied macro)
    func busy() -> Bool { _ = flush?(); return unsaved }
    weak var code: CodeText?                     // v61: the text editor of the window
    var dialogOpen = false, dirty = false
    var tab = "macro"                             // v66: macro or library
    var speedBox = ""                             // v71: what the speed box shows
    var name = "", nameBox = ""                   // v66: the name of the open macro; what stands in the box (empty while it has none)
    var row: [String: CGRect] = [:]              // v61: where each control of the command row stands (points in the window, y down)
    var command: [String: Any] = [:]
    func send(_ c: [String: Any]) { command = c; seq += 1 }
}

/// v61: the smallest width of the window: the command row whole, also while recording with 16 key signs (it needs 1247)
let ROW_WIDTH: CGFloat = 1250

extension View {
    /// v61: a control of the command row tells its place, so a test can see that all stand on one middle line
    func inRow(_ name: String) -> some View {
        background(GeometryReader { g in
            Color.clear.onAppear { UIBridge.shared.row[name] = g.frame(in: .global) }.onChange(of: g.frame(in: .global)) { UIBridge.shared.row[name] = $0 }
                .onDisappear { UIBridge.shared.row[name] = nil }
        })
    }
}

/// v60: the version as the bundle says it (build.sh writes it there from VERSION)
let BUNDLE_VERSION = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? String(VERSION)

extension Updater {
    /// why the app may not restart now; nil = it may
    static var holdBack: String? {
        let e = Engine.shared
        if InputLock.shared.state == .on || GuardBook.shared.finishing { return "a session holds the keyboard" }
        if e.playing { return "a macro runs" }
        if e.recording { return "recording" }
        if UIBridge.shared.unsaved { return "save the macro first" }
        if !EditorWindow.open.isEmpty { return "close the editor first" }
        if InputCapture.shared.armed || e.capturing != nil || NSApp.modalWindow != nil { return "a question is open" }
        return nil
    }
    /// the version at the top right: look for a new release and start it
    static func click() {
        _ = UIBridge.shared.flush?()
        if let why = holdBack { UIBridge.shared.updateStatus = why; return }
        checkAtStart(delay: 0, manual: true)
    }
}

enum UIApi {
    static func ask(_ c: [String: Any]) {
        UIBridge.shared.send(c)
        // v62: a call brings no event, and the undo manager ends a step only when one has passed: an empty one follows, as after a key
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            if let e = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                          context: nil, subtype: 0, data1: 0, data2: 0) { NSApp.postEvent(e, atStart: false) }
        }
    }
    static func api(_ method: String, _ path: String, _ j: [String: Any]) -> ([String: Any], Int) {
        guard let d = NSApp.delegate as? AppDelegate, let w = d.window else { return (["ok": false, "error": "no window yet"], 409) }
        func ask(_ op: String) { UIApi.ask(j.merging(["op": op]) { $1 }) }
        switch (method, path) {
        case (_, _) where path == "/ui/library" || path.hasPrefix("/ui/library/") || path.hasPrefix("/ui/library?"): return LibraryApi.api(method, path, j)          // v68
        case ("POST", "/ui/open"):
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            d.place(test: j["display"] as? String != "saved")       // v65: only a closed window; one on the screen is never moved
            if j["focus"] as? Bool ?? true { d.show() } else { w.orderFrontRegardless() }
            return (["ok": true, "window_number": w.windowNumber, "version": VERSION], 200)
        case ("POST", "/ui/close"):
            InputCapture.shared.cancel()
            _ = UIBridge.shared.flush?()
            ask("reset")
            w.orderOut(nil)
            return (["ok": true], 200)
        case ("POST", "/ui/preview"), ("POST", "/ui/dialog"), ("POST", "/ui/select"), ("POST", "/ui/edit"),
             ("POST", "/ui/key"), ("POST", "/ui/undo"), ("POST", "/ui/play"), ("POST", "/ui/double-click"), ("POST", "/ui/lock"), ("POST", "/ui/sleep"),
             ("POST", "/ui/close-dialog"), ("POST", "/ui/reset"), ("POST", "/ui/tab"), ("POST", "/ui/save"), ("POST", "/ui/name"):
            ask(String(path.dropFirst("/ui/".count)))
            return (["ok": true, "window_number": w.windowNumber], 200)
        case ("POST", "/ui/new"), ("POST", "/ui/library-open"):          // v66: a question over unsaved changes would stop the caller
            if UIBridge.shared.busy() || Engine.shared.recording { return (["ok": false, "error": "unsaved changes or a recording"], 409) }
            if path == "/ui/library-open", !Macros.exists(j["macro"] as? String ?? "") { return (["ok": false, "error": "no such macro"], 404) }
            ask(String(path.dropFirst("/ui/".count)))
            return (["ok": true, "window_number": w.windowNumber], 200)
        case ("POST", "/ui/speed"):               // v71
            if let t = j["typed"] as? String { ask("speed"); return (["ok": true, "typed": t], 200) }
            guard let v = (j["speed"] as? NSNumber)?.doubleValue, Engine.shared.setSpeed(v) else { return (["ok": false, "error": "send {\"speed\": 0.1 to 20}"], 409) }
            return (["ok": true, "speed": v], 200)
        case ("GET", "/ui/quick"): return (["ok": true, "slots": Engine.shared.quickSlots()], 200)
        case ("POST", "/ui/quick-edit"):          // v64
            let e = Engine.shared, k = QuickKeys.key(j["key"] as? String ?? "")
            if UIBridge.shared.busy() || e.recording { return (["ok": false, "error": "unsaved changes or a recording"], 409) }
            guard let k, let p = e.quick.play(k.id) else { return (["ok": false, "error": "no such quick key, or it is empty"], 404) }
            UIApi.ask(["op": "quick-edit", "key": k.id])
            return (["ok": true, "name": p.name, "live": p.live], 200)
        case ("POST", "/ui/update"):              // v60: the click on the version
            Updater.click()
            return (["ok": true, "update_status": UIBridge.shared.updateStatus], 200)
        case ("POST", "/ui/load"):                // v60: {macro}: the stored macro comes into the player, as a pick in the list does
            let e = Engine.shared, n = j["macro"] as? String ?? ""
            if UIBridge.shared.busy() || e.playing || e.recording { return (["ok": false, "error": "unsaved changes, a macro or a recording"], 409) }
            guard Macros.exists(n), e.loadMacro(n, quiet: true) else { return (["ok": false, "error": "no macro called " + n], 404) }
            return (["ok": true, "shown_macro": n], 200)
        case ("POST", "/ui/record"):              // v63: {on}: the Record button; what it records is a macro of the Library (v72)
            let e = Engine.shared, on = j["on"] as? Bool ?? !e.recording
            if on && (UIBridge.shared.busy() || e.playing) { return (["ok": false, "error": "unsaved changes or a macro runs"], 409) }
            if on != e.recording { e.toggleRecording() }
            return (["ok": e.recording == on, "recording": e.recording, "macro": on ? "" : e.current ?? "", "history_row": on ? "" : e.settings.historyRow ?? e.history.rows.first { $0.macro == e.current }?.id ?? ""], e.recording == on ? 200 : 409)
        case ("POST", "/ui/keypad-alone"):        // v60: {on: true|false}
            guard let on = j["on"] as? Bool else { return (["ok": false, "error": "send {\"on\": true} or {\"on\": false}"], 409) }
            Engine.shared.setKeypadAlone(on)
            return (["ok": true, "keypad_alone": on], 200)
        case ("POST", "/ui/keypad-keys"):         // v69: {keys: numpad|row}
            guard let k = j["keys"] as? String, ["numpad", "row"].contains(k) else { return (["ok": false, "error": "send {\"keys\": \"numpad\"} or {\"keys\": \"row\"}"], 409) }
            Engine.shared.setKeypadRow(k == "row")
            return (["ok": true, "keypad_keys": k], 200)
        case ("POST", "/ui/keypad-event"):        // v69: {code, mods}: a made-up key, for tests; what it runs is really run, nothing is typed
            guard let c = j["code"] as? Int, (0..<128).contains(c) else { return (["ok": false, "error": "send {\"code\": 26, \"mods\": []}"], 409) }
            return (["ok": true, "taken": KeyRemap.shared.tryKey(c, j["mods"] as? [String] ?? [])], 200)
        case ("GET", "/ui/text"):
            guard let c = UIBridge.shared.code else { return (["ok": false, "error": "no editor yet"], 409) }
            c.check()
            return (["ok": true, "text": c.text, "locked": c.locked, "line": c.caretLine, "numbers": (1...c.lines.count).map { c.label($0) },
                     "problems": Dictionary(uniqueKeysWithValues: c.problems.map { (String($0.key), $0.value) }), "dialog": UIBridge.shared.dialogOpen, "dirty": UIBridge.shared.dirty], 200)
        case ("GET", "/ui"):
            let e = Engine.shared, shown = UIBridge.shared.shown ?? e.current        // never opened yet: the player's macro
            let f = w.frame, on = w.screen, top = NSScreen.screens.first?.frame.maxY ?? 0
            return (["ok": true, "frame": [f.minX, top - f.maxY, f.width, f.height].map { Int($0.rounded()) },
                     "display": on.map { Screens.isBuiltIn($0) ? "built-in" : $0.localizedName } ?? "", "place": w.frameAutosaveName.isEmpty ? "test" : "his",
                     "visible": w.isVisible, "window_number": w.windowNumber, "capture_armed": InputCapture.shared.armed,
                     "version": BUNDLE_VERSION, "update_status": UIBridge.shared.updateStatus, "unsaved": UIBridge.shared.unsaved, "save_state": UIBridge.shared.saveState,
                     "shown_macro": shown ?? "", "quick_keys": e.quick.signs(shown).joined(separator: " "),
                     "speed": e.settings.speed, "speed_box": UIBridge.shared.speedBox,
                     "keypad_alone": e.settings.keypadAlone, "keypad_keys": e.settings.keypadKeys, "menu_icon": AppDelegate.ICON, "menu_colour": d.iconColour == .systemRed ? "red" : d.iconColour == ONC ? "#e9853b" : "#a5998a",
                     "menu_icon_width": Double(d.statusItem?.button?.image?.size.width ?? 0), "menu_title": d.statusItem?.button?.title ?? "", "menu_status": d.wordsItem?.title ?? "", "tab": UIBridge.shared.tab, "name": UIBridge.shared.name, "name_box": UIBridge.shared.nameBox, "recording": e.recording,
                     "row": UIBridge.shared.row.mapValues { ["x": $0.minX, "w": $0.width, "mid": $0.midY] }], 200)
        default:
            return (["error": "no such route"], 404)
        }
    }
}
