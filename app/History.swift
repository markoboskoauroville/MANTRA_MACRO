// History.swift: v63 (27.12.2026, Marko: "every macro I created, even if it's not stored, store it under History ... they are
// basically History until they are deleted ... I don't need to manually save. This is like autosave.")
// One file a row, ~/.mantra_macro/history/<id>.json, written the moment a recording stops: no index that could break, a crash loses
// nothing. A row holds its own text. While `macro` names a saved macro the row follows that macro's text (as a quick key does,
// QuickKeys.swift); once that macro is deleted the row keeps its last text. Only delete / deleteAll take a row away, with its raw events.
// v72: one store with the LIBRARY: a recording is a macro there at once and the row holds what the file cannot: the length, the raw events, and
// the last text of a macro that was deleted (`deleted`), so it can come back.
import Foundation

final class History {
    struct Row: Codable, Equatable, Identifiable {
        var id: String; var name: String; var recorded: Date; var seconds: Double
        var text: String
        var macro: String?                     // the saved macro this recording became
        var raw: String?                       // its events, a file name in recordings/
        var deleted: Bool?                     // v72: he deleted the macro: it does not come back by itself
        var lines: Int { text.components(separatedBy: "\n").filter { let s = $0.trimmingCharacters(in: .whitespaces); return !s.isEmpty && !s.hasPrefix(";") }.count }
    }
    private(set) var rows: [Row] = []          // newest first
    private let dir: String, rawDir: String
    private let read: (String) -> String?      // the text of a saved macro, nil when there is none
    init(dir: String, rawDir: String, read: @escaping (String) -> String?) { self.dir = dir; self.rawDir = rawDir; self.read = read }

    subscript(_ id: String?) -> Row? { rows.first { $0.id == id } }
    private func path(_ id: String) -> String { dir + "/" + id + ".json" }

    func load() {
        let dec = JSONDecoder()
        rows = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".json") }.compactMap {
            guard let d = FileManager.default.contents(atPath: dir + "/" + $0), let r = try? dec.decode(Row.self, from: d), r.id + ".json" == $0 else { return nil }
            return r
        }
        sort()
    }
    private func sort() { rows.sort { ($0.recorded, $0.id) > ($1.recorded, $1.id) } }

    @discardableResult private func put(_ r: Row) -> Bool {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        guard let d = try? JSONEncoder().encode(r), (try? d.write(to: URL(fileURLWithPath: path(r.id)), options: .atomic)) != nil else { return false }
        if let i = rows.firstIndex(where: { $0.id == r.id }) { rows[i] = r } else { rows.append(r); sort() }
        return true
    }
    /// nil = the disk refused it
    func add(name: String, recorded: Date, seconds: Double, text: String, macro: String?, raw: String?) -> String? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmmss"
        let base = f.string(from: recorded)
        var id = base, n = 2
        while self[id] != nil || FileManager.default.fileExists(atPath: path(id)) { id = base + "-\(n)"; n += 1 }
        return put(Row(id: id, name: name, recorded: recorded, seconds: seconds, text: text, macro: macro, raw: raw)) ? id : nil
    }
    @discardableResult func change(_ id: String, _ f: (inout Row) -> Void) -> Bool {
        guard var r = self[id] else { return false }
        let was = r; f(&r)
        return r == was || put(r)
    }
    /// the rows of saved macros take the text those have now
    func refresh() {
        for r in rows { if let m = r.macro, let t = read(m), t != r.text { change(r.id) { $0.text = t } } }
    }
    func macroRenamed(_ old: String, _ new: String) {
        for r in rows where r.macro == old { change(r.id) { if $0.name == old { $0.name = new }; $0.macro = new } }
    }
    /// after refresh(): the macro goes, its row stays with the last text
    func macroDeleted(_ n: String) { for r in rows where r.macro == n { change(r.id) { $0.macro = nil; $0.deleted = true } } }

    /// the row and its raw events; false = still on the disk
    @discardableResult func delete(_ id: String) -> Bool {
        guard let r = self[id] else { return false }
        let fm = FileManager.default
        if let raw = r.raw, fm.fileExists(atPath: rawDir + "/" + raw), (try? fm.removeItem(atPath: rawDir + "/" + raw)) == nil { return false }
        guard (try? fm.removeItem(atPath: path(id))) != nil else { return false }
        rows.removeAll { $0.id == id }
        return true
    }
}

