// tests/LibraryButtonsTests.swift: v68, every row of the LIBRARY carries Open, Run / Stop, Hotkey, Delete. Own home folder, a window outside
// every screen, no tap, no key on his screen (the waiting for a key is tested on the installed app: tests/test_library_buttons.py).
//   TESTS=LibraryButtonsTests sh tests/run_editor_tests.sh   (SHOT=<path>: picture <path>.buttons.png)
import AppKit
import SwiftUI
@testable import MacroApp

@main struct LibraryButtonsTests {
    static var bad = 0
    static func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w) }
    static func spin(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func door(_ p: String, _ j: [String: Any]) -> ([String: Any], Int) { let r = LibraryApi.api("POST", "/ui/library/" + p, j); spin(0.3); return r }
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let e = Engine.shared, b = UIBridge.shared, A = "zz a", B = "zz b with a much longer name than the others have", C = "zz c"
        Macros.write(A, "Sleep 20000\n"); Macros.write(B, "Sleep 2\n"); Macros.write(C, "Sleep 3\n")
        e.startHistory()
        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: ROW_WIDTH, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {})); w.orderFrontRegardless(); spin(0.6)
        guard let code = b.code else { print("FAIL no editor"); exit(1) }
        b.send(["op": "tab", "tab": "library"]); spin(0.4)

        // four buttons, the same order and place in every row
        let kinds = ["open", "run", "hotkey", "delete"]
        func frames(_ n: String) -> [CGRect] { kinds.compactMap { b.row["library-" + $0 + ":" + n] } }
        func aligned(_ what: String) {
            let f = [A, B, C].map(frames)
            ok(f.allSatisfy { $0.count == 4 && Set($0.map(\.midY)).count == 1 }, what + ": four buttons on one middle line in every row")
            ok(f.allSatisfy { r in r.count == 4 && zip(r, r.dropFirst()).allSatisfy { abs($1.minX - $0.maxX - 8) < 0.6 } }, what + ": in this order, gaps of 8")
            ok(Set(f.map { $0.map { "\($0.minX) \($0.width)" }.joined(separator: "|") }).count == 1, what + ": the same place in every row")
        }
        aligned("no key")

        // Hotkey: one store with the KEY control
        ok(e.hotkeyPressed(A, ["ctrl", "alt"], "f19").0 && e.settings.triggers[A] == Trigger(mods: ["ctrl", "alt"], key: "f19", on: true), "the key pressed is the macro's key, in the one store")
        let r = e.hotkeyPressed(B, ["alt", "ctrl"], "f19")
        ok(!r.0 && r.1.contains(A) && e.settings.triggers[B] == nil, "a key another macro has is refused with its name: \(r.1)")
        ok(!e.hotkeyPressed(B, ["ctrl", "alt", "cmd"], "r").0, "a key of the app itself is refused")
        ok(e.hotkeyPressed(B, [], "pad+").0 && e.settings.triggers[B]?.key == "pad+" && e.settings.triggers[B]?.mods == [], "any key: keypad + alone")
        let p = e.hotkeyPressed(C, [], "padclear"); ok(p.0 && p.1.contains("no longer types"), "a key that types, alone, is taken and it says what that means: \(p.1)")
        ok(!e.setTrigger(C, key: "k", on: true).0, "the inbox still refuses a plain letter")
        spin(0.3); aligned("with keys")
        e.capturing = "learn:" + C; spin(0.3); aligned("waiting for a key")
        e.hotkeyClick(C); ok(e.capturing == nil && e.settings.triggers[C] == nil, "a second click clears it")
        _ = e.quick.assign("7", A, overwrite: true); e.settings.keypadAlone = true
        let q = e.setTrigger(C, key: nil, on: true, chord: Binding(mods: [], key: "pad7")); ok(!q.0 && q.1.contains(A), "a keypad key that plays a macro alone is refused with its name: \(q.1)"); e.settings.keypadAlone = false

        // Open
        ok(door("open", ["name": B]).1 == 200 && b.tab == "macro" && e.current == B && code.text == "Sleep 2\n", "Open: in the editor of MACRO")
        ok(door("open", ["name": "zz none"]).1 == 404, "a macro that is not there: 404")

        // Run, Stop
        b.send(["op": "tab", "tab": "library"]); spin(0.3)
        ok(door("run", ["name": A]).0["running"] as? Bool == true && e.isRunning(A) && !e.isRunning(B) && b.tab == "library", "Run: it runs, the Library stays"); aligned("one runs")
        if let s = ProcessInfo.processInfo.environment["SHOT"], let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: s + ".buttons.png"))
        }
        _ = door("run", ["name": A]); spin(0.5); ok(!e.isRunning(A), "Stop: it stopped")

        // Delete
        let no = door("delete", ["name": A]); ok(no.1 == 409 && Macros.exists(A), "Delete asks first: \(no.0["error"] ?? "")")
        ok(door("delete", ["name": A, "confirm": true]).1 == 200 && !Macros.exists(A) && e.settings.triggers[A] == nil, "Delete: out of the Library, its key is free")
        ok(readText(TRASH_DIR + "/" + A + ".ahk") == "Sleep 20000\n", "its file is in the trash folder")
        let h = e.history.rows.first { $0.name == A }
        ok(h?.text == "Sleep 20000\n" && h?.macro == nil, "and it stands in the recorded list")
        ok(e.historySave(h?.id ?? "") == nil && Macros.read(A).text == "Sleep 20000\n", "from there Save to Library brings it back")
        _ = door("delete", ["name": A, "confirm": true]); ok(e.history.rows.filter { $0.name == A }.count == 1, "deleted again: still one row")
        // an edit not yet written goes with it
        _ = door("open", ["name": C]); b.send(["op": "key", "chars": "Sleep 9\r"]); spin(0.2)
        _ = door("delete", ["name": C, "confirm": true])
        ok(e.history.rows.first { $0.name == C }?.text.contains("Sleep 9") == true && Macros.list() == [B], "what he typed a moment ago is kept too, and no other macro appears: \(Macros.list())")
        ok(Macros.read(B).text == "Sleep 2\n", "the other macro is as it was")
        print(bad == 0 ? "ALL OK (library buttons)" : "\(bad) FAILED (library buttons)"); exit(bad == 0 ? 0 : 1)
    }
}
