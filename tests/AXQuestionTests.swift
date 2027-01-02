// v80: AXApi.question against a real window of another process that looks like a permission question (this file, started again
// with "host"): transparent, off every screen, never in front. No real permission. Run: TESTS=AXQuestionTests sh tests/run_editor_tests.sh
import AppKit
@testable import MacroApp

final class Win: NSWindow {
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
    override var canBecomeKey: Bool { false }
}
final class Host: NSObject {
    var wins: [Win] = []
    @objc func hit(_ b: NSButton) { print("PRESSED \(b.window!.title)/\(b.title)"); fflush(stdout) }
    @objc func chosen(_ m: NSMenuItem) { print("MENU \(m.title)"); fflush(stdout) }
    func add(_ name: String, password: Bool) {
        let w = Win(contentRect: NSRect(x: -30000, y: -30000, width: 400, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        w.title = name; w.alphaValue = 0; w.ignoresMouseEvents = true; w.isReleasedWhenClosed = false
        let t = NSTextField(labelWithString: "Allow “\(name)” to find devices on local networks?"); t.frame = NSRect(x: 10, y: 120, width: 380, height: 40)
        w.contentView!.addSubview(t)
        for (i, l) in ["Don’t Allow", "Allow"].enumerated() {
            let b = NSButton(title: l, target: self, action: #selector(hit(_:))); b.frame = NSRect(x: 10 + i * 190, y: 10, width: 180, height: 30)
            w.contentView!.addSubview(b)
        }
        if password { let s = NSSecureTextField(frame: NSRect(x: 10, y: 60, width: 300, height: 24)); s.setAccessibilityLabel("Secret"); w.contentView!.addSubview(s) }
        w.orderBack(nil); wins.append(w)
    }
}

@main enum AXQuestionTests {
    static var bad = 0
    static func check(_ ok: Bool, _ what: String, _ got: Any = "") { print((ok ? "ok    " : "FAIL  ") + what + (ok ? "" : "  got \(got)")); if !ok { bad += 1 } }

    static func host(_ kind: String) {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let h = Host()
        let bar = NSMenu(), top = NSMenuItem(), sub = NSMenu(title: "Tools")       // v82: for MenuSelect
        bar.addItem(NSMenuItem(title: "Host", action: nil, keyEquivalent: "")); bar.items[0].submenu = NSMenu(title: "Host")
        let go = NSMenuItem(title: "Go…", action: #selector(Host.chosen(_:)), keyEquivalent: ""); go.target = h
        sub.addItem(go); top.title = "Tools"; top.submenu = sub; bar.addItem(top); app.mainMenu = bar
        h.add("One", password: kind == "password"); if kind == "two" { h.add("Two", password: false) }
        DispatchQueue.main.async { print("up"); fflush(stdout) }
        DispatchQueue.global().async { while readLine() != nil {}; exit(0) }      // the test is gone
        withExtendedLifetime(h) { app.run() }
    }
    /// a host of its own for every question; what it says it was pressed on
    static func with(_ kind: String, _ f: (AXUIElement) -> Void) -> String {
        let p = Process(), i = Pipe(), o = Pipe()
        p.executableURL = Bundle.main.executableURL; p.arguments = ["host", kind]; p.standardInput = i; p.standardOutput = o
        try! p.run()
        _ = o.fileHandleForReading.availableData
        let ae = AXUIElementCreateApplication(p.processIdentifier)
        for _ in 0..<50 where AXApi.els(AXApi.get(ae, kAXWindowsAttribute)).count < (kind == "two" ? 2 : 1) { usleep(100_000) }
        f(ae); usleep(300_000)
        i.fileHandleForWriting.closeFile(); p.waitUntilExit()
        return String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func main() {
        let a = CommandLine.arguments
        if a.count == 3, a[1] == "host" { host(a[2]); return }
        guard AXIsProcessTrusted() else { print("FAIL  this terminal has no Accessibility permission"); exit(1) }
        var r: [String: Any] = [:]
        var said = with("one") { r = AXApi.question($0, ["label": "Allow"]) }
        check(r["ok"] as? Bool == true && said == "PRESSED One/Allow", "Allow is pressed, once", (r, said))
        check((r["dialog"] as? String)?.contains("Allow “One” to find devices") == true && r["button"] as? String == "Allow", "the answer carries the text and the button", r)
        said = with("one") { r = AXApi.question($0, ["label": "Don’t Allow"]) }
        check(said == "PRESSED One/Don’t Allow", "Don't Allow is pressed when it is asked for", (r, said))
        said = with("one") { r = AXApi.question($0, ["label": "Allo", "fallback": "ocr"]) }
        check(r["ok"] as? Bool == false && r["needs_input"] == nil && said.isEmpty, "part of a label finds nothing, and no click is offered", (r, said))
        said = with("password") { r = AXApi.question($0, ["label": "Allow"]) }
        check(r["ok"] as? Bool == false && r["code"] as? Int == 403 && (r["error"] as? String)?.contains("password") == true && said.isEmpty, "a password field in it: refused, nothing pressed", (r, said))
        said = with("two") { r = AXApi.question($0, ["label": "Allow"]) }
        check(r["ok"] as? Bool == false && said.isEmpty, "two questions, none named: refused", (r, said))
        said = with("two") { r = AXApi.question($0, ["label": "Allow", "window": "Two"]) }
        check(said == "PRESSED Two/Allow", "two questions, one named: that one", (r, said))
        said = with("two") { r = AXApi.question($0, ["label": "Allow", "ref": "w7/1"]) }
        check(r["ok"] as? Bool == false && said.isEmpty, "a stale ref: refused, not the other question", (r, said))
        // v81: the inbox verb ax-press, the same dialogs; the fake question carries the bundle id by parameter
        let UNC = "com.apple.UserNotificationCenter"
        var p = (false, "")
        func press(_ label: String, _ bundle: String) -> (AXUIElement) -> Void {
            { ae in guard let a = NSRunningApplication(processIdentifier: AXApi.pidOf(ae)) else { p = (false, "no such app"); return }; p = AX.press(a, label, bundle: bundle) }
        }
        said = with("one", press("Allow", UNC))
        check(p.0 && said == "PRESSED One/Allow", "ax-press: Allow in a question is pressed, once", (p, said))
        said = with("one", press("Allo", UNC))
        check(!p.0 && said.isEmpty, "ax-press: part of a label in a question presses nothing", (p, said))
        said = with("password", press("Allow", UNC))
        check(!p.0 && p.1.contains("password") && said.isEmpty, "ax-press: a password field in the question: refused", (p, said))
        said = with("two", press("Allow", UNC))
        check(!p.0 && said.isEmpty, "ax-press: two questions: refused", (p, said))
        said = with("one", press("Allow", "com.apple.SecurityAgent"))
        check(!p.0 && p.1.hasPrefix("refused: ") && said.isEmpty, "ax-press: SecurityAgent: refused, nothing pressed", (p, said))
        said = with("password", press("Secret", "com.example.app"))
        check(!p.0 && p.1 == AXGuard.PASSWORD_FIELD, "ax-press: a password field of an ordinary app: refused", (p, said))
        said = with("one", press("allo", "com.example.app"))
        check(p.0 && said == "PRESSED One/Allow", "ax-press: an ordinary app as before, the start of a label is enough", (p, said))
        // v82: AXClick, ax-focus-end and MenuSelect, the same dialogs. AXClick gives a point to click; nothing is clicked here
        var c = AX.Click.no("")
        func on(_ f: @escaping (NSRunningApplication) -> Void) -> (AXUIElement) -> Void {
            { ae in if let a = NSRunningApplication(processIdentifier: AXApi.pidOf(ae)) { f(a) } else { check(false, "the host is no running app") } }
        }
        func why(_ c: AX.Click) -> String { if case .no(let w) = c { return w }; return "" }
        said = with("one", on { c = AX.clickWay($0, "Allow", bundle: UNC) })
        check(c == .pressed && said == "PRESSED One/Allow", "AXClick: Allow in a question is pressed by accessibility, once", (c, said))
        said = with("one", on { c = AX.clickWay($0, "Allo", bundle: UNC) })
        check(!why(c).isEmpty && said.isEmpty, "AXClick: part of a label in a question: nothing", (c, said))
        said = with("password", on { c = AX.clickWay($0, "Allow", bundle: UNC) })
        check(why(c).contains("password") && said.isEmpty, "AXClick: a password field in the question: refused", (c, said))
        said = with("one", on { c = AX.clickWay($0, "Allow", bundle: "com.apple.SecurityAgent") })
        check(why(c).hasPrefix("refused: ") && said.isEmpty, "AXClick: SecurityAgent: refused, no point to click", (c, said))
        said = with("password", on { c = AX.clickWay($0, "Secret", bundle: "com.example.app") })
        check(why(c) == AXGuard.PASSWORD_FIELD, "AXClick: a password field of an ordinary app: refused", c)
        said = with("one", on { c = AX.clickWay($0, "allow", bundle: "com.example.app") })
        if case .point = c { check(said.isEmpty, "AXClick: an ordinary app as before, a point", said) } else { check(false, "AXClick: an ordinary app as before, a point", c) }

        said = with("password", on { p = AX.focusEnd($0, "textfield", 1, bundle: "com.example.app") })
        check(!p.0 && p.1 == AXGuard.PASSWORD_FIELD, "ax-focus-end: a password field: refused", p)
        for b in [UNC, "com.apple.SecurityAgent"] {
            said = with("one", on { p = AX.focusEnd($0, "button", 1, bundle: b) })
            check(!p.0 && p.1.hasPrefix("refused: "), "ax-focus-end: \(b): refused", p)
            said = with("one", on { p = AX.menuSelect($0, ["Tools", "Go..."], bundle: b) })
            check(!p.0 && p.1.hasPrefix("refused: ") && said.isEmpty, "MenuSelect: \(b): refused, nothing pressed", (p, said))
        }
        said = with("one", on { p = AX.menuSelect($0, ["Tools", "Go..."], bundle: "com.example.app") })
        check(p.0 && said == "MENU Go…", "MenuSelect: an ordinary app as before, … is ...", (p, said))
        said = with("one", on { p = AX.menuSelect($0, ["Tools", "Nothing"], bundle: "com.example.app") })
        check(!p.0 && p.1 == "no menu item Tools > Nothing" && said.isEmpty, "MenuSelect: no such item, the same words as before", (p, said))
        print(bad == 0 ? "ALL PASS" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
    }
}
