// v76: which key-ups the input lock lets through. No window, no tap, no key.
import CoreGraphics
import Foundation
@testable import MacroApp

@main struct Tests {
    static func main() {
        var bad = 0
        func check(_ ok: Bool, _ what: String) { print((ok ? "ok    " : "FAIL  ") + what); if !ok { bad += 1 } }
        var h = HeldKeys([80, 59])                       // F19 and ctrl were down when the lock came on
        check(!h.releases(.keyDown, 80), "a repeat of the held key is still swallowed")
        check(h.releases(.keyUp, 80), "its up goes through")
        check(!h.releases(.keyUp, 80), "once: the next press under the lock stays swallowed, down and up")
        check(h.releases(.flagsChanged, 59), "the release of a modifier goes through")
        check(!h.releases(.flagsChanged, 59), "and a new press of it does not")
        check(!h.releases(.keyUp, 90), "the up of a key that was not down is swallowed")
        h.passed(.keyDown, 7); check(h.releases(.keyUp, 7), "a key pressed while the lock let his hands pass: its up goes through")
        h.passed(.keyDown, 7); h.passed(.keyUp, 7); check(!h.releases(.keyUp, 7), "pressed and released before: nothing is owed")
        exit(bad == 0 ? 0 : 1)
    }
}