extension Engine {
    static let HIST_DIR = DIR + "/history"

    /// at start: the rows, and every recording on disk that has none (those made before v63; a row the app could not write any more)
    func startHistory() {
        history.load(); history.refresh()
        let known = Set(history.rows.compactMap(\.raw))
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        for file in ((try? fm.contentsOfDirectory(atPath: REC_DIR)) ?? []).sorted() where file.hasSuffix(".json") && !known.contains(file) {
            let p = REC_DIR + "/" + file
            guard let r = Macros.readRecording(p), !r.events.isEmpty else { continue }
            let made = (try? fm.attributesOfItem(atPath: p)[.modificationDate]) as? Date
            _ = history.add(name: String(file.dropLast(5)), recorded: f.date(from: r.recorded) ?? made ?? Date(), seconds: r.events.last?.t ?? 0,
                            text: Script.fromEvents(r.events, keyNames: KeyMap.names, header: ["recorded " + r.recorded]), macro: nil, raw: file)
        }
        intoLibrary()
        if settings.current == nil, let r = history[settings.historyRow] {
            if let m = r.macro { settings.current = m; settings.historyRow = nil } else { text = r.text }
        } else { settings.historyRow = nil }
    }
    /// v72: every recording that is no macro yet becomes one, each once: a macro that says it was recorded in that very second IS that recording
    /// and is only joined to its row. A deleted one stays deleted. How many files were made.
    @discardableResult func intoLibrary() -> Int {
        let open = history.rows.filter { $0.macro == nil && $0.deleted != true }
        guard !open.isEmpty else { return 0 }
        let owned = Set(history.rows.compactMap(\.macro))
        var saved: [String: String] = [:], made = 0
        for n in Macros.list() where !owned.contains(n) { let r = Macros.info(n).recorded; if !r.isEmpty, saved[r] == nil { saved[r] = n } }
        for r in open.reversed() {
            // before v72 a deleted macro left a row like this one: made by the deletion (no events), or its text is in the trash folder
            if r.raw == nil || readText(TRASH_DIR + "/" + r.name + ".ahk") == r.text { history.change(r.id) { $0.deleted = true }; continue }
            var n = saved.removeValue(forKey: Macros.stampFormat.string(from: r.recorded)) ?? ""
            if n.isEmpty {
                n = Macros.clean(r.name); n = n.isEmpty ? untitled() : Macros.free(n)
                guard Macros.write(n, r.text) == nil else { continue }
                Macros.setCreated(n, r.recorded); made += 1
            }
            history.change(r.id) { $0.macro = n; $0.name = n; $0.text = Macros.read(n).text ?? $0.text }
        }
        return made
    }
    /// the macros that can come back, the last deleted recording first
    var deletedRows: [History.Row] { history.rows.filter { r in r.macro.map { !Macros.exists($0) } ?? true } }
    /// the text of the unsaved recording in the player changed in the window: its row has it at once, nothing to save
    func historyEdited(_ id: String, _ t: String) {
        guard history.change(id, { $0.text = t }) else { return say("cannot write the History", ORANGEC, 4) }
        if current == nil && settings.historyRow == id { text = t; _ = writeText(LAST_AHK, t) }
    }
    /// the row became the saved macro n
    func historySaved(_ id: String, as n: String) {
        history.change(id) { $0.macro = n; $0.name = n; $0.deleted = nil; $0.text = Macros.read(n).text ?? $0.text }
        if settings.historyRow == id { settings.historyRow = nil; settings.save() }
        changed()
    }
    func historyRename(_ id: String, _ s: String) -> String? {
        let n = Macros.clean(s)
        guard history[id] != nil else { return "no such row" }
        guard !n.isEmpty else { return "no name" }
        guard history.change(id, { $0.name = n }) else { return "cannot write the row" }
        changed(); return nil
    }
    func historyRun(_ id: String, by: Caller = .macro) -> String? {
        history.refresh()
        guard let r = history[id] else { return "no such row" }
        if recording { stopRecording() }
        if let m = r.macro, Macros.exists(m) { runMacro(m, by: by, source: "history"); return nil }       // recalibrated first, as ever
        return runScript(r.text, r.name, by: by, source: "history") == nil ? (PauseGate.shared.paused ? "paused" : lastError?.msg ?? "it did not start") : nil
    }
    /// into the player and the editor
    func historyOpen(_ id: String) -> String? {
        history.refresh()
        guard let r = history[id] else { return "no such row" }
        if recording { stopRecording() }
        if let m = r.macro, Macros.exists(m) { return loadMacro(m, quiet: true) ? nil : "cannot read " + m }
        pending = nil; current = nil; quickOpen = nil; text = r.text; _ = writeText(LAST_AHK, r.text)
        settings.current = nil; settings.historyRow = id; settings.save()
        changed(); return nil
    }
    func historySave(_ id: String, as s: String? = nil) -> String? {
        guard let r = history[id] else { return "no such row" }
        if let m = r.macro, Macros.exists(m) { return "it is saved already: " + m }
        let n = Macros.clean(s ?? r.name)
        guard !n.isEmpty else { return "no name" }
        guard !Macros.exists(n) else { return "there is already a macro called " + n + ": rename that one first" }
        if let e = Macros.write(n, r.text) { return e }
        Macros.setCreated(n, r.recorded)
        Slots.autoPlace(&settings.slots, n)
        if current == nil && settings.historyRow == id { current = n; settings.current = n; text = r.text }
        settings.save(); historySaved(id, as: n)
        return nil
    }
    func historyDelete(_ ids: [String]) -> String? {
        var left = 0
        for id in ids {
            let isLast = history[id]?.raw.map { fm.contentsEqual(atPath: REC_DIR + "/" + $0, andPath: LAST_JSON) } ?? false
            guard history.delete(id) else { left += 1; continue }
            // the last recording is this row: its copies go with it
            if settings.historyRow == id || isLast {
                settings.historyRow = nil; settings.save()
                for f in [LAST_AHK, LAST_JSON] { try? fm.removeItem(atPath: f) }
                if current == nil { text = nil }
            }
        }
        changed()
        return left == 0 ? nil : "\(left) not deleted"
    }

