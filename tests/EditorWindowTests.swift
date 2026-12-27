// tests/EditorWindowTests.swift: v61, the recorder window's own editor, driven through its own routes (UIApi's bridge): keys
// pressed in the text, Tab, LOCK, the Sleep dialog. The window stands outside every screen, in its own home folder; no engine
// is started, so no tap, no hot key and no server. sh tests/run_editor_tests.sh
import AppKit
import SwiftUI
@testable import MacroApp

@main struct EditorWindowTests {
    static var bad = 0
    static func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w + (c ? "" : "   TEXT " + (UIBridge.shared.code?.text ?? "").debugDescription)) }
    static func spin(_ s: Double = 0.12) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func ui(_ c: [String: Any]) { UIBridge.shared.send(c); spin(["double-click", "sleep"].contains(c["op"] as? String ?? "") ? 0.6 : 0.12) }          // v69: a dialog needs longer on a loaded Mac
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
        let M = "Sleep 100 ; one\nClick 1, 2\n\n    Sleep 2000\nSend \"Sleep 5\"\nSleep 30\n"
        Macros.write("three", M); Macros.write("wrong", "Sleep 100\n"); Macros.write("slep", "Sleep 100\nSlep 50\n")
        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: ROW_WIDTH, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {}))
        w.orderFrontRegardless(); spin(0.6)
        guard let c = UIBridge.shared.code else { print("FAIL no editor"); exit(1) }
        func open(_ n: String) { ui(["op": "reset"]); ui(["op": "preview", "macro": n]) }

        func shot(_ end: String) {
            guard let p = ProcessInfo.processInfo.environment["SHOT"], let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
            v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: p + end))
        }
        // the command row at the window's smallest width (ROW_WIDTH): one middle line, nothing over another, nothing cut
        func row(_ state: String) {
            // v66: two rows: the name box with Play, Record, Stop, New macro (and the key of a stored macro), and the commands
            let TOP = ["name", "play", "speed", "record", "stop", "new", "key", "learn", "autorun"]
            let LOW = ["find", "replace-with", "replace-all", "lock"], all = UIBridge.shared.row          // v67: Delete and Search & replace are gone, the lock stands below
            for (what, r, n) in [("top row", all.filter { TOP.contains($0.key) }, 6), ("commands", all.filter { !TOP.contains($0.key) && !LOW.contains($0.key) }, 10),
                                 ("find row", all.filter { LOW.contains($0.key) }, 4)] {
                let r = r.sorted { $0.value.minX < $1.value.minX }, mids = r.map { $0.value.midY }
                ok(r.count == n || (what == "top row" && r.count == 9), "\(state), \(what): \(r.count) controls")
                ok((mids.max() ?? 0) - (mids.min() ?? 0) <= 1, "\(state), \(what): one middle line " + r.map { "\($0.key) \($0.value.midY)" }.joined(separator: ", "))
                ok(zip(r, r.dropFirst()).allSatisfy { $0.value.maxX <= $1.value.minX + 0.5 }, "\(state), \(what): no control over another")
                ok((r.first?.value.minX ?? -1) >= 11.5 && (r.last?.value.maxX ?? 9999) <= ROW_WIDTH - 11.5, "\(state), \(what): inside the window, \(r.first?.value.minX ?? -1) to \(r.last?.value.maxX ?? -1)")
            }
            ok((UIBridge.shared.row["record"]?.width ?? 0) >= 121, "\(state): Record is as wide as its longest words, nothing moves")
        }
        row("plain"); ui(["op": "lock", "on": true]); row("locked"); ui(["op": "lock", "on": false])
        Engine.shared.recording = true; Engine.shared.changed(); spin(0.8); row("recording"); shot(".recording.png")
        Engine.shared.recording = false; Engine.shared.changed(); spin(0.3)
        for k in QuickKeys.KEYS { _ = Engine.shared.quick.assign(k.id, "three", overwrite: true) }          // the widest Quick assign: 16 signs in two lines
        ui(["op": "preview", "macro": "three"]); Engine.shared.changed(); spin(0.5); row("16 key signs")
        Engine.shared.recording = true; Engine.shared.changed(); spin(0.5); row("recording, 16 key signs"); shot(".widest.png")
        Engine.shared.recording = false; Engine.shared.changed(); spin(0.3)

        open("wrong")
        ok(c.text == "Sleep 100\n", "the macro stands in the text as it is written")
        ui(["op": "select", "line": 2]); ui(["op": "key", "chars": "Slep 500\rClick 5, 6"]); c.check()
        ok(c.text == "Sleep 100\nSlep 500\nClick 5, 6", "typing writes into the text, Return makes a line")
        ok(c.label(2) == "!2" && c.label(1) == "1" && c.label(3) == "3", "'!' stands before the number of the wrong line only")
        ui(["op": "select", "line": 2]); ui(["op": "key", "chars": "\t"])
        ok(c.text == "Sleep 100\nSleep 500\nClick 5, 6", "Tab writes the right line")
        ok(c.problems.isEmpty, "and the '!' is gone")
        ui(["op": "undo"]); ok(c.text == "Sleep 100\nSlep 500\nClick 5, 6", "undo takes the correction back in one step")
        ui(["op": "key", "chars": "\t"]); ui(["op": "select", "line": 1]); ui(["op": "key", "chars": "\t"])
        ok(c.text.hasPrefix("\tSleep 100"), "Tab on a right line is a tab"); ui(["op": "undo"])
        c.view.setSelectedRange(NSRange(location: 0, length: (c.text as NSString).length)); c.view.insertText("Sleep 7", replacementRange: c.view.selectedRange()); spin()
        ok(c.text == "Sleep 7", "select all and type replaces everything")

        ui(["op": "lock", "on": true]); let before = c.text
        ui(["op": "key", "chars": "x\r\u{7f}\t"]); c.deleteSelection(); c.moveLine(1); ui(["op": "undo"]); ui(["op": "dialog", "kind": "wheel"])
        ok(c.locked && c.text == before && !UIBridge.shared.dialogOpen, "locked: keys, delete, move, undo and dialogs change nothing")
        ui(["op": "double-click", "line": 1]); ok(!UIBridge.shared.dialogOpen, "locked: the double click opens nothing")
        ui(["op": "lock", "on": false]); ui(["op": "key", "chars": "0"]); ok(c.text != before, "unlocked: a key writes again")

        open("three")
        ui(["op": "double-click", "line": 2]); ok(!UIBridge.shared.dialogOpen, "a double click on another line only selects the word")
        ui(["op": "double-click", "line": 4]); ok(UIBridge.shared.dialogOpen, "a double click on a sleep opens its dialog")
        ui(["op": "sleep", "ms": "700"])
        ok(c.text == M.replacingOccurrences(of: "Sleep 2000", with: "Sleep 700"), "without the tick only this sleep changes")
        open("three"); ui(["op": "double-click", "line": 1]); ui(["op": "sleep", "ms": "700", "all": true])
        ok(c.text == "Sleep 700 ; one\nClick 1, 2\n\n    Sleep 700\nSend \"Sleep 5\"\nSleep 700\n", "with the tick every sleep changes and no other line")
        ui(["op": "undo"]); ok(c.text == M, "one undo brings all of them back")
        ui(["op": "double-click", "line": 1]); ui(["op": "sleep", "ms": "9"])
        ok(c.text == M.replacingOccurrences(of: "Sleep 100", with: "Sleep 9"), "the tick is off again at the next opening")
        if let p = ProcessInfo.processInfo.environment["SHOT"], let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            ui(["op": "select", "line": 3]); ui(["op": "key", "chars": "Clik 100 200\rSleep 5"]); ui(["op": "double-click", "line": 1]); c.check(); spin(0.5)
            v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: p))
        }
        // v64: the Quick Assign Editor. 7 = a macro in the list; it is really deleted (trash) and its copy is edited
        let E = Engine.shared
        Macros.write("on seven", "Sleep 1\n"); Macros.write("other", "Sleep 9\n"); ui(["op": "reset"])
        _ = E.quick.assign("7", "on seven", overwrite: true); ui(["op": "lock", "on": true])
        ui(["op": "quick-edit", "key": "7"])
        ok(c.text == "Sleep 1\n" && !c.locked && E.current == "on seven", "key 7: its macro in the editor, unlocked")
        ui(["op": "key", "chars": "Click 1, 2\r"]); ok(UIBridge.shared.dirty && Macros.read("on seven").text == "Sleep 1\n", "a listed macro waits for Save")
        ui(["op": "save"]); ok(E.quick.play("7")?.text == "Click 1, 2\nSleep 1\n", "saved: the key plays the edit")
        E.trash("on seven"); spin(0.3); ui(["op": "quick-edit", "key": "7"])
        ok(E.current == nil && c.text == "Click 1, 2\nSleep 1\n", "deleted: the key's own copy opens")
        ui(["op": "key", "chars": "Sleep 3\r"]); spin(0.2)
        ok(E.quick.slots["7"]?.text == "Sleep 3\nClick 1, 2\nSleep 1\n" && !UIBridge.shared.dirty, "its edit is on the key at once, nothing to save")
        ui(["op": "undo"]); ok(E.quick.slots["7"]?.text == c.text, "undo reaches the key too")
        let kept = c.text; _ = E.quick.assign("7", "other", overwrite: true); ui(["op": "key", "chars": "x"])
        ok(E.quick.play("7")?.text == "Sleep 9\n" && UIBridge.shared.dirty, "another macro put on the key meanwhile is never written over")
        ui(["op": "reset"]); E.trash("other"); spin(0.3); ui(["op": "quick-edit", "key": "7"]); ui(["op": "save"])
        ok(E.current == "other" && E.quick.play("7")?.live == true && kept != c.text, "the copy saved as a macro: the key follows that macro")
        _ = E.loadMacro("three", quiet: true); ok(E.quickOpen == nil, "another macro in the player: the copy is closed")
