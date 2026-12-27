// tests/LibraryTableTests.swift: v72, one store: every recording a macro of the LIBRARY, the older ones once, and the table's sorting.
// Own home folder, a window outside every screen, no engine start, no tap, no key.
//   TESTS=LibraryTableTests sh tests/run_editor_tests.sh   (SHOT=<path>: picture <path>.table.png; DATA=<a copy of ~/.mantra_macro>: that data
//   comes in instead of the made-up one: says how many, and that nothing of it is lost or doubled)
import AppKit
import SwiftUI
@testable import MacroApp

@main struct LibraryTableTests {
    static var bad = 0
    static func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w) }
    static func spin(_ s: Double = 0.3) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func texts() -> [String: String] { Dictionary(uniqueKeysWithValues: Macros.list().map { ($0, Macros.read($0).text ?? "?") }) }
    static func finish() -> Never { print(bad == 0 ? "ALL OK (library table)" : "\(bad) FAILED (library table)"); exit(bad == 0 ? 0 : 1) }
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let e = Engine.shared, h = e.history
        if let data = ProcessInfo.processInfo.environment["DATA"] {
            for d in ["macros", "history", "recordings", "trash", "settings.json"] { mkdirs(DIR); try? fm.copyItem(atPath: data + "/" + d, toPath: DIR + "/" + d) }
            e.settings.load(); h.load()
            let was = texts(), rows = h.rows, dates = Macros.list().map { Macros.birth($0) }
            e.startHistory(); let now = texts(), new = Set(now.keys).subtracting(was.keys).sorted()
            print("     \(was.count) macros, \(rows.count) recorded: \(new.count) came in, now \(now.count): \(new)")
            for r in h.rows where !new.contains(r.macro ?? "") { print("     \(r.id) is \(r.macro ?? "deleted")") }
            ok(was.allSatisfy { now[$0.key] == $0.value } && was.keys.sorted(by: { $0.lowercased() < $1.lowercased() }).map { Macros.birth($0) } == dates, "every macro that was there has its text and its date")
            ok(h.rows.count == rows.count && h.rows.allSatisfy { $0.macro.map(Macros.exists) ?? ($0.deleted == true) }, "every recording is a macro")
            ok(Set(h.rows.compactMap(\.macro)).count == h.rows.compactMap(\.macro).count, "no two are the same macro")
            ok(new.allSatisfy { n in let r = h.rows.first { $0.macro == n }; return r != nil && abs(Macros.info(n).created.timeIntervalSince(r!.recorded)) < 1 && rows.contains { $0.id == r!.id && $0.text == now[n] } }, "each new one has the text and the date of its recording")
            e.startHistory(); ok(texts() == now, "a second start brings nothing"); finish()
        }
        func at(_ s: String) -> Date { Macros.stampFormat.date(from: s)! }
        mkdirs(MAC_DIR, REC_DIR, TRASH_DIR)
        func raw(_ f: String) -> String { _ = writeText(REC_DIR + "/" + f, "{}"); return f }
        // as v71 left them: an unsaved recording; one whose name a macro has; one that was saved under another name; two that were deleted
        _ = h.add(name: "4.9. 18.43", recorded: at("2026-09-04 18:43:46"), seconds: 1, text: "Sleep 1\n", macro: nil, raw: raw("a.json"))
        _ = h.add(name: "taken", recorded: at("2026-09-05 10:00:00"), seconds: 1, text: "Sleep 2\n", macro: nil, raw: raw("b.json"))
        _ = h.add(name: "5.9. 11.00", recorded: at("2026-09-05 11:00:00"), seconds: 1, text: "Sleep 3\n", macro: nil, raw: raw("c.json"))
        _ = h.add(name: "gone", recorded: at("2026-09-06 11:00:00"), seconds: 0, text: "Sleep 4\n", macro: nil, raw: nil)
        _ = h.add(name: "gone too", recorded: at("2026-09-07 11:00:00"), seconds: 2, text: "Sleep 5\n", macro: nil, raw: raw("d.json"))
        _ = writeText(TRASH_DIR + "/gone too.ahk", "Sleep 5\n")
        Macros.write("taken", "Sleep 20\n"); Macros.write("saved", "; last recording, recorded 2026-09-05 11:00:00\nSleep 30\n")
        ok(e.intoLibrary() == 2, "two older recordings come in")
        ok(texts() == ["4.9. 18.43": "Sleep 1\n", "taken": "Sleep 20\n", "taken (2)": "Sleep 2\n", "saved": "; last recording, recorded 2026-09-05 11:00:00\nSleep 30\n"], "each once, nothing written over, the deleted ones stay away: \(Macros.list())")
        ok(h.rows.first { $0.name == "saved" }?.id == "20260905-110000", "the one saved under another name is joined to that macro")
        ok(Macros.info("4.9. 18.43").created == at("2026-09-04 18:43:46") && Macros.info("saved").created == at("2026-09-05 11:00:00"), "with the date they were recorded")
        ok(e.intoLibrary() == 0 && Macros.list().count == 4 && e.deletedRows.map(\.name) == ["gone too", "gone"], "again: nothing new; the deleted ones can come back")
        // an edit and a rename keep the date
        _ = e.saveScript("4.9. 18.43", "Sleep 9\n"); e.rename("4.9. 18.43", "beta 10"); ok(Macros.info("beta 10").created == at("2026-09-04 18:43:46") && Macros.read("beta 10").text == "Sleep 9\n", "an edit and a new name keep the date")
        e.trash("beta 10"); e.startHistory(); ok(!Macros.exists("beta 10"), "deleted: it does not come back by itself")
        ok(e.historySave(h.rows.first { $0.name == "beta 10" }?.id ?? "") == nil && Macros.info("beta 10").created == at("2026-09-04 18:43:46"), "brought back: with its date")

        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: ROW_WIDTH, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {})); w.orderFrontRegardless(); spin(0.6)
        func record(_ name: String? = nil) { e.pending = name; e.t0 = Date().timeIntervalSince1970 - 2; e.events = [RecEvent(kind: "leftMouseDown", t: 0.5, x: 10, y: 20), RecEvent(kind: "leftMouseUp", t: 0.6, x: 10, y: 20)]; e.stopRecording(); spin() }
        record(); ok(e.current == "Untitled Macro 1" && Macros.read("Untitled Macro 1").text?.contains("Click 10, 20") == true, "a recording is in the Library at once: \(e.current ?? "-")")
        record("beta 9"); ok(e.current == "beta 9" && Macros.exists("beta 9"), "under the name he gave")
        e.events = []; let n = Macros.list().count; e.stopRecording(); ok(Macros.list().count == n && e.current == nil, "nothing recorded: no macro")
        e.settings.triggers["taken"] = Trigger(mods: [], key: "f5", on: true)
        func order(_ by: String, _ asc: Bool) -> [String] { e.libraryRows(by: by, asc: asc).map(\.name) }
        ok(order("name", true) == ["beta 9", "beta 10", "saved", "taken", "taken (2)", "Untitled Macro 1"], "by name, numbers as numbers: \(order("name", true))")
        ok(order("created", false).last == "beta 10" && Set(order("created", false).prefix(3)) == ["beta 9", "Untitled Macro 1", "taken"], "newest first: \(order("created", false))")
        for by in Settings.SORTS { ok(order(by, true) == order(by, false).reversed(), "\(by): the other way is the same list turned") }
        ok(order("hotkey", true).first == "taken", "by hotkey: the ones with a key first")
        ok(e.settings.librarySort == "created" && !e.settings.libraryAsc, "first opening: newest first")
        e.librarySortClick("name"); ok(e.settings.librarySort == "name" && e.settings.libraryAsc, "a click on NAME: from A")
        e.librarySortClick("name"); let s = Settings(); s.load(); ok(s.librarySort == "name" && !s.libraryAsc, "a second click turns it, and it is in settings.json"); e.librarySortClick("created")
        UIBridge.shared.send(["op": "tab", "tab": "library"]); spin(0.5); let R = UIBridge.shared.row, all = Macros.list()
        for c in ["name", "created", "hotkey"] { ok(Set(all.map { R["library-\(c):\($0)"]?.minX ?? -1 }) == [R["library-head-" + c]?.minX ?? -2], "the header \(c) stands on its column") }
        ok(all.allSatisfy { n in Set(["created", "open", "run", "hotkey", "delete"].map { R["library-\($0):\(n)"]?.midY ?? -1 }).count == 1 }, "one middle line in every row")
        if let p = ProcessInfo.processInfo.environment["SHOT"], let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: p + ".table.png"))
        }
        finish()
    }
}