    /// GET /history; POST /history/text {id}, /history/rename {id, name}, /run {id}, /open {id}, /save {id, name?},
    /// /delete {id}, /delete-all {confirm: true}
    func historyApi(_ method: String, _ path: String, _ j: [String: Any]) -> ([String: Any], Int) {
        let id = j["id"] as? String ?? "", iso = ISO8601DateFormatter()
        func reply(_ why: String?) -> ([String: Any], Int) { why == nil ? (["ok": true, "id": id], 200) : (["ok": false, "error": why!], 409) }
        func busyWindow() -> Bool { UIBridge.shared.busy() || recording }
        switch (method, path) {
        case ("GET", "/history"):
            return (["ok": true, "count": history.rows.count, "rows": history.rows.map {
                ["id": $0.id, "name": $0.name, "recorded": iso.string(from: $0.recorded), "seconds": $0.seconds, "lines": $0.lines, "macro": $0.macro ?? ""] as [String: Any]
            }], 200)
        case ("POST", "/history/text"):
            history.refresh()
            guard let r = history[id] else { return reply("no such row") }
            return (["ok": true, "id": id, "name": r.name, "text": r.text], 200)
        case ("POST", "/history/rename"): return reply(historyRename(id, j["name"] as? String ?? ""))
        case ("POST", "/history/run"): return reply(historyRun(id, by: .claude))
        case ("POST", "/history/open"): return reply(busyWindow() ? "unsaved changes or a recording" : historyOpen(id))
        case ("POST", "/history/save"): return reply(historySave(id, as: j["name"] as? String))
        case ("POST", "/history/delete"): return reply(historyDelete([id]))
        case ("POST", "/history/delete-all"):
            guard j["confirm"] as? Bool == true else { return reply("send {\"confirm\": true}: every row goes from the disk") }
            return reply(historyDelete(history.rows.map(\.id)))
        default: return (["error": "no such route"], 404)
        }
    }
}
