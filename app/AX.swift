import AppKit
import ApplicationServices

// v9 (Marko, 2.11.2026: "Please build a Python API for every Star app so it's possible to control it remotely
// effortlessly ... instead of building 40 startups APIs, we need to have one common"): Macro Recorder holds the
// Accessibility permission, so the common Star API (STAR_API) asks it, through the inbox, to read an app's window and
// press its buttons by name. Every control of every Mantra app is an AX button (MANTRA_MANIFEST), so this reaches all.
//   "ax-read: <app>"            the app's windows: every button, check box, text and field, as JSON lines
//   "ax-press: <app> | <label>" presses the first control whose title, description or value is <label> (exact, then
//                               starting with it, then containing it; case and spaces ignored)
//                               v81: refused where /ax refuses it (AXGuard.swift), before anything is pressed
//   "ax-quit: <app>"            asks the app to quit, as ⌘Q would
enum AX {
    struct Node { let role: String; let label: String; let el: AXUIElement; let window: String }

    static func app(_ name: String) -> NSRunningApplication? {
        let n = norm(name)
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited }
        return apps.first { norm($0.localizedName ?? "") == n }
            ?? apps.first { norm($0.localizedName ?? "").hasPrefix(n) }
            ?? apps.first { norm($0.localizedName ?? "").contains(n) }
            ?? apps.first { norm($0.bundleURL?.deletingPathExtension().lastPathComponent ?? "").contains(n) }
    }

    static func norm(_ s: String) -> String {
        s.lowercased().filter { !$0.isWhitespace }
    }

    private static func attr(_ e: AXUIElement, _ a: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
    }
    private static func str(_ e: AXUIElement, _ a: String) -> String {
        if let s = attr(e, a) as? String { return s }
        if let n = attr(e, a) as? NSNumber { return n.stringValue }
        return ""
    }

    static let wanted: Set<String> = ["AXButton", "AXCheckBox", "AXRadioButton", "AXMenuButton", "AXPopUpButton",
                                      "AXStaticText", "AXTextField", "AXTextArea", "AXSlider", "AXLink", "AXTab"]

    static func nodes(_ app: NSRunningApplication) -> [Node] {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        var out: [Node] = []
        let windows = (attr(root, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        for w in windows {
            let wt = str(w, kAXTitleAttribute)
            var stack: [(AXUIElement, Int)] = [(w, 0)]
            var seen = 0
            while let (e, d) = stack.popLast(), seen < 4000 {
                seen += 1
                let role = str(e, kAXRoleAttribute)
                if wanted.contains(role) {
                    let label = [str(e, kAXTitleAttribute), str(e, kAXDescriptionAttribute), str(e, kAXValueAttribute), str(e, kAXHelpAttribute)]
                        .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
                    if !label.isEmpty || role != "AXStaticText" { out.append(Node(role: role, label: label, el: e, window: wt)) }
                }
                if d < 40, let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] {
                    for k in kids.reversed() { stack.append((k, d + 1)) }
                }
            }
        }
        return out
    }

    static func read(_ name: String) -> (Bool, String) {
        guard AXIsProcessTrusted() else { return (false, "Macro Recorder has no Accessibility permission") }
        guard let a = app(name) else { return (false, "not running: " + name) }
        let lines = nodes(a).map { n -> String in
            let o: [String: String] = ["role": String(n.role.dropFirst(2)).lowercased(), "label": n.label, "window": n.window]
            let d = (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])) ?? Data()
            return String(data: d, encoding: .utf8) ?? ""
        }
        return (true, ([#"{"app":"\#(a.localizedName ?? name)"}"#] + lines).joined(separator: "\n"))
    }

    static func press(_ name: String, _ label: String) -> (Bool, String) {
        guard AXIsProcessTrusted() else { return (false, "Macro Recorder has no Accessibility permission") }
        guard let a = app(name) else { return (false, "not running: " + name) }
        return press(a, label, bundle: a.bundleIdentifier ?? "")
    }

    /// v81: the rules of /ax (AXGuard.swift) first; a permission question goes through AXApi.question, whole label only.
    /// What is refused, and every question, is in ax_log.jsonl. `bundle` is a parameter for the test's fake question.
    static func press(_ a: NSRunningApplication, _ label: String, bundle: String) -> (Bool, String) {
        let name = a.localizedName ?? "", ae = AXUIElementCreateApplication(a.processIdentifier)
        func said(_ o: [String: Any]) -> (Bool, String) {
            var o = o; o["app"] = name
            AXApi.log("ax-press", ["app": name, "label": label], o)
            let ok = o["ok"] as? Bool ?? false
            return (ok, ok ? "pressed \(o["button"] as? String ?? label) (Button) in \(name)" : o["error"] as? String ?? "not pressed")
        }
        let titles = AXApi.els(AXApi.get(ae, kAXWindowsAttribute)).map { AXApi.str($0, kAXTitleAttribute) }
        switch AXGuard.pressWay(bundle: bundle, name: name, windowTitles: titles) {
        case .refused(let why): return said(["ok": false, "error": why])
        case .question: return said(AXApi.question(ae, ["label": label]))
        case .plain: break
        }
        let want = norm(label)
        let all = nodes(a).filter { $0.role != "AXStaticText" }
        let hit = all.first { norm($0.label) == want } ?? all.first { norm($0.label).hasPrefix(want) }
            ?? all.first { norm($0.label).contains(want) }
        guard let h = hit else { return (false, "no control called \"\(label)\" in \(name)") }
        if AXApi.isSecure(h.el) { return said(["ok": false, "error": AXGuard.PASSWORD_FIELD]) }
        let r = AXUIElementPerformAction(h.el, kAXPressAction as CFString)
        return r == .success ? (true, "pressed \(h.label) (\(h.role.dropFirst(2))) in \(name)")
                             : (false, "\(h.label) did not take the press (AX error \(r.rawValue))")
    }

    /// v12 (Marko, 2.11.2026: "writes everything, and just waits for me to paste the key"): the app to the front, the
    /// n-th control of a role focused, its cursor at the very end, without reading its text (it may hold keys)
    static func focusEnd(_ name: String, _ role: String, _ n: Int) -> (Bool, String) {
        guard AXIsProcessTrusted() else { return (false, "Macro Recorder has no Accessibility permission") }
        guard let a = app(name) else { return (false, "not running: " + name) }
        let want = "AX" + role.prefix(1).uppercased() + role.dropFirst().lowercased()
        let hits = nodes(a).filter { $0.role.lowercased() == want.lowercased() }
        guard n >= 1, n <= hits.count else { return (false, "no \(role) number \(n) (\(hits.count) found)") }
        let el = hits[n - 1].el
        a.activate()
        Thread.sleep(forTimeInterval: 0.3)
        AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        var count: AnyObject?
        AXUIElementCopyAttributeValue(el, kAXNumberOfCharactersAttribute as CFString, &count)
        var range = CFRange(location: (count as? Int) ?? 0, length: 0)
        if let v = AXValueCreate(.cfRange, &range) { AXUIElementSetAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, v) }
        return (true, "focused \(role) \(n) of \(hits.count) in \(a.localizedName ?? name), cursor at the end")
    }

    // v16 (Marko, 3.11.2026: "clicks inside the prompt box every time the [Claude] app is started ... find this box and
    // click on it"): the centre of the first element whose label (or role) matches, in global points, for a real click
    static func center(_ name: String, _ label: String) -> CGPoint? {
        guard AXIsProcessTrusted(), let a = app(name) else { return nil }
        let all = nodes(a), want = norm(label)
        let hit = all.first { norm($0.label) == want } ?? all.first { norm(String($0.role.dropFirst(2))) == want }
            ?? all.first { norm($0.label).contains(want) }
        guard let el = hit?.el, let pv = attr(el, kAXPositionAttribute), let sv = attr(el, kAXSizeAttribute) else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(pv as! AXValue, .cgPoint, &p); AXValueGetValue(sv as! AXValue, .cgSize, &s)
        guard s.width > 0, s.height > 0 else { return nil }
        return CGPoint(x: p.x + s.width / 2, y: p.y + s.height / 2)
    }

    static func quit(_ name: String) -> (Bool, String) {
        guard let a = app(name) else { return (true, "was not running: " + name) }
        let n = a.localizedName ?? name
        return a.terminate() ? (true, "asked \(n) to quit") : (false, "\(n) refused to quit")
    }
}
