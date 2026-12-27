// Library.swift: v68 (27.12.2026, Marko: "Each macro listed there has action buttons: Open, it's open in editor, Run, it's run now,
// Hotkey, assign any hotkey on the keyboard, Delete"). What the four buttons of a LIBRARY row do, and their door. The key lives where the
// KEY control keeps it (settings.json "triggers"); a deleted macro can come back and its file goes to the trash folder.
// v72: the rows as a table: sorted by name, date created or key.
import Foundation

extension Engine {
    static let createdFormat: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "dd.MM.yyyy HH:mm"; return f }()
    /// the rows of the LIBRARY in the order he chose, or in the one asked for
    func libraryRows(_ search: String = "", by: String? = nil, asc: Bool? = nil) -> [Macros.Info] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), by = by ?? settings.librarySort, asc = asc ?? settings.libraryAsc
        let list = Macros.list().filter { q.isEmpty || $0.lowercased().contains(q) }.map(Macros.info)
        func names(_ a: Macros.Info, _ b: Macros.Info) -> Bool { let c = a.name.localizedStandardCompare(b.name); return c == .orderedSame ? a.name < b.name : c == .orderedAscending }
        let up: (Macros.Info, Macros.Info) -> Bool
        switch by {
        case "created": up = { $0.created == $1.created ? names($0, $1) : $0.created < $1.created }
        case "hotkey":          // the macros that have a key first
            let label = settings.triggers.mapValues { keyLabel(Binding(mods: $0.mods, key: $0.key)) }
            up = { a, b in
                guard let x = label[a.name] else { return label[b.name] == nil && names(a, b) }
                guard let y = label[b.name] else { return true }
                return x == y ? names(a, b) : x.localizedStandardCompare(y) == .orderedAscending
            }
        default: up = names
        }
        return list.sorted { asc ? up($0, $1) : up($1, $0) }
    }
    /// a click on a header: sorted by it, the newest date first and the others from A; a second click turns the order
    func librarySortClick(_ by: String) {
        guard Settings.SORTS.contains(by) else { return }
        settings.libraryAsc = settings.librarySort == by ? !settings.libraryAsc : by != "created"
        settings.librarySort = by; settings.save(); changed()
    }
    func isRunning(_ n: String) -> Bool { activeRuns.contains { $0.name == n } }
    /// Run, or Stop while it runs; nil = done as asked
    func libraryRun(_ n: String, by: Caller = .macro) -> String? {
        if isRunning(n) { stopRuns(n); return nil }
        guard Macros.exists(n) else { return "no macro called " + n }
        if PauseGate.shared.paused { return "Macro Recorder is paused" }
        if recording { stopRecording() }
        lastError = nil
        runMacro(n, by: by, source: "library")          // recalibrated first, as ever
        return lastError.map { $0.name == n ? $0.msg : nil } ?? nil
    }
    private func stopRuns(_ n: String) { for r in activeRuns where r.name == n { stopRun(r.id) } }

    /// Hotkey: the first click waits for a key (Esc or 10 s: the old one stays), a click while it waits takes the key away
    func hotkeyClick(_ n: String) {
        guard capturing == "learn:" + n else { return learnKey(n) }
        KeyRemap.shared.cancelLearn(); capturing = nil
        setFKey(n, "")
    }
    /// the key he pressed: any key of the keyboard, unless something has it already
    @discardableResult func hotkeyPressed(_ n: String, _ mods: [String], _ key: String) -> (Bool, String) {
        capturing = nil
        let r = setTrigger(n, key: nil, on: true, chord: Binding(mods: cleanMods(mods), key: key))
        if !r.0 { bindKeys(); changed() }          // the keys went off while it waited
        say(r.1, r.0 ? GREYC : ORANGEC, r.0 ? 3 : 4)
        return r
    }
    /// a key that is one of the keypad's and plays a quick key's macro alone (KEYPAD ALONE), or the macro behind a chord the app uses
    func macroBehind(_ mods: [String], _ key: String) -> String? {
        if let c = KeyMap.codes[key], let q = QuickKeys.KEYS.first(where: { mods.isEmpty ? (settings.keypadRow ? $0.row : $0.pad) == c : $0.pad == c || $0.row == c }),
           sameMods(mods, QuickKeys.MODS) || (mods.isEmpty && settings.keypadAlone) { return quick.slots[q.id]?.name }
        if sameMods(mods, settings.loadMods) || sameMods(mods, settings.runMods) { return settings.slots[key] }
        return nil
    }

    static let DELETE_SAYS = "It leaves the Library and its key is free. Deleted, beside the search, brings it back; its file goes to ~/.mantra_macro/trash."
    func libraryDelete(_ n: String) -> String? {
        guard Macros.exists(n) else { return "no macro called " + n }
        if capturing == "learn:" + n { KeyRemap.shared.cancelLearn(); capturing = nil }
        stopRuns(n)
        flushWindow()
        return trash(n)
    }
}

