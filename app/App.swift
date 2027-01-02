// Macro Recorder (Mantra): records what Marko does and writes it down as a script he can read and edit, plays it,
// ten slots on the digit keys, a script editor, and an eye that finds a button from a picture of it.
// The Swift app that replaces macro.lua, script.lua, slots.lua, settings_page.lua, editor_page.lua and find.py under
// Hammerspoon (Marko, 30.10.2026: "please convert the app open on the MacBook Display Recorder to a Swift app").
// Same folder (~/.mantra_macro), same settings.json, same .ahk macros, same keys. The page on :8829 is now this window;
// the editor and the language are windows of their own. The first row is MACRO RECORDER  ON  OFF with the ✕ far right
// (swift-apps.md): OFF lets go of the keys and quits, ✕ closes the window only and the keys keep working.
// v1 (30.10.2026): the conversion.
// v2 (30.10.2026, Marko: "open permissions for screen capture or whatever is missing"): a PERMISSIONS section, and
// Screen Recording asked at start when it is missing (never at login).
// v3 (30.10.2026, Marko: "If permissions are not set, it needs to have text in the top right: Permissions"): PERMISSIONS
// in amber at the top right while one is missing; a click opens that page in System Settings.
// v4 (31.10.2026, Marko: "Each needs to have the same user interface elements. On, off and top."): TOP on the first
// row (the window above every other, the setting "onTop" it already had, applied at launch); KEEP ON TOP and QUIT go
// (TOP and OFF do the same; swift-apps.md "No QUIT"); every word an Accessibility button with a fixed identifier.
// v8 (1.11.2026, Marko: "build a function called recalibrate"): a recording stores the view of every window clicked in;
// RECAL (button, `macro recalibrate`, Recalibrate "name") moves the clicks to where that window is now, by its picture;
// AUTO RECALIBRATE does it before a macro plays when its window moved. Recalibrate.swift, Coords.swift.
// v24 (13.11.2026, Marko: "simply copy the system from the phone to this Mac"): THE INPUT LOCK (Lock.swift, a port of the
// phone's Lock.kt): while any macro runs a thin bar at the top says CLAUDE · what · time left, an event tap swallows his
// hands, TAKE OVER gives the Mac back; macro lock / unlock / lock-status / request, and 127.0.0.1:8829 like the phone.
// v29 (16.11.2026, Marko: "All our tools need to be paused at the same time and need to have this kind of API calls to be
// stopped."): PAUSE / RESUME (Pause.swift): macros stop between steps and continue where they stopped, his hands are free
// while paused, PAUSED in orange in the menu bar; POST :8829/pause /resume, GET /pause; `macro pause|resume|pause-status`.
// And the updater (Updater.swift, MANTRA_MANIFEST kits/mac-updater): it asks to update at start.
// v33 (22.11.2026): quitting is refused while the input lock is held; the blob's ✕ and sticky body answer Accessibility presses.
// v34 (25.11.2026): the input guard as a LEASE (4 s idle, 60 s cap renewed once, 90 s watchdog, holder gone = lifted, queue),
// the bar always on screen (canHide false, screen-saver level, checked every second), ⌃⌥⌘Esc and POST /release-all, his
// app = where his hands last were, keys after an app switch to the clipboard (Lock.swift, Guard.swift).
// v31 (19.11.2026): the save-dialog workflow uses the existing capture, Accessibility and OCR tools; file-rename safely
// renames one regular file in place, preserves its extension and refuses to overwrite a destination.
// v32 (22.11.2026, Marko: "the text blob which needs to pop up and if something needs to be said to me while I'm working on
// computer and you are working in the background ... You can use the computer now."): `macro blob "<text>"` (Blob.swift): a
// quiet panel top centre on the screen where he works, never takes focus; and by itself, when the input lock is released and
// no other lock follows within two seconds, "You can use the computer now". POST :8829/blob, GET /blobs, ~/.mantra_macro/blob_log.jsonl.
// v59 (27.12.2026, Marko: "we are writing macro to numeric keyboard numbers"): QUICK ASSIGN, the drop-down at the end of the
// command row: a macro is stored under one of the 16 keypad keys and runs with ⌃⌥⌘ + that key (QuickKeys.swift, `macro quick`).
// v60 (27.12.2026, Marko: "top right, I want to see version number"): v<N> at the top right, a click updates; the updater asks no
// question and waits while a macro runs, a session holds the keyboard or something is unsaved. The signs of the keys the shown
// macro is on stand beside the Quick assign icon. KEYPAD ALONE: a switch; a keypad key with a macro runs it with no modifiers.
// v61 (27.12.2026, Marko: "make macro editor normal text editor ... Instead of edit button, make a lock"): the script is plain text
// (CodeEditor.swift), LOCK, '!' before the number of a line that cannot run and Tab corrects it (SyntaxFix.swift), Change all sleeps.
// v63 (27.12.2026, Marko: "Make a History tab ... I don't need to manually save"): every recording is a row in the History
// (History.swift) the moment it stops; edits go into the row; rename, run, open, save as a macro, delete.
// v64 (27.12.2026, Marko: "add a Quick Assign Editor so I can quickly switch to that macro under that number and do manual editing"):
// the pencil beside Quick assign lists the 16 keys; a pick opens that key's macro in the editor, unlocked. And his colours for every
// switch and state: "When some things are off, they are gray. When they are on, they are orange." (Color.on, Color.idle, ONC, IDLEC)
// v65 (27.12.2026, Marko: "When I open the window and put it on BenQ so I work, you are taking my window"): the window opens on the MacBook's
// own display the very first time and where he left it afterwards, on any screen (Screens.swift, `place`); a test's opening is always
// on the MacBook's own display and never becomes his place.
// v67 (27.12.2026, Marko: "I dont need [Save Changes] because after everything I type, changes are saved automatically after 2 seconds"):
// autosave, the lock as an icon in the lower right, no Delete and no Search & replace in the row; the menu-bar item has one width.
// v68 (27.12.2026, Marko: "Each macro listed there has action buttons: Open ... Run ... Hotkey ... Delete"): four buttons in every row of the
// LIBRARY (Library.swift); any key of the keyboard can be a macro's key; a deleted macro stays in the recorded list.
// v69 (27.12.2026, Marko: "Is it numeric keypad, or above the letters?"): NUMPAD | NUMBER ROW beside KEYPAD; in NUMBER ROW the ten digits do not type.
// v70 (27.12.2026, Marko: "you broke my old icon for macro recorder ... just remove padding around it"): the menu-bar icon is the dots grid in every
// state, its colour alone tells the state; the item is as wide as the icon; the words stand in the card and in the first line of the menu.
// v71 (27.12.2026, Marko: "in the UI, I need to have playback speed. When I play any macro, there should be speed applied"): the speed beside Play, a
// list and a box to type into; the setting that was only in Settings > Playback. It scales every Sleep of whatever is played, never the text.
// v72 (27.12.2026, Marko: "any recorded macro should immediately become part of library ... add columns with name and date created, and then when
// I click on a header, I will have sorting"): a recording is a macro of the LIBRARY the moment it stops, the older ones came in once
// (History.swift, intoLibrary); the LIBRARY is a table, a click on a header sorts it; deleted macros come back from its Deleted menu.
// v73 (27.12.2026): accessibility on the app's own windows runs on the main thread (AXOwn.swift): moving them with `macro ax-window` ended the app.
// v74 (27.12.2026): the guard's marker file ~/.mantra_macro/lock_held is written before the key filter starts, and removed when it cannot start.
// v75 (28.12.2026): a macro started inside the app (Play, quick keys, KEYPAD, hotkeys, Library) stops before its next action when another app,
// window or page came in front, or the target moved: the check of `macro run|do` (MACRO_SKILLS/tools/where.py), called by the app (Where.swift).
// v76 (28.12.2026): the input lock lets the key-up of a key through that was down before it came on, so a hotkey starts its macro at every press.
// v77 (28.12.2026): a lock may be asked for without its bar ({bar: false}, GUARD_BAR=0): TakeOver shows its own plate and dark.
// v78 (29.12.2026, Marko: "this kind of pop-ups does not survive more than 3 seconds. They need to be closed automatically"): a notification
// that stands longer than 3 seconds is closed by its own Close, written down before (NoticeWatch.swift; menu, `macro notices`).
import AppKit
import SwiftUI

