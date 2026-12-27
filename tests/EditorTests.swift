// tests/EditorTests.swift: v61, the syntax marks and the Tab corrections, no window. sh tests/run_editor_tests.sh
// With macro files as arguments: the marks they would show are listed.
import Foundation
@testable import MacroApp

@main struct EditorTests {
    static func main() {
        var bad = 0
        func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w) }
        let cases: [(String, String)] = [
            ("Slep 500", "Sleep 500"), ("sleep500", "sleep 500"), ("Sleep, 500", "Sleep 500"), ("Sleep 500ms", "Sleep 500"),
            ("Sleep 2s", "Sleep 2000"), ("Wait 300", "Sleep 300"), ("Sleep 500;", "Sleep 500"), ("Sleep 1 000", "Sleep 1000"),
            ("Click 100 200", "Click 100, 200"), ("Clik 100, 200", "Click 100, 200"), ("Click 100, 200,", "Click 100, 200"),
            ("Click 100, 200, \"Right", "Click 100, 200, \"Right\""), ("Click 100, 200, Right", "Click 100, 200, \"Right\""),
            ("Send \"hello", "Send \"hello\""), ("Send hello", "Send \"hello\""), ("Send hello\"", "Send \"hello\""),
            ("Send “hello”", "Send \"hello\""), ("Send hello world", "Send \"hello world\""), ("Snd \"{Enter}\"", "Send \"{Enter}\""),
            ("Send \"{Enter\"", "Send \"{Enter}\""), ("Send \"{Entr}\"", "Send \"{Enter}\""), ("Send {Enter}", "Send \"{Enter}\""),
            ("x = 5", "x := 5"), ("ClickImage \"a.png, 5", "ClickImage \"a.png\", 5"), ("ClickImage a.png", "ClickImage \"a.png\""),
            ("Sleep(500", "Sleep(500)"), ("Sleep(500))", "Sleep(500)"), ("// a note", "; a note"), ("}", ""),
            ("WinActivte Safari", "WinActivate \"Safari\""), ("    Slep 500 ; pause", "    Sleep 500  ; pause"),
        ]
        for (w, r) in cases {
            let t = "Sleep 100\n" + w + "\nClick 5, 6"
            ok(Script.problems(t).keys.sorted() == [2], "'!' on line 2 only: " + w)
            let f = Script.fix(t, line: 2)
            ok(f?.line == r, "Tab: \(w)  ->  \(r)" + (f?.line == r ? "" : "   GOT \(f?.line ?? "nothing")"))
        }
        ok(Script.fix("Loop 3 {\nSleep 5", line: 1) == Script.Fix(line: "Loop 3 {", tail: "}"), "a { that never closes gets its }")
        ok(Script.problems("Slep 5\nSleep 5\nSend \"x\nClick 1 2").keys.sorted() == [1, 3, 4], "every wrong line is marked, not only the first")
        ok(Script.problems("Sleep 5\n\n; note\nLoop 2 {\n  Send \"a\"\n}\nx := 5\nSend x").isEmpty, "right lines carry no mark")
        let s = "Sleep 100 ; one\nClick 1, 2\n  Sleep 2000\n\nSend \"Sleep 5\"\nSleep 30"
        ok(Script.allSleeps(s, to: "700") == "Sleep 700 ; one\nClick 1, 2\n  Sleep 700\n\nSend \"Sleep 5\"\nSleep 700", "every sleep changed, nothing else")
        for p in CommandLine.arguments.dropFirst() {
            let m = Script.problems((try? String(contentsOfFile: p, encoding: .utf8)) ?? "")
            if !m.isEmpty { print("MARK " + (p as NSString).lastPathComponent + " \(m)") }
        }
        print(bad == 0 ? "ALL OK" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
    }
}
