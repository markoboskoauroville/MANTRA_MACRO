// Library.swift: v68 (27.12.2026, Marko: "Each macro listed there has action buttons: Open, it's open in editor, Run, it's run now,
// Hotkey, assign any hotkey on the keyboard, Delete"). What the four buttons of a LIBRARY row do, and their door. The key lives where the
// KEY control keeps it (settings.json "triggers"); a deleted macro stays in the recorded list and its file goes to the trash folder.
import Foundation

extension Engine {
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

    static let DELETE_SAYS = "It leaves the Library and its key is free. It stays in the recorded list under MACRO, where Save to Library brings it back; its file goes to ~/.mantra_macro/trash."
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
        if (method, path) == ("GET", "/ui/library") { return (["ok": true, "note": e.note, "rows": Macros.list().map(row)], 200) }
        guard method == "POST" else { return (["error": "no such route"], 404) }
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
