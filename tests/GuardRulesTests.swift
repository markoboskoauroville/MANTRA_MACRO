// v79: the keys he types while the guard holds (app/GuardRules.swift), with fake keys. Run: sh tests/run_guard_tests.sh
import CoreGraphics
import Foundation

@main enum GuardRulesTests {
    static var bad = 0
    static func check(_ ok: Bool, _ what: String, _ got: Any = "") { print((ok ? "ok    " : "FAIL  ") + what + (ok ? "" : "  got \(got)")); if !ok { bad += 1 } }
    typealias K = (CGKeyCode, CGEventFlags, String)
    static func judged(_ ks: [K]) -> [GuardKey] { var r = GuardRules(); return ks.map { r.judge($0.0, $0.1, $0.2) } }
    static func pressed(_ ks: [GuardKey]) -> String { ks.filter { $0.replay }.map { $0.chars }.joined() }
    static let a: K = (0, [], "a"), b: K = (11, [], "b"), x: K = (7, [], "x"), y: K = (16, [], "y"), tab: K = (48, .maskCommand, "\t")

    static func main() {
        let ends: [(String, K)] = [
            ("Return", (36, [], "\r")), ("Enter", (76, [], "\u{3}")), ("shift Return", (36, .maskShift, "\r")),
            ("option Return", (36, .maskAlternate, "\r")), ("cmd Return", (36, .maskCommand, "\r")), ("ctrl Return", (36, .maskControl, "\r")),
            ("cmd Enter", (76, .maskCommand, "\u{3}")), ("ctrl J", (38, .maskControl, "\n")), ("ctrl M", (46, .maskControl, "\r")),
            ("ctrl J that brings no character", (38, .maskControl, "")), ("a Return sent as a character (a dictation, a remote hand)", (0, [], "\r"))]
        for (name, k) in ends {
            let r = judged([a, b, k, x, y])
            check(pressed(r) == "ab" && r.map { $0.replay } == [true, true, false, false, false], "\(name): only what stood before it is pressed", r.map { $0.replay })
            check(["\nxy", "\rxy"].contains(GuardRules.clip(r)), "\(name): it and the rest are on the clipboard", GuardRules.clip(r).debugDescription)
            check(r[2...].allSatisfy { $0.label.hasPrefix("(after Return) ") } && r[0].label == "a", "\(name): the label says so", r.map { $0.label })
            check(GuardRules.all(r) == "ab" + GuardRules.clip(r), "\(name): his app did not come back: every letter is on the clipboard", GuardRules.all(r).debugDescription)
        }
        var r = judged([a, (36, [], "\r"), x, (36, [], "\r"), y])
        check(GuardRules.clip(r) == "\nx\ny" && pressed(r) == "a", "two Returns: the lines stay apart", GuardRules.clip(r).debugDescription)
        r = judged([(36, [], "\r")])
        check(pressed(r).isEmpty && !r[0].replay, "a Return alone: nothing is pressed")
        for (name, k) in ends {
            let only = judged([k, k]), after = judged([a, k])
            check(GuardRules.clip(only).isEmpty && GuardRules.all(only).isEmpty, "\(name), nothing else held: his clipboard is left alone", GuardRules.clip(only).debugDescription)
            check(pressed(after) == "a" && GuardRules.clip(after).isEmpty, "a letter, then \(name): the letter comes back, his clipboard is left alone", GuardRules.clip(after).debugDescription)
        }
        r = judged([(36, [], "\r"), x])
        check(GuardRules.clip(r) == "\nx", "a Return, then a letter: both are on the clipboard", GuardRules.clip(r).debugDescription)
        r = judged([a, (36, [], "\r"), (9, .maskCommand, "v"), (51, [], "\u{7f}")])
        check(r.map { $0.replay } == [true, false, false, false], "cmd V and Backspace after a Return are not pressed either", r.map { $0.replay })

        // as before v79
        r = judged([a, b, (51, [], "\u{7f}"), (48, [], "\t"), (123, [], "\u{F702}"), (9, .maskCommand, "v"), (38, [], "j"), (46, [], "m"), (38, .maskCommand, "j")])
        check(r.map { $0.replay } == [true, true, true, true, true, true, true, true, false], "no Return: letters, j, m, Backspace, Tab, arrows, cmd V pressed; cmd J not", r.map { $0.replay })
        check(GuardRules.clip(r).isEmpty, "no Return: the clipboard stays his")
        r = judged([a, (53, [], "\u{1b}"), (8, .maskControl, "\u{3}"), (2, .maskControl, "\u{4}"), b])
        check(r.map { $0.replay } == [true, false, false, false, true], "Escape, ctrl C, ctrl D are left out, the rest goes on", r.map { $0.replay })
        r = judged([a, tab, x, (36, [], "\r"), y])
        check(pressed(r) == "a" && GuardRules.clip(r) == "x\ny" && r[2].label == "(after switch) x" && r[4].label == "(after switch) y", "after cmd Tab: the clipboard, label (after switch)", r.map { $0.label })
        r = judged([a, (36, [], "\r"), tab, y])
        check(GuardRules.clip(r) == "\ny" && r[3].label == "(after Return) y", "a Return, then cmd Tab: the first one names it", r.map { $0.label })
        print(bad == 0 ? "ALL PASS" : "\(bad) FAILED")
        exit(bad == 0 ? 0 : 1)
    }
}
