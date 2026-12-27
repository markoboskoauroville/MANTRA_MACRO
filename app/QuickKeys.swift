// QuickKeys.swift: v59 (27.12.2026, Marko: "we are writing macro to numeric keyboard numbers"). QUICK ASSIGN: a macro is stored
// under one of the 16 keys of the numeric keypad and runs with ⌃⌥⌘ + that key; the ten digits also work on the number row.
// "It's memorized under that number until I put something other under that number, and then the application asks me": there is
// no delete. A key holds the macro's name AND its own copy of the text (~/.mantra_macro/quick.json): while the macro is in the
// list the key plays it as it is now and follows a rename; once it is deleted the key plays its copy.
// NumLock (the 17th key of his G815's keypad) is left out: macOS sends it as Clear.
// Pure: tested alone by tests/QuickKeysTests.swift. The chords are bound in Engine.bindKeys through the one key engine (Keys.swift).
import Foundation

final class QuickKeys {
    struct Key { let id: String; let label: String; let pad: Int; let row: Int?; let words: [String] }
    struct Slot: Codable, Equatable { var name: String; var text: String; var deleted: Bool }
    enum Answer: Equatable { case stored, taken(String), refused(String) }
    static let MODS = ["ctrl", "alt", "cmd"]
    static let KEYS: [Key] = [
        Key(id: "0", label: "0", pad: 82, row: 29, words: []), Key(id: "1", label: "1", pad: 83, row: 18, words: []),
        Key(id: "2", label: "2", pad: 84, row: 19, words: []), Key(id: "3", label: "3", pad: 85, row: 20, words: []),
        Key(id: "4", label: "4", pad: 86, row: 21, words: []), Key(id: "5", label: "5", pad: 87, row: 23, words: []),
        Key(id: "6", label: "6", pad: 88, row: 22, words: []), Key(id: "7", label: "7", pad: 89, row: 26, words: []),
        Key(id: "8", label: "8", pad: 91, row: 28, words: []), Key(id: "9", label: "9", pad: 92, row: 25, words: []),
        Key(id: ".", label: ".", pad: 65, row: nil, words: ["dot", "decimal", ","]),
        Key(id: "enter", label: "Enter", pad: 76, row: nil, words: ["return"]),
        Key(id: "+", label: "+", pad: 69, row: nil, words: ["plus"]),
        Key(id: "-", label: "−", pad: 78, row: nil, words: ["minus"]),
        Key(id: "*", label: "×", pad: 67, row: nil, words: ["multiply", "times"]),
        Key(id: "/", label: "÷", pad: 75, row: nil, words: ["divide"]),
    ]
    static func key(_ word: String) -> Key? {
        var w = word.lowercased()
        if w.hasPrefix("pad"), w.count > 3 { w = String(w.dropFirst(3)) }
        return KEYS.first { $0.id == w || $0.words.contains(w) }
    }

    /// v60: the short sign of a key, for the row ("7", "↵")
    static func sign(_ k: Key) -> String { k.id == "enter" ? "↵" : k.label }
    /// v60 (Marko, 27.12.2026: "I see its number next to the icon of the Quick Assign"): the signs of the keys a macro is on
    func signs(_ name: String?) -> [String] {
        guard let name else { return [] }
        return QuickKeys.KEYS.filter { if let s = slots[$0.id] { return !s.deleted && s.name == name }; return false }.map(QuickKeys.sign)
    }

    private(set) var slots: [String: Slot] = [:]
    private let file: String
    private let read: (String) -> String?          // the text of a macro in the list, nil when there is none
    init(file: String, read: @escaping (String) -> String?) { self.file = file; self.read = read }

    func load() {
        slots = [:]
        guard let d = FileManager.default.contents(atPath: file) else { return }
        if let s = try? JSONDecoder().decode([String: Slot].self, from: d) { slots = s; return }
        // never written over: his keys may be in it
        try? FileManager.default.moveItem(atPath: file, toPath: file + ".bad-\(Int(Date().timeIntervalSince1970))")
    }
    @discardableResult private func save() -> Bool {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let d = try? enc.encode(slots) else { return false }
        return (try? d.write(to: URL(fileURLWithPath: file), options: .atomic)) != nil
    }

    func assign(_ id: String, _ name: String, overwrite: Bool) -> Answer {
        guard let k = QuickKeys.key(id) else { return .refused("no quick key called " + id) }
        guard let text = read(name) else { return .refused("no macro called " + name) }
        let was = slots[k.id]
        if let w = was, w.deleted || w.name != name, !overwrite { return .taken(w.name) }
        slots[k.id] = Slot(name: name, text: text, deleted: false)
        if !save() { slots[k.id] = was; return .refused("cannot write " + file) }
        return .stored
    }
    /// what the key plays now; live = the macro in the list, else the key's own copy
    func play(_ id: String) -> (name: String, text: String, live: Bool)? {
        guard let s = slots[id] else { return nil }
        if !s.deleted, let t = read(s.name) {
            if t != s.text { slots[id]?.text = t; save() }
            return (s.name, t, true)
        }
        return (s.name, s.text, false)
    }
    /// v64: the key's own copy edited, only while the key plays it and it is still the text the editor was given
    func setCopy(_ id: String, from was: String, to t: String) -> Bool {
        guard let s = slots[id], s.text == was, play(id)?.live == false else { return false }
        slots[id]?.text = t
        if save() { return true }
        slots[id] = s; return false
    }
    /// the copies follow the macros in the list (at start and after an edit)
    func refresh() {
        var any = false
        for (id, s) in slots where !s.deleted { if let t = read(s.name), t != s.text { slots[id]?.text = t; any = true } }
        if any { save() }
    }
    func renamed(_ old: String, _ new: String) {
        let ids = slots.filter { !$0.value.deleted && $0.value.name == old }.keys
        for id in ids { slots[id]?.name = new }
        if !ids.isEmpty { save() }
    }
    /// before the macro goes to the trash: the last text is copied, and from now on the key plays that copy
    func willDelete(_ name: String) {
        let ids = slots.filter { !$0.value.deleted && $0.value.name == name }.keys
        for id in ids { if let t = read(name) { slots[id]?.text = t }; slots[id]?.deleted = true }
        if !ids.isEmpty { save() }
    }
}
