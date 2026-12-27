// v74: the marker of the guard: there when the tap starts, gone when the tap cannot start. No window, no tap, no key.
import Foundation
@testable import MacroApp

@main struct Tests {
    static func main() {
        var bad = 0
        func check(_ ok: Bool, _ what: String) { print((ok ? "ok    " : "FAIL  ") + what); if !ok { bad += 1 } }
        let path = NSTemporaryDirectory() + "marker-\(getpid())"
        let there = { FileManager.default.fileExists(atPath: path) }
        var atStart = ""
        let held = InputLock.marked(path, "me: a job") { atStart = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""; return true }
        check(held && atStart == "me: a job", "the marker stands, whole, when the tap starts")
        check(there(), "and stays while it is held")
        atStart = ""
        let none = InputLock.marked(path, "me: another") { atStart = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""; return false }
        check(!none && atStart == "me: another", "a tap that cannot start: refused")
        check(!there(), "and its marker is removed")
        try? FileManager.default.removeItem(atPath: path)
        exit(bad == 0 ? 0 : 1)
    }
}