/// GET /ui/library: the rows; POST /ui/library/open|run|hotkey|delete {name}: a click on that button. run again = Stop; hotkey: the first
/// click waits for a key, the second clears; delete asks: {confirm: true} is the answer Delete
enum LibraryApi {
    static func api(_ method: String, _ path: String, _ j: [String: Any]) -> ([String: Any], Int) {
        let e = Engine.shared, n = j["name"] as? String ?? ""
        func no(_ why: String, _ code: Int = 409) -> ([String: Any], Int) { (["ok": false, "error": why], code) }
        func row(_ n: String) -> [String: Any] {
            let t = e.settings.triggers[n]
            return ["ok": true, "name": n, "key": t?.key ?? "", "mods": t?.mods ?? [], "key_on": t?.on ?? false,
                    "label": t.map { keyLabel(Binding(mods: $0.mods, key: $0.key)) } ?? "", "running": e.isRunning(n), "waiting": e.capturing == "learn:" + n]
        }
        if method == "GET", path == "/ui/library" || path.hasPrefix("/ui/library?") {          // v72: ?sort=&order= answers in that order, his stays
            let q = URLComponents(string: path)?.queryItems ?? [], by = q.first { $0.name == "sort" }?.value, order = q.first { $0.name == "order" }?.value
            guard by.map(Settings.SORTS.contains) ?? true, order.map(["asc", "desc"].contains) ?? true else { return no("sort=name|created|hotkey, order=asc|desc") }
            let rows = e.libraryRows(by: by, asc: order.map { $0 == "asc" })
            return (["ok": true, "note": e.note, "sort": by ?? e.settings.librarySort, "order": order ?? (e.settings.libraryAsc ? "asc" : "desc"), "deleted": e.deletedRows.map(\.name),
                     "rows": rows.map { i in row(i.name).merging(["created": Engine.createdFormat.string(from: i.created), "created_at": i.created.timeIntervalSince1970]) { $1 } }], 200)
        }
        guard method == "POST" else { return (["error": "no such route"], 404) }
        if path == "/ui/library/sort" {
            guard let by = j["by"] as? String, Settings.SORTS.contains(by) else { return no("send {\"by\": \"name\"}, created or hotkey") }
            e.librarySortClick(by)
            return (["ok": true, "sort": e.settings.librarySort, "order": e.settings.libraryAsc ? "asc" : "desc"], 200)
        }
        guard Macros.exists(n) else { return no("no macro called " + n, 404) }
        switch path {
        case "/ui/library/open":
            if UIBridge.shared.busy() || e.recording { return no("unsaved changes or a recording") }
            UIApi.ask(["op": "library-open", "macro": n])
            return (["ok": true, "name": n], 200)
        case "/ui/library/run":
            if let why = e.libraryRun(n, by: .claude) { return no(why) }
            return (row(n), 200)
        case "/ui/library/hotkey": e.hotkeyClick(n); return (row(n), 200)
        case "/ui/library/delete":
            guard j["confirm"] as? Bool == true else { return no("Delete \(n) from the Library? " + Engine.DELETE_SAYS + " Send {\"confirm\": true}") }
            if let why = e.libraryDelete(n) { return no(why) }
            return (["ok": true, "name": n], 200)
        default: return (["error": "no such route"], 404)
        }
    }
}
