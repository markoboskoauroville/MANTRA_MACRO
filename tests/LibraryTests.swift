// tests/LibraryTests.swift: v66, the tabs MACRO | LIBRARY, the name box, New macro. Own home folder, a window outside every screen, no
// engine start, no tap, no key. TESTS=LibraryTests sh tests/run_editor_tests.sh   (SHOT=<path>: pictures <path>.macro.png, .library.png)
import AppKit
import SwiftUI
@testable import MacroApp

@main struct LibraryTests {
    static var bad = 0
    static func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w) }
    static func ui(_ c: [String: Any]) { UIBridge.shared.send(c); RunLoop.main.run(until: Date().addingTimeInterval(0.3)) }
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let e = Engine.shared, b = UIBridge.shared
        Macros.write("alpha", "Sleep 1\n"); Macros.write("beta", "Sleep 2\n")
        e.startHistory()
        func record() -> String {
            e.t0 = Date().timeIntervalSince1970 - 2
            e.events = [RecEvent(kind: "leftMouseDown", t: 0.5, x: 10, y: 20), RecEvent(kind: "leftMouseUp", t: 0.6, x: 10, y: 20)]
            e.stopRecording(); RunLoop.main.run(until: Date().addingTimeInterval(0.4)); return e.history.rows.first?.id ?? ""
        }
        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: ROW_WIDTH, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {})); w.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        guard let code = b.code else { print("FAIL no editor"); exit(1) }
        func shot(_ end: String) {
            guard let p = ProcessInfo.processInfo.environment["SHOT"], let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
            v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: p + end))
        }
        // the row: name, Play, Record, Stop, New macro
        let r = b.row
        ok(["name", "play", "record", "stop", "new"].allSatisfy { r[$0] != nil }, "name box, Play, Record, Stop and New macro are in the window: \(r.keys.sorted())")
        ok((r["name"]?.maxX ?? 9999) <= (r["play"]?.minX ?? 0), "the name box stands left of Play")

        // a recording with no name
        let a = record()
        ok(e.history[a]?.name == "Untitled Macro 1" && Macros.list() == ["alpha", "beta", "Untitled Macro 1"] && e.current == "Untitled Macro 1", "no name: Untitled Macro 1, in the Library at once: \(e.history[a]?.name ?? "-")")
        let c = record(); ok(e.history[c]?.name == "Untitled Macro 2", "the next is 2: \(e.history[c]?.name ?? "-")")
        Macros.write("untitled macro 3", "Sleep 3\n"); let d = record()
        ok(e.history[d]?.name == "Untitled Macro 4", "a number the Library has is not free: \(e.history[d]?.name ?? "-")")
        // naming it saves it into the Library, with its text
        ui(["op": "name", "name": "my/first"]); let t = e.history[d]?.text ?? "?"
        ok(e.current == "my-first" && Macros.read("my-first").text == t && e.history[d]?.macro == "my-first" && !b.unsaved, "typing a name names it: \(Macros.list())")
        ui(["op": "name", "name": "second"])
        ok(e.current == "second" && !Macros.exists("my-first") && Macros.read("second").text == t && e.history[d]?.macro == "second", "another name renames it")
        ui(["op": "name", "name": "alpha"]); ok(e.current == "second" && Macros.read("alpha").text == "Sleep 1\n", "a name that is there is refused, nothing written over")
        ui(["op": "name", "name": "  "]); ok(e.current == "second" && Macros.exists("second"), "an emptied box keeps the name")
        // a rename writes a change in the text first (v67)
        ui(["op": "key", "chars": "Sleep 5\r"]); ui(["op": "name", "name": "third"])
        ok(Macros.read("third").text == code.text && code.text.contains("Sleep 5") && !b.unsaved, "renamed with a change in the text: the change is in the renamed file")

        // the tabs
        ui(["op": "tab", "tab": "library"]); ok(b.tab == "library", "the tab LIBRARY"); shot(".library.png")
        e.changed(); RunLoop.main.run(until: Date().addingTimeInterval(0.3)); ok(b.tab == "library", "a change on the disk does not leave it")
        ui(["op": "library-open", "macro": "beta"]); ok(b.tab == "macro" && e.current == "beta" && code.text == "Sleep 2\n", "a click in the Library opens it in MACRO")
        shot(".macro.png")
        // v71: the speed typed into its box; it is a setting, the text of the macro is not touched
        for (t, v) in [("0,25", 0.25), ("nonsense", 0.25), ("40", 0.25), ("12.5x", 12.5)] { ui(["op": "speed", "typed": t]); ok(e.settings.speed == v && b.speedBox == Settings.speedWord(v), "speed typed \(t): \(b.speedBox)") }
        shot(".speed.png"); ok(code.text == "Sleep 2\n" && !b.unsaved, "the macro is as it was")
        let slow = Engine.estimateSeconds("Sleep 40000\n", speed: 0.25).secs ?? 0, fast = Engine.estimateSeconds("Sleep 40000\n", speed: 4).secs ?? 0
        ok(slow >= 160 && fast <= 11, "the watchdog's estimate follows the speed: \(slow) s at 0.25x, \(fast) s at 4x")
        ui(["op": "speed", "typed": "1"])
        ok(e.history.rows.count == 3 && e.historyOpen(a) == nil, "every recording is still a row, and opens"); RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        ok(code.text == e.history[a]?.text, "its text stands in MACRO")

        // New macro
        ui(["op": "new"]); ok(code.text.isEmpty && e.current == nil && !b.unsaved, "New macro: empty, nothing to save")
        ui(["op": "name", "name": "fresh"]); ok(!Macros.exists("fresh") && e.pending == "fresh", "named before anything is in it")
        let f = record(); ok(e.current == "fresh" && Macros.read("fresh").text == code.text && !code.text.isEmpty && e.history[f]?.macro == "fresh", "the recording comes under that name")
        ui(["op": "new"]); ui(["op": "name", "name": "written"]); ui(["op": "key", "chars": "Sleep 8"]); ui(["op": "save"])
        ok(Macros.read("written").text == "Sleep 8" && e.pending == nil, "named, then written by hand")
        ui(["op": "new"]); ui(["op": "name", "name": "stale"]); _ = e.loadMacro("alpha", quiet: true); let g = record()
        ok(!Macros.exists("stale") && Macros.isUntitled(e.history[g]?.macro ?? ""), "a name given to an empty macro he left goes to no other recording")
        ui(["op": "new"]); ui(["op": "key", "chars": "Sleep 9"]); ui(["op": "save"])
        ok(e.current?.hasPrefix("Untitled Macro ") == true && Macros.read(e.current ?? "").text == "Sleep 9", "written and saved with no name: \(e.current ?? "-")")
        ok(Macros.read("alpha").text == "Sleep 1\n" && Macros.read("beta").text == "Sleep 2\n", "the macros that were there are as they were")
        print(bad == 0 ? "ALL OK (library)" : "\(bad) FAILED (library)"); exit(bad == 0 ? 0 : 1)
    }
}
