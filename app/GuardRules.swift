// GuardRules.swift (v79, 1.1.2027): which of the keys he typed while the guard held are pressed again, and which go to the
// clipboard. Pure: no window, no event, no clipboard. Tests: sh tests/run_guard_tests.sh
// Why v79: a Return that is pressed again can SEND what he typed, and the guard knows only that his app is in front, not that
// the same chat or page is. So the first Return ends the replay: what stood before it is pressed, it and the rest are kept.
import CoreGraphics
import Foundation

struct GuardKey: Equatable {
    let code: CGKeyCode; let flags: CGEventFlags; let chars: String
    var replay = true, held = false         // held = typed after the replay ended: for the clipboard
    var label = ""
}

struct GuardRules {
    private(set) var ended = ""             // why the replay ended, the words of the label; "" = it still goes on

    /// one key, in the order he typed them
    mutating func judge(_ code: CGKeyCode, _ f: CGEventFlags, _ s: String) -> GuardKey {
        var k = GuardKey(code: code, flags: f, chars: s)
        if code == 53 { k.replay = false }                                            // Escape: the way out, never replayed
        if f.contains(.maskCommand) { k.replay = [0, 6, 7, 8, 9, 51, 117, 123, 124, 125, 126].contains(Int(code)) }   // ⌘A Z X C V ⌫ ⌦ arrows
        if f.contains(.maskControl) && (code == 8 || code == 2) { k.replay = false }  // ⌃C ⌃D would interrupt or close his terminal
        k.label = GuardRules.label(code, f, s)
        if ended.isEmpty && GuardRules.isReturn(code, f, s) { ended = "after Return" }
        if !ended.isEmpty { k.replay = false; k.held = true; k.label = "(\(ended)) " + k.label }
        if ended.isEmpty && GuardRules.isSwitch(code, f) { ended = "after switch" }
        return k
    }

    /// what the clipboard gets: the keys from the end of the replay on, as text
    static func clip(_ ks: [GuardKey]) -> String { text(ks.filter { $0.held }) }

    /// nothing could be pressed (his app did not come back): all of it
    static func all(_ ks: [GuardKey]) -> String { text(ks.filter { $0.replay || $0.held }) }

    /// nothing but line ends = "": his clipboard is worth more than an empty line
    private static func text(_ ks: [GuardKey]) -> String {
        let t = ks.map { k in
            if isReturnKey(k.code, k.flags) { return "\n" }
            return k.flags.contains(.maskCommand) || k.flags.contains(.maskControl) ? "" : k.chars
        }.joined()
        return t.unicodeScalars.allSatisfy { $0 == "\r" || $0 == "\n" } ? "" : t
    }

    /// Return and Enter with any modifier, ⌃J and ⌃M (the same two characters in a terminal)
    private static func isReturnKey(_ code: CGKeyCode, _ f: CGEventFlags) -> Bool {
        code == 36 || code == 76 || (f.contains(.maskControl) && (code == 38 || code == 46))
    }
    /// also an event of any other key that carries a line end as its character (text typed by a remote-control app)
    static func isReturn(_ code: CGKeyCode, _ f: CGEventFlags, _ s: String) -> Bool {
        isReturnKey(code, f) || s.unicodeScalars.contains { $0 == "\r" || $0 == "\n" }
    }

    /// v34: shortcuts that leave his app (switch, hide, quit, close, minimise, Spotlight, Spaces, Mission Control)
    static func isSwitch(_ code: CGKeyCode, _ f: CGEventFlags) -> Bool {
        let c = Int(code)
        if f.contains(.maskCommand) && [48, 50, 49, 4, 12, 13, 46].contains(c) { return true }     // ⌘⇥ ⌘` ⌘Space ⌘H ⌘Q ⌘W ⌘M
        if f.contains(.maskControl) && [123, 124, 125, 126].contains(c) { return true }          // ⌃← ⌃→ ⌃↓ ⌃↑ (Spaces)
        return c == 160 || c == 131                                                              // Mission Control, Launchpad
    }

    static func label(_ code: CGKeyCode, _ f: CGEventFlags, _ s: String) -> String {
        var m = ""
        if f.contains(.maskControl) { m += "⌃" }
        if f.contains(.maskAlternate) { m += "⌥" }
        if f.contains(.maskCommand) { m += "⌘" }
        let names: [Int: String] = [36: "⏎", 76: "⏎", 48: "⇥", 51: "⌫", 117: "⌦", 53: "⎋", 123: "←", 124: "→", 125: "↓", 126: "↑", 49: "␣"]
        if let n = names[Int(code)] { return m + n }
        return m + (s.isEmpty ? "#\(code)" : (m.isEmpty ? s : s.uppercased()))
    }
}