// v62: every change through the door is its own undo step. The app's own loop (app.run) stands still between two calls, as
        // the installed app does; RunLoop.run in spin() would end the step by itself and hide the fault
        Thread.detachNewThread {
            func door(_ c: [String: Any]) { DispatchQueue.main.sync { UIApi.ask(c) }; Thread.sleep(forTimeInterval: 0.25) }
            func see(_ want: String, _ what: String) { DispatchQueue.main.sync { ok(c.text == want, what) } }
            door(["op": "reset"]); door(["op": "preview", "macro": "slep"]); door(["op": "select", "line": 2]); door(["op": "key", "chars": "\t"])
            see("Sleep 100\nSleep 50\n", "the door: Tab corrects")
            door(["op": "double-click", "line": 1]); door(["op": "sleep", "ms": "77"]); see("Sleep 77\nSleep 50\n", "the door: one sleep changed")
            door(["op": "undo"]); see("Sleep 100\nSleep 50\n", "undo takes back the sleep only, the correction before it stays")
            door(["op": "undo"]); see("Sleep 100\nSlep 50\n", "the next undo takes back the correction")
            print(bad == 0 ? "ALL OK (window)" : "\(bad) FAILED (window)"); exit(bad == 0 ? 0 : 1)
        }
        app.run()
    }
}