let VERSION = 82
let APP_NAME = "Macro Recorder (Mantra)"
let RELEASES = "https://mantramacrorecorder.pages.dev"     // v7: its own website (an independent release, 31.10.2026)

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow!
    let e = Engine.shared
    var lastPerm: String?
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ n: Notification) {
        // v28: --bar-shot <file.png> "<text>": the lock bar alone, drawn off screen into a picture (no engine, no lock, no tap)
        if let i = CommandLine.arguments.firstIndex(of: "--bar-shot"), i + 2 < CommandLine.arguments.count {
            InputLock.shared.shot(CommandLine.arguments[i + 2], to: CommandLine.arguments[i + 1]); return
        }
        // v32: --blob-shot <file.png> "<text>" [info|done|ask]: one blob drawn off screen into a picture (no engine, no lock, no server)
        if let i = CommandLine.arguments.firstIndex(of: "--blob-shot"), i + 2 < CommandLine.arguments.count {
            let k = i + 3 < CommandLine.arguments.count ? BlobKind(rawValue: CommandLine.arguments[i + 3]) ?? .info : .info
            BlobCenter.shared.shot(CommandLine.arguments[i + 2], kind: k, to: CommandLine.arguments[i + 1]); return
        }
        // v60: --window-shot <file.png> <width> <quick.json> "<macro>" [alone]: the window drawn off screen, with that key file (nothing
        // of his is read or written but the macro's text; no engine, no keys, no server)
        if let i = CommandLine.arguments.firstIndex(of: "--window-shot"), i + 4 < CommandLine.arguments.count {
            let a = CommandLine.arguments
            e.quick = QuickKeys(file: a[i + 3], read: { Macros.read($0).text }); e.quick.load()
            e.current = a[i + 4]; e.settings.keypadAlone = a.contains("alone")
            UIBridge.shared.updateStatus = "newest version"
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: Double(a[i + 2]) ?? 1100, height: 480), styleMask: [.titled], backing: .buffered, defer: false)
            let v = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {}))
            w.contentView = v
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                v.layoutSubtreeIfNeeded()
                if let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: r)
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 1]))
                }
                exit(0)
            }
            return
        }
        mainMenu()
        // v34: a lock left by a run that ended while it was held is cleared and written down; his hands' app is followed;
        // the bars are rebuilt when the displays change. Launched hidden at login (LSLaunchedHidden) the app is unhidden
        // at once: a hidden app's windows never reach the screen (that is why the v33 bar no longer appeared).
        InputLock.shared.startupCheck()
        HandTracker.shared.start()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            InputLock.shared.screensChanged()
            KeyRemap.shared.rearm()              // v45: BetterDisplay makes its key tap again on a screen change; ours goes first again
        }
        // v45: an app that starts may put its own key tap ahead of ours (SoundSource, BetterDisplay): ours is made again, after it
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { KeyRemap.shared.rearm() }
        }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if NSApp.isHidden { NSApp.unhideWithoutActivation() } }
        BlobCenter.shared.start()
        e.start()
        NoticeWatch.shared.set(e.settings.noticeWatch)          // v78
        e.startAutoRuns()                        // v45: AUTO-RUN macros without a key run once, 5 s after the start
        _ = Dashboard.shared.launched            // v41: the moment the triggers were armed (the Dashboard's SINCE column)
        e.openWindow = { [weak self] in self?.toggleWindow() }
        buildWindow()
        menuBarIcon()
        let atLogin = CommandLine.arguments.contains("--login")
        // the recorder posts clicks and keys (Accessibility); at login it does not ask (swift-apps.md, login is silent)
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: !atLogin] as CFDictionary)
        if !atLogin && e.settings.autoSmall { show() }
        if !atLogin && !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        // the window notices a permission switched on in System Settings within two seconds
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            let p = Permissions.state(), k = "\(p.access)\(p.input)\(p.screen)"
            if k != self?.lastPerm { self?.lastPerm = k; self?.e.changed() }
        }
        Updater.onStatus = { UIBridge.shared.updateStatus = $0 }
        Updater.mayRestart = { Updater.holdBack == nil }
        Updater.checkAtStart()                   // v60: a newer Latest release is installed with no question
    }
    // v7 (31.10.2026, released on its own, no longer opened from the star): an icon in the menu bar, red while it
    // records, orange while it plays or KEYPAD ALONE is on, else gray (v64), with the window, record, play and quit
    var iconColour: NSColor = IDLEC
    /// v70: always the dots of a keypad, never another shape (v60 and v69 changed it with the mode); the colour tells the state
    static let ICON = "circle.grid.3x3.fill"
    static func coloredIcon(_ c: NSColor) -> NSImage? {
        let base = NSImage(systemSymbolName: ICON, accessibilityDescription: "Macro Recorder")
        guard let img = base?.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [c])) else { return base }
        img.isTemplate = false
        return img
    }
    func menuBarIcon() {
        let si = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = Self.coloredIcon(IDLEC)
        si.length = ceil(icon?.size.width ?? 17) + 8      // v70: the icon and 4 px at each side (macOS adds 1), never another width
        si.button?.image = icon
        si.button?.imagePosition = .imageOnly    // v52: icon only, no pipes; v70: no words either
        si.button?.title = ""
        let m = NSMenu()
        let wi = NSMenuItem(title: statusWords(), action: nil, keyEquivalent: "")      // v70: the words that stood beside the icon
        wi.isEnabled = false; m.addItem(wi); m.addItem(.separator()); wordsItem = wi
        m.addItem(withTitle: "Open Macro Recorder", action: #selector(openFromMenu), keyEquivalent: "").target = self
        // v41: the Dashboard: everything that is armed or running, with PLAY PAUSE STOP; the title says how many are active
        let di = NSMenuItem(title: Dashboard.shared.menuTitle(), action: #selector(openDashboard), keyEquivalent: "")
        di.target = self; m.addItem(di); dashItem = di
        m.addItem(withTitle: "Record / Stop (⌃⌥⌘R)", action: #selector(recordFromMenu), keyEquivalent: "").target = self
        m.addItem(withTitle: "Play / Stop (⌃⌥⌘P)", action: #selector(playFromMenu), keyEquivalent: "").target = self
        let pi = NSMenuItem(title: "Pause macros", action: #selector(pauseFromMenu), keyEquivalent: "")
        pi.target = self; m.addItem(pi); pauseItem = pi
        let al = NSMenuItem(title: "Keypad alone runs macros", action: #selector(aloneFromMenu), keyEquivalent: "")
        al.target = self; m.addItem(al); aloneItem = al
        let no = NSMenuItem(title: "Close notifications after 3 seconds", action: #selector(noticesFromMenu), keyEquivalent: "")          // v78
        no.target = self; m.addItem(no); noticeItem = no; paintNotices()
        m.addItem(.separator())
        m.addItem(withTitle: "Website and donations", action: #selector(siteFromMenu), keyEquivalent: "").target = self
        m.addItem(withTitle: "Quit Macro Recorder", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        si.menu = m
        statusItem = si
        HoverCard.attach(to: si) { [weak self] in
            let paused = PauseGate.shared.paused, e = self?.e
            let st = paused ? "PAUSED" : (e?.recording ?? false) ? "RECORDING" : (e?.playing ?? false) ? "PLAYING" : "IDLE"
            let col: NSColor = paused ? ORANGEC : st == "RECORDING" ? .systemRed : st == "PLAYING" ? ONC : IDLEC
            return HoverCard.Content(name: "Macro Recorder (Mantra)", what: "The one hand on the keyboard, mouse and screen", state: st, stateColor: col,
                lines: ["Input lock: \(InputLock.shared.state)", "Macro in player: " + (e?.current ?? "last recording"),
                        "KEYPAD: " + (e?.settings.keypadAlone != true ? "off" : e?.settings.keypadRow == true ? "NUMBER ROW, the digits do not type" : "NUMPAD"),
                        "Dashboard: " + (Dashboard.shared.summary().isEmpty ? "nothing armed or running" : Dashboard.shared.summary()),
                        "Pauses this session: \(PauseGate.shared.pauses)" + (paused ? " (by " + PauseGate.shared.by + ")" : ""),
                        "Last message: " + (Overlay.shared.text.isEmpty ? "none" : Overlay.shared.text)])
        }
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let s = self, let b = s.statusItem?.button else { return }
            let paused = PauseGate.shared.paused
            // v64: orange = on (a macro runs, or KEYPAD ALONE is on), gray = off (nothing on, or all paused: the card and the menu say PAUSED)
            let pad = s.e.settings.keypadAlone
            let ic: NSColor = s.e.recording ? .systemRed : !paused && (s.e.playing || pad) ? ONC : IDLEC
            if s.iconColour != ic { s.iconColour = ic; b.image = Self.coloredIcon(ic) }
            let words = s.statusWords()
            if s.wordsItem?.title != words { s.wordsItem?.title = words }
            if s.aloneItem?.state != (pad ? .on : .off) { s.aloneItem?.state = pad ? .on : .off }
            let title = paused ? "Resume macros (PAUSED)" : "Pause macros"
            if s.pauseItem?.title != title { s.pauseItem?.title = title }
            let dt = Dashboard.shared.menuTitle()
            if s.dashItem?.title != dt { s.dashItem?.title = dt }
        }
    }
    var wordsItem: NSMenuItem?
    /// v70: the first line of the menu: the state, the last message, the keys KEYPAD holds
    func statusWords() -> String {
        let o = Overlay.shared, s = e.settings
        let state = PauseGate.shared.paused ? "PAUSED" : e.recording ? "recording" : e.playing ? "running" : "idle"
        let said = o.text.isEmpty ? (o.busy ? "working…" : "") : o.text
        return [state, said, "KEYPAD " + (!s.keypadAlone ? "off" : s.keypadRow ? "NUMBER ROW" : "NUMPAD")].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    @objc func openFromMenu() { show() }
    var dashItem: NSMenuItem?
    @objc func openDashboard() { DashboardWindow.show() }
    var pauseItem: NSMenuItem?
    var aloneItem: NSMenuItem?
    var noticeItem: NSMenuItem?
    @objc func noticesFromMenu() { setNotices(!e.settings.noticeWatch) }
    /// v78: the one switch: the menu and `macro notices on|off` end here
    func setNotices(_ on: Bool) {
        e.settings.noticeWatch = on; e.settings.save(); NoticeWatch.shared.set(on); paintNotices()
    }
    private func paintNotices() {
        let on = e.settings.noticeWatch
        noticeItem?.state = on ? .on : .off
        let dot = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: on ? "on" : "off")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [on ? ONC : IDLEC]))
        dot?.isTemplate = false; noticeItem?.image = dot
    }
    @objc func aloneFromMenu() { e.setKeypadAlone(!e.settings.keypadAlone) }
    @objc func pauseFromMenu() { if PauseGate.shared.paused { PauseGate.shared.resume(by: "menu") } else { PauseGate.shared.pause(by: "menu") } }
    @objc func recordFromMenu() { e.toggleRecording() }
    @objc func playFromMenu() { e.playing ? e.stopPlaying() : e.play() }
    @objc func siteFromMenu() { NSWorkspace.shared.open(URL(string: RELEASES)!) }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return true }
    // v33 (22.11.2026): the app does not quit, by any way (menu, OFF, an Apple-event quit, `macro ax-quit`), while a session holds
    // Marko's keyboard: a quit then would drop the guard in the middle of a test. The lock bar is the sign; quit again after it.
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        if InputLock.shared.state == .on || GuardBook.shared.finishing {
            NSLog("[quit] refused: the input lock is held")
            _ = BlobCenter.shared.show(text: "Macro Recorder stays open while a session holds your keyboard. Quit it again after the lock bar has gone.",
                                      kind: .info, seconds: 8, sticky: false, id: "quit-refused")
            return .terminateCancel
        }
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ n: Notification) { e.flushWindow(); e.stop() }
    func windowWillClose(_ n: Notification) { e.flushWindow() }          // v67

    // v65: before every show of a closed window. His: the saved place, or the built-in display when there is none. A test's (the door
    // /ui/open, the launch argument --test): the built-in display, and nothing is saved, so his own place stays as it is.
    static let PLACE = "MacroRecorderWindow"
    func place(test: Bool = false) {
        if window.isVisible || window.isMiniaturized { return }
        Screens.open(window, name: test || CommandLine.arguments.contains("--test") ? "" : Self.PLACE)
    }
    // a window a test opened and he then drags or resizes by hand is his from there on
    func windowWillMove(_ n: Notification) { becomesHis() }
    func windowWillStartLiveResize(_ n: Notification) { becomesHis() }
    private func becomesHis() {
        if !window.frameAutosaveName.isEmpty || CommandLine.arguments.contains("--test") { return }
        let f = window.frame; window.saveFrame(usingName: Self.PLACE); Screens.keep(window, at: f, name: Self.PLACE)
    }

    func show() { place(); window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    // the settings key opens the window, and closes it again
    func toggleWindow() { if window.isVisible && window.isKeyWindow { e.flushWindow(); window.orderOut(nil) } else { show() } }

    func buildWindow() {
        let view = MainView(close: { [weak self] in self?.window.performClose(nil) },
                            quit: { DispatchQueue.main.async { NSApp.terminate(nil) } },
                            edit: { EditorWindow.show($0) },
                            docs: { DocsWindow.show() })
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: ROW_WIDTH, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Macro Recorder (Mantra)"; window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.minSize = NSSize(width: ROW_WIDTH, height: 480)
        window.backgroundColor = GROUND
        window.delegate = self
        window.level = e.settings.onTop ? .floating : .normal
    }

    // a hand-made NSApplication has no Edit menu, so ⌘C ⌘V ⌘Z would not work in the editor without one
    func mainMenu() {
        let bar = NSMenu()
        let appItem = NSMenuItem(); bar.addItem(appItem)
        let am = NSMenu(); appItem.submenu = am
        am.addItem(withTitle: "Quit Macro Recorder (Mantra)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editItem = NSMenuItem(); bar.addItem(editItem)
        let em = NSMenu(title: "Edit"); editItem.submenu = em
        em.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        em.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        em.addItem(.separator())
        em.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        em.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        em.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        em.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let f = NSMenuItem(title: "Find…", action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "f"); f.tag = 1
        em.addItem(f)
        em.addItem(withTitle: "Complete", action: #selector(NSTextView.complete(_:)), keyEquivalent: "\u{1b}")
        NSApp.mainMenu = bar
    }
}

@main struct Main {
    static func main() {
        let app = NSApplication.shared
        let d = AppDelegate(); app.delegate = d
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
