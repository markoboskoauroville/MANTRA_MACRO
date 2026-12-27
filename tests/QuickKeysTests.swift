// The 16 quick keys alone, no app, no screen, no file of his (a temporary folder):
//   swiftc -O -swift-version 5 -parse-as-library app/QuickKeys.swift tests/QuickKeysTests.swift -o build/quick_tests && build/quick_tests
import Foundation

@main enum QuickKeysTests {
    static var bad = 0
    static func check(_ ok: Bool, _ what: String) { print((ok ? "ok    " : "FAIL  ") + what); if !ok { bad += 1 } }
    static func main() {
        let dir = NSTemporaryDirectory() + "quick-" + UUID().uuidString
        try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let file = dir + "/quick.json"
        var macros = ["A": "Sleep 1", "B": "Sleep 2"]              // stands for the macros folder
        func make() -> QuickKeys { let q = QuickKeys(file: file, read: { macros[$0] }); q.load(); return q }

        let K = QuickKeys.KEYS
        check(K.count == 16 && Set(K.map { $0.id }).count == 16, "16 keys")
        check(Set(K.map { $0.pad }) == Set([82, 83, 84, 85, 86, 87, 88, 89, 91, 92, 65, 76, 69, 78, 67, 75]), "their keypad codes")
        check(K.filter { $0.row != nil }.count == 10, "ten of them also on the number row")
        check(QuickKeys.key("7")?.pad == 89 && QuickKeys.key("7")?.row == 26, "7 = keypad 89 and number row 26")
        for (w, id) in [("pad7", "7"), ("enter", "enter"), ("dot", "."), ("plus", "+"), ("-", "-"), ("*", "*"), ("divide", "/")] {
            check(QuickKeys.key(w)?.id == id, "the word \(w) is the key \(id)")
        }
        check(QuickKeys.key("clear") == nil && QuickKeys.key("") == nil, "NumLock/clear is not one of them")

        let q = make()
        check(q.assign("7", "A", overwrite: false) == .stored, "assign to an empty key")
        check(q.assign("7", "A", overwrite: false) == .stored, "the same macro again: no question")
        check(q.assign("7", "B", overwrite: false) == .taken("A"), "a taken key asks, and names the macro on it")
        check(q.slots["7"]?.name == "A", "and nothing was changed")
        check(q.assign("8", "nobody", overwrite: false) == .refused("no macro called nobody"), "a macro that is not there is refused")
        check(q.assign("7", "B", overwrite: true) == .stored && q.slots["7"]?.name == "B", "overwrite: the other macro is on the key")
        _ = q.assign("7", "A", overwrite: true)
        check(make().slots["7"]?.name == "A" && make().slots["7"]?.text == "Sleep 1", "after a restart: read back from the file")

        check(q.signs("A") == ["7"] && q.signs("B") == [] && q.signs(nil) == [], "v60: the sign of the key A is on, none for B")
        _ = q.assign("8", "A", overwrite: false); _ = q.assign("enter", "A", overwrite: false)
        check(q.signs("A") == ["7", "8", "↵"], "v60: a macro under three keys shows all three")
        _ = q.assign("8", "B", overwrite: true); _ = q.assign("enter", "B", overwrite: true)
        check(q.signs("A") == ["7"] && q.signs("B") == ["8", "↵"], "v60: overwritten: the sign goes to the other macro")

        macros["A"] = "Sleep 11"
        check(q.play("7")?.text == "Sleep 11" && q.play("7")?.live == true, "an edited macro: the key plays the new text")
        macros["C"] = macros.removeValue(forKey: "A"); q.renamed("A", "C")
        check(q.play("7")?.name == "C" && make().slots["7"]?.name == "C", "renamed: the key follows, also after a restart")

        q.willDelete("C"); macros["C"] = nil
        check(q.signs("C") == [], "v60: a deleted macro has no sign")
        let r = make()
        check(r.play("7")?.text == "Sleep 11" && r.play("7")?.live == false, "deleted and restarted: the key plays its own copy")
        macros["C"] = "Sleep 99"
        check(r.play("7")?.text == "Sleep 11", "a new macro with the old name does not take the key")
        check(r.assign("7", "C", overwrite: false) == .taken("C"), "and storing it there asks first")
        check(r.assign("7", "C", overwrite: true) == .stored && r.play("7")?.text == "Sleep 99", "then it is stored")
        check(r.play("0") == nil, "an empty key plays nothing")

        try! "{ broken".write(toFile: file, atomically: true, encoding: .utf8)
        let z = make()
        check(z.slots.isEmpty && z.assign("1", "B", overwrite: false) == .stored, "a broken file: the app goes on")
        let kept = (try? FileManager.default.contentsOfDirectory(atPath: dir))?.contains { $0.hasPrefix("quick.json.bad") } ?? false
        check(kept, "and the broken file is kept beside it, never written over")
        print(bad == 0 ? "ALL OK" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
    }
}
