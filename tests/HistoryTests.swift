// tests/HistoryTests.swift: v63, the History (app/History.swift) and its tab, in its own home folder and a window outside every
// screen; no engine start, no tap, no key. TESTS=HistoryTests sh tests/run_editor_tests.sh   (SHOT=<file.png>: a picture of the tab)
import AppKit
import SwiftUI
@testable import MacroApp

@main struct HistoryTests {
    static var bad = 0
    static func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w) }
    static func spin(_ s: Double = 0.15) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    static func ui(_ c: [String: Any]) { UIBridge.shared.send(c); spin() }
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let e = Engine.shared, h = e.history
        func disk() -> [String] { ((try? fm.contentsOfDirectory(atPath: Engine.HIST_DIR)) ?? []).sorted() }
        func fresh() -> History { let x = History(dir: Engine.HIST_DIR, rawDir: REC_DIR, read: { Macros.read($0).text }); x.load(); return x }
        // two recordings from before v63 and a file that is none
        mkdirs(REC_DIR, MAC_DIR)
        let ev = #"{"version":1,"recorded":"2026-12-26 10:00:00","events":[{"kind":"leftMouseDown","t":1.0,"x":5,"y":6},{"kind":"leftMouseUp","t":1.1,"x":5,"y":6}]}"#
        _ = writeText(REC_DIR + "/26.12. 10.00.json", ev); _ = writeText(REC_DIR + "/25.12. 09.00.json", ev.replacingOccurrences(of: "12-26 10", with: "12-25 09"))
        _ = writeText(REC_DIR + "/broken.json", "{")
        e.startHistory()
        ok(h.rows.map(\.name) == ["26.12. 10.00", "25.12. 09.00"], "old recordings are rows, newest first: \(h.rows.map(\.name))")
        ok(h.rows.first?.text.contains("Click 5, 6") == true && h.rows.first?.lines ?? 0 >= 1, "with their lines")
        e.startHistory(); ok(h.rows.count == 2 && disk().count == 2, "a second start adds nothing")

        // the end of a recording, as the engine does it: events in, Stop
        func record(_ n: Int, name: String? = nil) {
            e.pending = name; e.t0 = Date().timeIntervalSince1970 - 5
            e.events = []
            for i in 0..<n {
                let t = Double(i) + 0.5, x = Double(i + 10)
                e.events.append(RecEvent(kind: "leftMouseDown", t: t, x: x, y: 20))
                e.events.append(RecEvent(kind: "leftMouseUp", t: t + 0.1, x: x, y: 20))
            }
            e.stopRecording()
        }
        func row() -> String { h.rows.first { $0.macro != nil && $0.macro == e.current }?.id ?? "" }          // v72: a recording is a macro at once
        record(2); let a = row()
        record(3); let b = row()
        ok(a != b && h.rows.count == 4 && h[a]?.raw != h[b]?.raw, "two recordings in the same second are two rows with two files of events")
        record(0); ok(h.rows.count == 4, "a recording with nothing in it makes no row")
        ok(fresh().rows == h.rows, "what is on disk is what the list shows")
        record(1); let c = row()

        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: ROW_WIDTH, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: MainView(close: {}, quit: {}, edit: { _ in }, docs: {})); w.orderFrontRegardless(); spin(0.6)
        guard let code = UIBridge.shared.code else { print("FAIL no editor"); exit(1) }
        ok(code.text == h[c]?.text, "the window shows the last recording")
        ui(["op": "select", "line": 1]); ui(["op": "key", "chars": "Sleep 7\r"]); _ = UIBridge.shared.flush?()
        ok(fresh()[c]?.text == code.text && code.text.contains("Sleep 7") && h.rows.count == 5 && !UIBridge.shared.unsaved, "an edit goes into its row on disk, no new row, nothing unsaved")
        ui(["op": "undo"]); _ = UIBridge.shared.flush?(); ok(fresh()[c]?.text == code.text, "undo too")
        ok(e.text == code.text, "PLAY plays the edited text")
        Macros.write("other", "Sleep 1\n"); let kept = h[c]?.text
        ui(["op": "preview", "macro": "other"]); ui(["op": "key", "chars": "x"])
        ok(h[c]?.text == kept, "typing in another macro does not touch the row"); ui(["op": "reset"])

        ok(e.historyOpen(a) == nil, "open"); spin(0.3); ok(code.text == h[a]?.text, "another row stands in the editor")
        e.rename(h[a]?.macro ?? "", "first/one"); ok(fresh()[a]?.name == "first-one" && Macros.exists("first-one"), "a new name is in its row on disk")
        ok(e.historyRename(a, "  ") != nil && e.historyRename("no", "x") != nil, "no name and no row are refused")
        ok(e.historySave(a) != nil && Macros.read("other").text == "Sleep 1\n", "saved already: refused")
        _ = e.saveScript("first-one", "Sleep 99\n"); ok(fresh()[a]?.text == "Sleep 99\n" && h.rows.count == 5, "an edit of the saved macro is in its row")
        e.rename("first-one", "second"); ok(h[a]?.macro == "second" && h[a]?.name == "second", "a rename of the macro follows")
        e.trash("second"); ok(h[a]?.macro == nil && h[a]?.text == "Sleep 99\n", "the macro deleted: the row stays with its text")
        Macros.write("second", "Sleep 1\n"); h.refresh(); ok(h[a]?.text == "Sleep 99\n", "a new macro of that name does not touch it")
        record(2, name: "named"); let n = h.rows.first { $0.macro == "named" }
        ok(n != nil && e.settings.historyRow == nil, "a recording started with a name is a row too")

        e.changed(); spin(0.3); ui(["op": "tab", "tab": "macro"]); spin(0.4); ok(UIBridge.shared.tab == "macro", "the tab MACRO")
        if let p = ProcessInfo.processInfo.environment["SHOT"], let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: p))
        }
        e.t0 = 0; record(4); let last = row(), name = e.current ?? "-", raw2 = h[last]?.raw ?? "?"
        ok(has(LAST_AHK) && e.trash(name) == nil && e.historyDelete([last]) == nil && !has(LAST_AHK) && !has(LAST_JSON) && !has(REC_DIR + "/" + raw2) && e.text == nil, "the last recording deleted for good: its copies too")
        ok(e.historyOpen(b) == nil, "open"); let raw = h[b]?.raw ?? "?"
        ok(has(REC_DIR + "/" + raw), "its events are on disk"); ok(e.historyDelete([b]) == nil, "deleted")
        ok(!disk().contains(b + ".json") && !has(REC_DIR + "/" + raw) && Macros.exists(h[b]?.macro ?? e.current ?? ""), "row and events are gone, the macro stays")
        e.startHistory(); ok(h[b] == nil, "and do not come back at the next start")
        ok(e.historyApi("POST", "/history/delete-all", [:]).1 == 409 && h.rows.count == 5, "delete all asks for confirm")
        ok(e.historyApi("POST", "/history/delete-all", ["confirm": true]).1 == 200 && h.rows.isEmpty && disk().isEmpty && Macros.exists("named"), "delete all: no row, the saved macros stay")
        print(bad == 0 ? "ALL OK (history)" : "\(bad) FAILED (history)"); exit(bad == 0 ? 0 : 1)
    }
}
