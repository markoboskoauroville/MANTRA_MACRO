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
    static func ui(_ c: [String: Any]) { UIBridge.shared.send(c); spin() }
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
        let M = "Sleep 100 ; one\nClick 1, 2\n\n    Sleep 2000\nSend \"Sleep 5\"\nSleep 30\n"
        Macros.write("three", M); Macros.write("wrong", "Sleep 100\n")
        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 1100, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {}))
        w.orderFrontRegardless(); spin(0.6)
        guard let c = UIBridge.shared.code else { print("FAIL no editor"); exit(1) }
        func open(_ n: String) { ui(["op": "reset"]); ui(["op": "preview", "macro": n]) }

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
        print(bad == 0 ? "ALL OK (window)" : "\(bad) FAILED (window)"); exit(bad == 0 ? 0 : 1)
    }
}
