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
//   "ax-focus-end: <app> | <role> | <n>"   the n-th control of a role focused, cursor at its end (v82: refused like /ax/focus)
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

    /// v82: what AXGuard says about this verb in this app, for every old word below
    private static func judge(_ a: NSRunningApplication, _ verb: String, _ bundle: String) -> AXGuard.Press {
        let ae = AXUIElementCreateApplication(a.processIdentifier)
        let titles = AXApi.els(AXApi.get(ae, kAXWindowsAttribute)).map { AXApi.str($0, kAXTitleAttribute) }
        return AXGuard.way(bundle: bundle, name: a.localizedName ?? "", windowTitles: titles, verb: verb)
    }
    /// v82: a refusal, in ax_log.jsonl
    private static func refused(_ a: NSRunningApplication, _ verb: String, _ req: [String: Any], _ why: String) -> String {
        AXApi.log(verb, req, ["ok": false, "error": why, "app": a.localizedName ?? ""])
        return why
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
        switch judge(a, "press", bundle) {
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
    /// n-th control of a role focused, its cursor at the very end, without reading its text (it may hold keys).
    /// v82: refused where /ax/focus refuses it, before the app comes to the front
    static func focusEnd(_ name: String, _ role: String, _ n: Int) -> (Bool, String) {
        guard AXIsProcessTrusted() else { return (false, "Macro Recorder has no Accessibility permission") }
        guard let a = app(name) else { return (false, "not running: " + name) }
        return focusEnd(a, role, n, bundle: a.bundleIdentifier ?? "")
    }
    static func focusEnd(_ a: NSRunningApplication, _ role: String, _ n: Int, bundle: String) -> (Bool, String) {
        let req: [String: Any] = ["app": a.localizedName ?? "", "role": role, "index": n]
        if case .refused(let why) = judge(a, "focus", bundle) { return (false, refused(a, "ax-focus-end", req, why)) }
        let want = "AX" + role.prefix(1).uppercased() + role.dropFirst().lowercased()
        let hits = nodes(a).filter { $0.role.lowercased() == want.lowercased() }
        guard n >= 1, n <= hits.count else { return (false, "no \(role) number \(n) (\(hits.count) found)") }
        let el = hits[n - 1].el
        if AXApi.isSecure(el) { return (false, refused(a, "ax-focus-end", req, AXGuard.PASSWORD_FIELD)) }
        a.activate()
        Thread.sleep(forTimeInterval: 0.3)
        AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        var count: AnyObject?
        AXUIElementCopyAttributeValue(el, kAXNumberOfCharactersAttribute as CFString, &count)
        var range = CFRange(location: (count as? Int) ?? 0, length: 0)
        if let v = AXValueCreate(.cfRange, &range) { AXUIElementSetAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, v) }
        return (true, "focused \(role) \(n) of \(hits.count) in \(a.localizedName ?? ""), cursor at the end")
    }

    // v16 (Marko, 3.11.2026: "clicks inside the prompt box every time the [Claude] app is started ... find this box and
    // click on it"): the centre of the first element whose label (or role) matches, in global points, for a real click
    // v82: AXGuard first. A permission question is pressed through AXApi.question (whole label, no pointer), like ax-press
    enum Click: Equatable { case point(CGPoint), pressed, no(String) }
    static func clickWay(_ name: String, _ label: String) -> Click {
        guard AXIsProcessTrusted() else { return .no("Macro Recorder has no Accessibility permission") }
        guard let a = app(name) else { return .no("not running: " + name) }
        return clickWay(a, label, bundle: a.bundleIdentifier ?? "")
    }
    static func clickWay(_ a: NSRunningApplication, _ label: String, bundle: String) -> Click {
        let req: [String: Any] = ["app": a.localizedName ?? "", "label": label]
        switch judge(a, "press", bundle) {
        case .refused(let why): return .no(refused(a, "AXClick", req, why))
        case .question:
            var o = AXApi.question(AXUIElementCreateApplication(a.processIdentifier), ["label": label])
            o["app"] = a.localizedName ?? ""
            AXApi.log("AXClick", req, o)
            return o["ok"] as? Bool ?? false ? .pressed : .no(o["error"] as? String ?? "not pressed")
        case .plain: break
        }
        let none = Click.no("no element called \"\(label)\" in \(a.localizedName ?? "")")
        let all = nodes(a), want = norm(label)
        let hit = all.first { norm($0.label) == want } ?? all.first { norm(String($0.role.dropFirst(2))) == want }
            ?? all.first { norm($0.label).contains(want) }
        guard let el = hit?.el else { return none }
        if AXApi.isSecure(el) { return .no(refused(a, "AXClick", req, AXGuard.PASSWORD_FIELD)) }
        guard let pv = attr(el, kAXPositionAttribute), let sv = attr(el, kAXSizeAttribute) else { return none }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(pv as! AXValue, .cgPoint, &p); AXValueGetValue(sv as! AXValue, .cgSize, &s)
        guard s.width > 0, s.height > 0 else { return none }
        return .point(CGPoint(x: p.x + s.width / 2, y: p.y + s.height / 2))
    }

    // MenuSelect (v6, 31.10.2026): the app's menu bar through Accessibility, each name matched without case, "…" = "..."
    // v82: here from Engine.swift, refused where /ax/menu refuses it
    static func menuSelect(_ a: NSRunningApplication, _ path: [String], bundle: String) -> (Bool, String) {
        let words = path.joined(separator: " > "), none = (false, "no menu item " + words)
        if case .refused(let why) = judge(a, "menu", bundle) { return (false, refused(a, "MenuSelect", ["app": a.localizedName ?? "", "path": words], why)) }
        func clean(_ s: String) -> String { s.replacingOccurrences(of: "…", with: "...").lowercased().trimmingCharacters(in: .whitespaces) }
        func kids(_ e: AXUIElement) -> [AXUIElement] { (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
        func title(_ e: AXUIElement) -> String { clean((attr(e, kAXTitleAttribute) as? String) ?? "") }
        guard let bar = attr(AXUIElementCreateApplication(a.processIdentifier), kAXMenuBarAttribute) else { return none }
        var level = [bar as! AXUIElement]
        for (n, name) in path.enumerated() {
            // the items of this level: the bar's items, or the items of the open menu under the last item
            let items = level.flatMap { kids($0) }.flatMap { (attr($0, kAXRoleAttribute) as? String) == "AXMenu" ? kids($0) : [$0] }
            guard let hit = items.first(where: { title($0) == clean(name) }) ?? items.first(where: { title($0).hasPrefix(clean(name)) }) else { return none }
            if n == path.count - 1 { return AXUIElementPerformAction(hit, kAXPressAction as CFString) == .success ? (true, "") : none }
            level = [hit]
        }
        return none
    }

    static func quit(_ name: String) -> (Bool, String) {
        guard let a = app(name) else { return (true, "was not running: " + name) }
        let n = a.localizedName ?? name
        return a.terminate() ? (true, "asked \(n) to quit") : (false, "\(n) refused to quit")
    }
}
