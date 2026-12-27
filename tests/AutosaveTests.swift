// tests/AutosaveTests.swift: v67, every edit is saved by itself: 2 seconds after the last key, at once on another macro, Play, a tab, closing.
// Own home folder, a window outside every screen, no tap, no key on his screen. TESTS=AutosaveTests sh tests/run_editor_tests.sh   (SHOT=<path>.png)
import AppKit
import SwiftUI
@testable import MacroApp

@main struct AutosaveTests {
    static var bad = 0
    static func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w) }
    static func spin(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func ui(_ c: [String: Any]) { UIBridge.shared.send(c); spin(0.3) }
    static func key(_ s: String) { ui(["op": "select", "line": 1]); ui(["op": "key", "chars": s]) }
    static func file(_ n: String) -> String { Macros.read(n).text ?? "(none)" }
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let e = Engine.shared, b = UIBridge.shared
        Macros.write("alpha", "Sleep 1\n"); Macros.write("beta", "Sleep 2\n"); Macros.write("gone", "Sleep 3\n")
        e.startHistory()
        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: ROW_WIDTH, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {})); w.orderFrontRegardless(); spin(0.6)
        guard let code = b.code else { print("FAIL no editor"); exit(1) }
        _ = e.loadMacro("alpha", quiet: true); spin(0.3)

        // the rows
        let r = b.row, low = ["find", "replace-with", "replace-all", "lock"].compactMap { r[$0] }
        ok(r["delete"] == nil && r["replace"] == nil, "Delete and Search & replace are gone from the row: \(r.keys.sorted())")
        ok(low.count == 4 && Set(low.map(\.midY)).count == 1, "Find, Replace, Replace all and the lock stand on one middle line: \(low.map(\.midY))")
        ok(abs((r["lock"]?.maxX ?? 0) - (ROW_WIDTH - 12)) < 0.6 && r["lock"]?.width == 32, "the lock is an icon in the lower right: \(r["lock"] ?? .zero)")
        ui(["op": "lock", "on": true]); ok(b.row["lock"] == r["lock"], "locked, it has the same place and size"); ui(["op": "lock", "on": false])

        // 2 seconds after the last key
        ok(b.saveState == "saved", "a stored macro says saved: \(b.saveState)")
        key("Sleep 5\r"); ok(file("alpha") == "Sleep 1\n" && b.saveState == "unsaved", "typed: not written yet, and it says unsaved")
        spin(1.2); key("Sleep 6\r"); spin(1.2); ok(file("alpha") == "Sleep 1\n", "he types on: it waits for the last key")
        spin(1.2); ok(file("alpha") == "Sleep 6\nSleep 5\nSleep 1\n" && b.saveState == "saved" && !b.unsaved, "2 seconds after the last key it is in the file: saved")
        ui(["op": "undo"]); ok(code.text != file("alpha"), "undo still works after a save"); spin(2.2); ok(code.text == file("alpha"), "and is saved too")

        // at once
        let was = file("alpha")
        key("Sleep 7\r"); _ = e.loadMacro("beta", quiet: true); spin(0.3)
        ok(file("alpha") == "Sleep 7\n" + was && file("beta") == "Sleep 2\n" && code.text == "Sleep 2\n", "another macro comes from outside: the edit is in its own file, never in the other")
        key("Sleep 8\r"); ui(["op": "library-open", "macro": "alpha"]); ok(file("beta") == "Sleep 8\nSleep 2\n" && e.current == "alpha", "another macro picked in the Library: saved, no question")
        key("Sleep 9\r"); ui(["op": "tab", "tab": "library"]); ok(file("alpha").hasPrefix("Sleep 9\n"), "the tab LIBRARY: saved"); ui(["op": "tab", "tab": "macro"])
        key("Sleep 10\r"); ui(["op": "play"]); ok(file("alpha").hasPrefix("Sleep 10\n"), "Play: saved"); spin(0.5); e.stopPlaying()
        key("Sleep 11\r"); _ = b.flush?(); ok(file("alpha").hasPrefix("Sleep 11\n") && !b.unsaved, "the window closed, the app quit: saved")
        key("Sleep 12\r"); spin(0.1)
        let s = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: "s",
                                 charactersIgnoringModifiers: "s", isARepeat: false, keyCode: 1)!
        ok(w.performKeyEquivalent(with: s), "cmd S is taken"); spin(0.3); ok(file("alpha").hasPrefix("Sleep 12\n"), "cmd S: saved")

        // names
        key("Sleep 13\r"); ui(["op": "name", "name": "renamed"]); spin(2.2)
        ok(file("renamed").hasPrefix("Sleep 13\n") && !Macros.exists("alpha"), "renamed while unsaved: the edit goes to the new name, the old file does not come back")
        key("Sleep 14\r"); e.rename("renamed", "outside"); spin(2.4)
        ok(file("outside").hasPrefix("Sleep 14\n") && !Macros.exists("renamed"), "the same when another hand renames it: \(Macros.list())")
        ui(["op": "new"]); ui(["op": "key", "chars": "Sleep 20"]); spin(2.2)
        ok(e.current?.hasPrefix("Untitled Macro") == true && file(e.current ?? "") == "Sleep 20" && b.nameBox == "", "written with no name: saved as \(e.current ?? "-"), the box stays empty")

        // what is never written by itself
        _ = e.loadMacro("beta", quiet: true); spin(0.3); let whole = file("beta")
        code.writeAll(""); spin(2.4); ok(file("beta") == whole && b.saveState == "unsaved", "an emptied text does not wipe the macro: \(b.saveState)")
        ui(["op": "undo"]); spin(2.3); ok(file("beta") == whole && b.saveState == "saved", "undo brings it back")
        ui(["op": "preview", "macro": "gone"]); key("Sleep 99\r"); spin(2.3)
        ok(file("gone") == "Sleep 3\n" && file("beta") == whole, "a preview (tests) writes nothing"); ui(["op": "reset"])
        if let p = ProcessInfo.processInfo.environment["SHOT"], let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: p))
        }
        print(bad == 0 ? "ALL OK (autosave)" : "\(bad) FAILED (autosave)"); exit(bad == 0 ? 0 : 1)
    }
}
