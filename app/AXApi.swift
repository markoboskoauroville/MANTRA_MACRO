// AXApi.swift: v51 (13.12.2026), the accessibility-first layer. Marko, 13.12.2026: "Please update, upgrade my macro
// recorder to use accessibility as much as possible. Instead of clicking on the windows and doing it in a primitive way, it
// uses accessibility to do its tasks. Especially through API calls, you should be able to control any app through macro
// recorder accessibility feature."
//
// Every app is driven by its Accessibility tree, by API: HTTP 127.0.0.1:8829/ax/<verb> (JSON in, JSON out, loopback only),
// the `macro ax-*` verbs (tools/macro -> tools/macro_ax.py) and the script commands AXPress, AXSetValue, AXGetValue, AXMenu,
// AXWait, AXType. Full reference: docs/AX_API.md. AX.swift (v10-v16: ax-read, ax-press, ax-focus-end, AXClick) stays as it is.
//
// The route of every action, in this order, and the answer says which one was used ("route"):
//   1. "ax"              the element's own AX action or attribute (no pointer, no keys, no focus change)
//   2. "ax-frame-click"  a real click at the centre of the element's own AX frame (computed now, never remembered), only when
//                        the element is on screen and not covered by another app; the pointer goes back
//   3. "ocr"             the label read on the app's window (Apple Vision) and clicked, only when AX cannot find the element
// Routes 2 and 3 (and "keys" for ax/type) run only when the caller asks with "fallback": "click" | "ocr" | "keys"; without it
// the answer is {"ok": false, "needs_input": true}: the client then takes the guard (Dispatcher keyboard lease, Marko first,
// idle wait) and asks again with the fallback. Real clicks and keys go through Engine.runScript, so the input lock, PAUSE and
// MACRO_MARK hold exactly as for any macro.
//
// Refused always: the WhatsApp app (WhatsApp is Firefox only), password fields (AXSecureTextField: never read, set, focused
// or pressed), and every write into security dialogs (AXGuard.swift: SecurityAgent, coreautha, universalAccessAuthWarn,
// CoreServicesUIAgent, password managers, System Settings on Privacy/Security/Passwords/Users/Login). v80: in a permission
// question of macOS (UserNotificationCenter) a button may be pressed, when the dialog has no password field; see question().
// While Macro Recorder is PAUSED every write is refused; reads still answer.
import AppKit
import ApplicationServices

final class AXObsBox {
    var events: [[String: Any]] = []
    let lock = NSLock()
    let start = Date()
    let appEl: AXUIElement
    init(_ appEl: AXUIElement) { self.appEl = appEl }
}

enum AXApi {
    static let VERBS: [String] = ["apps", "windows", "tree", "find", "attr", "act", "press", "set", "focus", "menu", "window",
                                  "wait", "type", "focused", "at", "observe"]
    static let WRITES: Set<String> = ["act", "press", "set", "focus", "menu", "window", "type"]

    // MARK: low level

    static func get(_ e: AXUIElement, _ n: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
    }
    static func el(_ v: AnyObject?) -> AXUIElement? {
        guard let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    static func els(_ v: AnyObject?) -> [AXUIElement] {
        guard let a = v as? [AnyObject] else { return [] }
        return a.compactMap { el($0) }
    }
    static func kids(_ e: AXUIElement) -> [AXUIElement] { els(get(e, kAXChildrenAttribute)) }
    static func str(_ e: AXUIElement, _ n: String) -> String {
        guard let v = get(e, n) else { return "" }
        if let s = v as? String { return s }
        if let a = v as? NSAttributedString { return a.string }
        if let x = v as? NSNumber { return x.stringValue }
        if let u = v as? URL { return u.absoluteString }
        return ""
    }
    static func bool(_ e: AXUIElement, _ n: String) -> Bool? { (get(e, n) as? NSNumber)?.boolValue }
    static func attrNames(_ e: AXUIElement) -> [String] {
        var n: CFArray?
        guard AXUIElementCopyAttributeNames(e, &n) == .success, let a = n as? [String] else { return [] }
        return a
    }
    static func paramNames(_ e: AXUIElement) -> [String] {
        var n: CFArray?
        guard AXUIElementCopyParameterizedAttributeNames(e, &n) == .success, let a = n as? [String] else { return [] }
        return a
    }
    static func actionNames(_ e: AXUIElement) -> [String] {
        var n: CFArray?
        guard AXUIElementCopyActionNames(e, &n) == .success, let a = n as? [String] else { return [] }
        return a
    }
    static func settable(_ e: AXUIElement, _ n: String) -> Bool {
        var b: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(e, n as CFString, &b) == .success && b.boolValue
    }
    static func childCount(_ e: AXUIElement) -> Int {
        var c: CFIndex = 0
        return AXUIElementGetAttributeValueCount(e, kAXChildrenAttribute as CFString, &c) == .success ? Int(c) : 0
    }
    static func frame(_ e: AXUIElement) -> CGRect? {
        guard let pv = get(e, kAXPositionAttribute), let sv = get(e, kAXSizeAttribute),
              CFGetTypeID(pv) == AXValueGetTypeID(), CFGetTypeID(sv) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(pv as! AXValue, .cgPoint, &p); AXValueGetValue(sv as! AXValue, .cgSize, &s)
        // v57: an app may report an infinite frame (a row not laid out yet); that is no frame, and Int() of it would trap
        guard p.x.isFinite, p.y.isFinite, s.width.isFinite, s.height.isFinite else { return nil }
        return CGRect(origin: p, size: s)
    }
    static func rectJSON(_ r: CGRect) -> [String: Any] {
        ["x": Double(r.minX.rounded()), "y": Double(r.minY.rounded()), "w": Double(r.width.rounded()), "h": Double(r.height.rounded())]
    }
    static func pidOf(_ e: AXUIElement) -> pid_t { var p: pid_t = 0; AXUIElementGetPid(e, &p); return p }
    /// v51: while the spotlight is on (a guarded run), its hole glides to the element before anything is done to it
    static func spot(_ e: AXUIElement) { if Spotlight.shared.follows, let f = frame(e) { Spotlight.shared.focusSync(f) } }

    /// any AX value as JSON
    static func jsonValue(_ v: AnyObject?, _ depth: Int = 0) -> Any {
        guard let v else { return NSNull() }
        let t = CFGetTypeID(v)
        if t == CFBooleanGetTypeID() { return (v as! NSNumber).boolValue }
        if let s = v as? String { return s.count > 4000 ? String(s.prefix(4000)) + "…" : s }
        if let a = v as? NSAttributedString { return a.string }
        if let n = v as? NSNumber { return n }
        if let u = v as? URL { return u.absoluteString }
        if t == AXValueGetTypeID() {
            let av = v as! AXValue
            switch AXValueGetType(av) {
            case .cgPoint: var p = CGPoint.zero; AXValueGetValue(av, .cgPoint, &p); return ["x": Double(p.x), "y": Double(p.y)]
            case .cgSize: var s = CGSize.zero; AXValueGetValue(av, .cgSize, &s); return ["w": Double(s.width), "h": Double(s.height)]
            case .cgRect: var r = CGRect.zero; AXValueGetValue(av, .cgRect, &r); return rectJSON(r)
            case .cfRange: var r = CFRange(); AXValueGetValue(av, .cfRange, &r); return ["location": r.location, "length": r.length]
            default: return "AXValue"
            }
        }
        if t == AXUIElementGetTypeID() { return brief(v as! AXUIElement) }
        if let arr = v as? [AnyObject] {
            if depth > 0 { return ["count": arr.count] }
            return arr.prefix(60).map { jsonValue($0, depth + 1) }
        }
        return String(describing: v)
    }

    static func isSecure(_ e: AXUIElement) -> Bool {
        str(e, kAXRoleAttribute) == "AXSecureTextField" || str(e, kAXSubroleAttribute) == "AXSecureTextField"
    }

    /// a few words about an element (for values that are elements, and for observe)
    static func brief(_ e: AXUIElement) -> [String: Any] {
        var o: [String: Any] = ["role": str(e, kAXRoleAttribute)]
        for (k, a) in [("title", kAXTitleAttribute), ("description", kAXDescriptionAttribute), ("identifier", "AXIdentifier")] {
            let s = str(e, a); if !s.isEmpty { o[k] = s }
        }
        return o
    }

    /// everything a caller needs to know about one element; secure fields never show a value
    static func describe(_ e: AXUIElement, ref: String?) -> [String: Any] {
        var o: [String: Any] = [:]
        if let r = ref { o["ref"] = r }
        o["role"] = str(e, kAXRoleAttribute)
        for (k, a) in [("subrole", kAXSubroleAttribute), ("title", kAXTitleAttribute), ("description", kAXDescriptionAttribute),
                       ("identifier", "AXIdentifier"), ("help", kAXHelpAttribute), ("placeholder", "AXPlaceholderValue"),
                       ("roleDescription", kAXRoleDescriptionAttribute)] {
            let s = str(e, a); if !s.isEmpty { o[k] = s }
        }
        if isSecure(e) { o["secure"] = true }
        else if let v = get(e, kAXValueAttribute) {
            let j = jsonValue(v, 1)
            if let s = j as? String { if !s.isEmpty { o["value"] = s.count > 300 ? String(s.prefix(300)) + "…" : s } }
            else if !(j is NSNull) && !(j is [String: Any] && (j as! [String: Any])["count"] != nil) { o["value"] = j }
        }
        if let b = bool(e, kAXEnabledAttribute) { o["enabled"] = b }
        if let b = bool(e, kAXFocusedAttribute), b { o["focused"] = true }
        if let b = bool(e, kAXSelectedAttribute), b { o["selected"] = true }
        if let f = frame(e) { o["frame"] = rectJSON(f) }
        let acts = actionNames(e); if !acts.isEmpty { o["actions"] = acts }
        let n = childCount(e); if n > 0 { o["children_count"] = n }
        return o
    }

    // MARK: apps

    static func app(_ name: String) -> NSRunningApplication? {
        let t = name.trimmingCharacters(in: .whitespaces)
        let low = t.lowercased()
        if t.isEmpty || low == "front" || low == "frontmost" { return NSWorkspace.shared.frontmostApplication }
        if low.hasPrefix("pid:"), let p = Int32(t.dropFirst(4).trimmingCharacters(in: .whitespaces)) { return NSRunningApplication(processIdentifier: p) }
        if t.contains("."), let a = NSRunningApplication.runningApplications(withBundleIdentifier: t).first { return a }
        if let a = AX.app(t) { return a }
        let n = AX.norm(t)       // agents and background owners (Control Center, SystemUIServer, ...)
        return NSWorkspace.shared.runningApplications.first { AX.norm($0.localizedName ?? "") == n }
    }
    static func isWhatsApp(_ a: NSRunningApplication) -> Bool {
        let b = (a.bundleIdentifier ?? "").lowercased(), n = (a.localizedName ?? "").lowercased()
        return b.contains("whatsapp") || n.contains("whatsapp")
    }
    /// a write that must never happen here: the reason, else nil (the rules: AXGuard.swift)
    static func refuseWrite(_ a: NSRunningApplication, _ ae: AXUIElement, _ verb: String, _ j: [String: Any]) -> String? {
        AXGuard.refuseApp(bundle: a.bundleIdentifier ?? "", name: a.localizedName ?? "",
                          windowTitles: els(get(ae, kAXWindowsAttribute)).map { str($0, kAXTitleAttribute) },
                          verb: verb, action: normAction(j["action"] as? String ?? "AXPress"))
    }
    static func apps(_ j: [String: Any]) -> [String: Any] {
        let all = j["all"] as? Bool ?? false
        let list = NSWorkspace.shared.runningApplications.filter { all || $0.activationPolicy == .regular }.map { a -> [String: Any] in
            var o: [String: Any] = ["name": a.localizedName ?? "", "pid": Int(a.processIdentifier), "bundle": a.bundleIdentifier ?? "",
                                    "front": a.isActive, "hidden": a.isHidden]
            if isWhatsApp(a) { o["refused"] = "WhatsApp is Firefox only" }
            return o
        }
        return ["ok": true, "apps": list, "count": list.count]
    }

    // MARK: references: "w0/3/1" = window 0, its child 3, that one's child 1. Roots: wN (AXWindows), m (AXMenuBar),
    // x (AXExtrasMenuBar, the app's status items), cN (the app's own children), f (the focused window), app (the app).

    static func rootFor(_ ae: AXUIElement, _ seg: String) -> AXUIElement? {
        switch seg {
        case "app": return ae
        case "m": return el(get(ae, kAXMenuBarAttribute))
        case "x": return el(get(ae, "AXExtrasMenuBar"))
        case "f": return el(get(ae, kAXFocusedWindowAttribute)) ?? el(get(ae, kAXMainWindowAttribute))
        default:
            if seg.hasPrefix("w"), let i = Int(seg.dropFirst()) { let w = els(get(ae, kAXWindowsAttribute)); return i >= 0 && i < w.count ? w[i] : nil }
            if seg.hasPrefix("c"), let i = Int(seg.dropFirst()) { let k = kids(ae); return i >= 0 && i < k.count ? k[i] : nil }
            return nil
        }
    }
    static func resolve(_ ae: AXUIElement, _ ref: String) -> AXUIElement? {
        let segs = ref.split(separator: "/").map(String.init)
        guard let first = segs.first, var cur = rootFor(ae, first) else { return nil }
        for s in segs.dropFirst() {
            guard let i = Int(s) else { return nil }
            let k = kids(cur)
            guard i >= 0 && i < k.count else { return nil }
            cur = k[i]
        }
        return cur
    }
    /// the reference of any element of the app, found by climbing its parents
    static func refFor(_ e: AXUIElement, _ ae: AXUIElement) -> String? {
        var chain: [AXUIElement] = [e]
        var cur = e
        for _ in 0..<80 {
            guard let p = el(get(cur, kAXParentAttribute)) else { break }
            if str(p, kAXRoleAttribute) == "AXApplication" { break }
            chain.append(p); cur = p
        }
        let top = chain[chain.count - 1]
        var segs: [String] = []
        if let i = els(get(ae, kAXWindowsAttribute)).firstIndex(where: { CFEqual($0, top) }) { segs.append("w\(i)") }
        else if let m = el(get(ae, kAXMenuBarAttribute)), CFEqual(m, top) { segs.append("m") }
        else if let x = el(get(ae, "AXExtrasMenuBar")), CFEqual(x, top) { segs.append("x") }
        else if let i = kids(ae).firstIndex(where: { CFEqual($0, top) }) { segs.append("c\(i)") }
        else { return nil }
        if chain.count >= 2 {
            for k in stride(from: chain.count - 2, through: 0, by: -1) {
                guard let i = kids(chain[k + 1]).firstIndex(where: { CFEqual($0, chain[k]) }) else { return nil }
                segs.append(String(i))
            }
        }
        return segs.joined(separator: "/")
    }

    // MARK: queries

    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "…", with: "...").lowercased()
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }
    /// "role=button&title=Save&index=2" (also ";"), "#identifier", "ref:w0/1/2", or a plain label
    static func parseQuery(_ s: String) -> [String: Any] {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return [:] }
        if t.hasPrefix("ref:") { return ["ref": String(t.dropFirst(4))] }
        if t.hasPrefix("#") && !t.contains(" ") { return ["identifier": String(t.dropFirst()), "exact": true] }
        let keys: Set<String> = ["role", "subrole", "title", "label", "identifier", "id", "value", "description", "help", "index",
                                 "exact", "window", "enabled", "ref", "menus"]
        let pairs = t.components(separatedBy: CharacterSet(charactersIn: "&;")).map { $0.trimmingCharacters(in: .whitespaces) }
        var o: [String: Any] = [:]
        for p in pairs {
            guard let eq = p.firstIndex(of: "=") else { return ["label": t] }
            let k = p[..<eq].trimmingCharacters(in: .whitespaces).lowercased(), v = p[p.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard keys.contains(k) else { return ["label": t] }
            switch k {
            case "index": o["index"] = Int(v) ?? 1
            case "exact", "enabled", "menus": o[k] = ["1", "true", "yes"].contains(v.lowercased())
            case "id": o["identifier"] = v
            case "window": if let n = Int(v) { o["window"] = n } else { o["window"] = v }
            default: o[k] = v
            }
        }
        return o
    }
    /// the query fields of a request, with "q" (the short form above) merged under the explicit fields
    static func queryOf(_ j: [String: Any]) -> [String: Any] {
        var q = (j["q"] as? String).map(parseQuery) ?? [:]
        for (k, v) in j where k != "q" { q[k] = v }
        if let id = q["id"] as? String, q["identifier"] == nil { q["identifier"] = id }
        return q
    }
    static let QUERY_KEYS = ["role", "subrole", "title", "label", "identifier", "value", "description", "help"]
    static func hasQuery(_ q: [String: Any]) -> Bool { QUERY_KEYS.contains { (q[$0] as? String).map { !$0.isEmpty } ?? false } }

    /// 0 = exact, 1 = starts with, 2 = contains; nil = no match
    static func grade(_ have: String, _ want: String, exact: Bool) -> Int? {
        let h = clean(have), w = clean(want)
        if h.isEmpty { return nil }
        if h == w { return 0 }
        if exact { return nil }
        if h.hasPrefix(w) { return 1 }
        return h.contains(w) ? 2 : nil
    }
    static func roleIs(_ have: String, _ want: String) -> Bool {
        let h = have.lowercased(), w = want.lowercased()
        return h == w || h == "ax" + w || h.dropFirst(2) == w.replacingOccurrences(of: " ", with: "")
    }
    /// how well an element matches the query (lower is better), nil when it does not
    static func match(_ e: AXUIElement, _ q: [String: Any]) -> Int? {
        let exact = q["exact"] as? Bool ?? false
        var worst = 0
        if let r = q["role"] as? String, !r.isEmpty, !roleIs(str(e, kAXRoleAttribute), r) { return nil }
        if let r = q["subrole"] as? String, !r.isEmpty, !roleIs(str(e, kAXSubroleAttribute), r) { return nil }
        if let en = q["enabled"] as? Bool, (bool(e, kAXEnabledAttribute) ?? true) != en { return nil }
        for (k, a) in [("title", kAXTitleAttribute), ("identifier", "AXIdentifier"), ("description", kAXDescriptionAttribute), ("help", kAXHelpAttribute)] {
            if let w = q[k] as? String, !w.isEmpty {
                guard let g = grade(str(e, a), w, exact: exact) else { return nil }
                worst = max(worst, g)
            }
        }
        if let w = q["value"] as? String, !w.isEmpty {
            if isSecure(e) { return nil }
            guard let g = grade(str(e, kAXValueAttribute), w, exact: exact) else { return nil }
            worst = max(worst, g)
        }
        if let w = q["label"] as? String, !w.isEmpty {
            var texts = [str(e, kAXTitleAttribute), str(e, kAXDescriptionAttribute), str(e, "AXIdentifier"), str(e, kAXHelpAttribute),
                         str(e, "AXPlaceholderValue")]
            if !isSecure(e) { texts.append(str(e, kAXValueAttribute)) }
            // a web or SwiftUI button often carries its words in a static text child
            if texts.allSatisfy({ $0.isEmpty }) && str(e, kAXRoleAttribute) != "AXStaticText" {
                for k in kids(e).prefix(4) where str(k, kAXRoleAttribute) == "AXStaticText" { texts.append(str(k, kAXValueAttribute)) }
            }
            guard let g = texts.compactMap({ grade($0, w, exact: exact) }).min() else { return nil }
            worst = max(worst, g)
        }
        return worst
    }

    /// where a search starts: one window, a referenced element, or every window (and the menus when asked)
    static func scopes(_ ae: AXUIElement, _ q: [String: Any]) -> [(AXUIElement, String)] {
        if let within = q["within"] as? String, let e = resolve(ae, within) { return [(e, within)] }
        if let w = q["window"] { if let (e, r) = window(ae, w) { return [(e, r)] }; return [] }
        var out: [(AXUIElement, String)] = els(get(ae, kAXWindowsAttribute)).enumerated().map { ($0.element, "w\($0.offset)") }
        if q["menus"] as? Bool ?? false {
            if let m = rootFor(ae, "m") { out.append((m, "m")) }
            if let x = rootFor(ae, "x") { out.append((x, "x")) }
        }
        if out.isEmpty {     // apps without windows (menu-bar apps): their own children
            out = kids(ae).enumerated().map { ($0.element, "c\($0.offset)") }
        }
        return out
    }

    struct Found { let el: AXUIElement; let ref: String; let grade: Int }
    /// depth-first, in screen-reader order, bounded by depth, node budget and time
    static func search(_ ae: AXUIElement, _ q: [String: Any], limit: Int) -> (hits: [Found], visited: Int) {
        let maxDepth = min(q["depth"] as? Int ?? 40, 80)
        let budget = min(q["max_nodes"] as? Int ?? 20000, 60000)
        let deadline = Date().addingTimeInterval(min(q["search_seconds"] as? Double ?? 8, 30))
        var hits: [Found] = [], visited = 0
        for (root, rref) in scopes(ae, q) {
            var stack: [(AXUIElement, String, Int)] = [(root, rref, 0)]
            while let (e, ref, d) = stack.popLast() {
                visited += 1
                if visited > budget || Date() > deadline { return (hits, visited) }
                if let g = match(e, q) { hits.append(Found(el: e, ref: ref, grade: g)); if hits.count >= limit * 4 && g == 0 { return (hits, visited) } }
                if d < maxDepth {
                    let k = kids(e)
                    for i in stride(from: k.count - 1, through: 0, by: -1) { stack.append((k[i], ref + "/\(i)", d + 1)) }
                }
            }
        }
        return (hits, visited)
    }
    static func ranked(_ hits: [Found]) -> [Found] {
        hits.enumerated().sorted { $0.element.grade != $1.element.grade ? $0.element.grade < $1.element.grade : $0.offset < $1.offset }.map { $0.element }
    }

    /// the one element a request means: ref (checked), focused, or the index-th match of the query
    static func target(_ j: [String: Any], _ ae: AXUIElement) -> (el: AXUIElement?, ref: String, error: String) {
        let q = queryOf(j)
        if let ref = q["ref"] as? String, !ref.isEmpty {
            if let e = resolve(ae, ref), match(e, q) != nil { return (e, ref, "") }
            if !hasQuery(q) { return (nil, ref, "stale ref \(ref): nothing there now (find it again)") }
            var q2 = q; q2["ref"] = nil
            let r = target(q2, ae)
            return (r.el, r.ref, r.error.isEmpty ? "" : "stale ref \(ref), and " + r.error)
        }
        if q["focused"] as? Bool ?? false {
            guard let e = el(get(ae, kAXFocusedUIElementAttribute)) else { return (nil, "", "nothing is focused in this app") }
            return (e, refFor(e, ae) ?? "", "")
        }
        guard hasQuery(q) else { return (nil, "", "say which element: ref, focused, or role/title/label/identifier/value") }
        let idx = max(1, q["index"] as? Int ?? 1)
        let hits = ranked(search(ae, q, limit: idx).hits)
        guard idx <= hits.count else { return (nil, "", "no element matches \(describeQuery(q))" + (hits.isEmpty ? "" : " number \(idx) (\(hits.count) found)")) }
        return (hits[idx - 1].el, hits[idx - 1].ref, "")
    }
    static func describeQuery(_ q: [String: Any]) -> String {
        (QUERY_KEYS + ["index"]).compactMap { k in q[k].map { "\(k)=\($0)" } }.joined(separator: " ")
    }

    // MARK: windows

    static func window(_ ae: AXUIElement, _ w: Any?) -> (AXUIElement, String)? {
        let all = els(get(ae, kAXWindowsAttribute))
        if let i = (w as? NSNumber)?.intValue ?? (w as? String).flatMap({ Int($0) }) { return i >= 0 && i < all.count ? (all[i], "w\(i)") : nil }
        if let t = w as? String, !t.isEmpty {
            let c = clean(t)
            if let i = all.firstIndex(where: { clean(str($0, kAXTitleAttribute)) == c }) ?? all.firstIndex(where: { clean(str($0, kAXTitleAttribute)).contains(c) }) {
                return (all[i], "w\(i)")
            }
            return nil
        }
        for a in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if let f = el(get(ae, a)), let i = all.firstIndex(where: { CFEqual($0, f) }) { return (f, "w\(i)") }
        }
        // v73: ourselves: while a macro runs our lock bar and the spotlight stand before the window he means
        if pidOf(ae) == getpid(), let i = all.firstIndex(where: { str($0, kAXSubroleAttribute) == kAXStandardWindowSubrole }) { return (all[i], "w\(i)") }
        return all.first.map { ($0, "w0") }
    }
    static func windowInfo(_ w: AXUIElement, _ ref: String) -> [String: Any] {
        var o: [String: Any] = ["ref": ref, "index": Int(ref.dropFirst()) ?? 0, "title": str(w, kAXTitleAttribute),
                                "role": str(w, kAXRoleAttribute), "subrole": str(w, kAXSubroleAttribute)]
        if let f = frame(w) { o["frame"] = rectJSON(f) }
        for (k, a) in [("minimized", kAXMinimizedAttribute), ("main", kAXMainAttribute), ("focused", kAXFocusedAttribute), ("fullscreen", "AXFullScreen"), ("modal", kAXModalAttribute)] {
            if let b = bool(w, a) { o[k] = b }
        }
        let d = str(w, kAXDocumentAttribute); if !d.isEmpty { o["document"] = d }
        return o
    }
    static func windows(_ ae: AXUIElement) -> [String: Any] {
        let list = els(get(ae, kAXWindowsAttribute)).enumerated().map { windowInfo($0.element, "w\($0.offset)") }
        return ["ok": true, "windows": list, "count": list.count]
    }

    // MARK: tree, find, attr

    static func node(_ e: AXUIElement, _ ref: String, _ depth: Int, _ maxDepth: Int, _ budget: inout Int, _ flat: inout [[String: Any]]?, _ deadline: Date) -> [String: Any] {
        budget -= 1
        var o = describe(e, ref: ref)
        let k = kids(e)
        if flat != nil { o["depth"] = depth; flat!.append(o) }
        if k.isEmpty { return o }
        if depth >= maxDepth || budget <= 0 || Date() > deadline { o["more"] = k.count; if flat != nil { flat![flat!.count - 1]["more"] = k.count }; return o }
        var ch: [[String: Any]] = []
        for (i, c) in k.enumerated() {
            if budget <= 0 || Date() > deadline { o["more"] = k.count - i; break }
            ch.append(node(c, ref + "/\(i)", depth + 1, maxDepth, &budget, &flat, deadline))
        }
        if flat == nil { o["children"] = ch }
        return o
    }
    static func tree(_ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        let maxDepth = min(j["depth"] as? Int ?? 6, 60)
        var budget = min(j["max"] as? Int ?? 800, 10000)
        let deadline = Date().addingTimeInterval(min(j["seconds"] as? Double ?? 10, 60))
        var flat: [[String: Any]]? = (j["flat"] as? Bool ?? false) ? [] : nil
        var roots: [(AXUIElement, String)]
        let q = queryOf(j)
        if q["ref"] != nil || hasQuery(q) || q["focused"] as? Bool ?? false {
            let t = target(j, ae)
            guard let e = t.el else { return ["ok": false, "error": t.error] }
            roots = [(e, t.ref)]
        } else { roots = scopes(ae, q) }
        let nodes = roots.map { node($0.0, $0.1, 0, maxDepth, &budget, &flat, deadline) }
        var o: [String: Any] = ["ok": true, "truncated": budget <= 0 || Date() > deadline]
        if let f = flat { o["nodes"] = f; o["count"] = f.count } else { o["tree"] = nodes }
        return o
    }
    static func find(_ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        let q = queryOf(j)
        guard hasQuery(q) else { return ["ok": false, "error": "find needs role, subrole, title, label, identifier, value, description or help"] }
        let limit = max(1, min(q["limit"] as? Int ?? 20, 500))
        let r = search(ae, q, limit: limit)
        let hits = ranked(r.hits).prefix(limit).map { h -> [String: Any] in var d = describe(h.el, ref: h.ref); d["match"] = ["exact", "prefix", "contains"][min(h.grade, 2)]; return d }
        return ["ok": !hits.isEmpty, "matches": Array(hits), "count": hits.count, "visited": r.visited,
                "error": hits.isEmpty ? "no element matches " + describeQuery(q) : ""]
    }
    static func attr(_ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        let q = queryOf(j)
        var e: AXUIElement = ae, ref = "app"
        if q["ref"] != nil || hasQuery(q) || q["focused"] as? Bool ?? false {
            let t = target(j, ae); guard let x = t.el else { return ["ok": false, "error": t.error] }; e = x; ref = t.ref
        } else if q["window"] != nil {
            guard let (w, r) = window(ae, q["window"]) else { return ["ok": false, "error": "no such window"] }; e = w; ref = r
        }
        let secure = isSecure(e)
        if let n = j["name"] as? String, !n.isEmpty {
            let name = normAttr(n)
            if secure && name == kAXValueAttribute { return ["ok": false, "error": "refused: a password field's value is never read"] }
            return ["ok": true, "ref": ref, "name": name, "value": jsonValue(get(e, name)), "settable": settable(e, name)]
        }
        var values: [String: Any] = [:], set: [String] = []
        for n in attrNames(e) {
            if n == kAXChildrenAttribute || n == "AXChildrenInNavigationOrder" || n == kAXVisibleChildrenAttribute { values[n] = ["count": childCount(e)]; continue }
            if secure && (n == kAXValueAttribute || n == kAXSelectedTextAttribute) { values[n] = "(secure)"; continue }
            values[n] = jsonValue(get(e, n), 1)
            if settable(e, n) { set.append(n) }
        }
        return ["ok": true, "ref": ref, "attributes": values, "settable": set, "actions": actionNames(e), "parameterized": paramNames(e)]
    }

    static func normAttr(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("AX") { return t }
        let m = ["value": "AXValue", "focused": "AXFocused", "selected": "AXSelected", "title": "AXTitle", "enabled": "AXEnabled",
                 "position": "AXPosition", "size": "AXSize", "main": "AXMain", "minimized": "AXMinimized", "fullscreen": "AXFullScreen",
                 "selectedtext": "AXSelectedText", "description": "AXDescription", "frontmost": "AXFrontmost", "expanded": "AXExpanded",
                 "disclosing": "AXDisclosing", "identifier": "AXIdentifier", "help": "AXHelp", "hidden": "AXHidden"]
        return m[t.lowercased()] ?? ("AX" + t.prefix(1).uppercased() + t.dropFirst())
    }
    static func normAction(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("AX") { return t }
        let m = ["press": "AXPress", "click": "AXPress", "showmenu": "AXShowMenu", "menu": "AXShowMenu", "increment": "AXIncrement",
                 "decrement": "AXDecrement", "confirm": "AXConfirm", "cancel": "AXCancel", "raise": "AXRaise", "pick": "AXPick",
                 "scrolltovisible": "AXScrollToVisible", "open": "AXOpen", "zoom": "AXZoomWindow"]
        return m[t.lowercased().replacingOccurrences(of: "-", with: "")] ?? ("AX" + t.prefix(1).uppercased() + t.dropFirst())
    }

    // MARK: real input (route 2 and 3): through the engine, so the input lock, PAUSE and MACRO_MARK hold

    static func runInput(_ script: String, _ name: String, timeout: Double = 60) -> (Bool, String) {
        let sem = DispatchSemaphore(value: 0)
        var res: (Bool, String) = (false, "no answer from the engine")
        DispatchQueue.main.async {
            Engine.shared.runScript(script, name, by: .claude, source: "ax-api") { ok, msg, _ in
                res = (ok, msg ?? (ok ? "ok" : "failed")); sem.signal()
            }
        }
        if sem.wait(timeout: .now() + timeout) == .timedOut { return (false, "the engine did not finish in \(Int(timeout)) s") }
        return res
    }
    typealias Clicker = (CGPoint, Bool) throws -> Void       // point, right button
    static let engineClicker: Clicker = { p, right in
        let s = "MouseGetPos &axox, &axoy\nClick \(Int(p.x.rounded())), \(Int(p.y.rounded()))" + (right ? ", \"Right\"" : "") + "\nMouseMove axox, axoy"
        let r = runInput(s, "AX frame click")
        if !r.0 { throw NSError(domain: "AXApi", code: 1, userInfo: [NSLocalizedDescriptionKey: r.1]) }
    }
    /// the centre of the element's own frame, when it is on a screen and the top element there belongs to its app
    static func clickPoint(_ e: AXUIElement, _ pid: pid_t) -> (CGPoint?, String) {
        guard let f = frame(e), f.width >= 1, f.height >= 1 else { return (nil, "the element has no frame on screen") }
        let p = CGPoint(x: f.midX, y: f.midY)
        let screens = WinMgr.screens()
        guard screens.contains(where: { $0.full.contains(p) }) else { return (nil, "the element's centre \(Int(p.x)),\(Int(p.y)) is off every screen") }
        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &hit) == .success, let h = hit {
            let hp = pidOf(h)
            if hp != pid && hp != getpid() {          // our own spotlight and bar never count as covering
                let who = NSRunningApplication(processIdentifier: hp)?.localizedName ?? "pid \(hp)"
                return (nil, "the element is covered by \(who) at \(Int(p.x)),\(Int(p.y)): raise its window first (ax-window raise)")
            }
        }
        return (p, "")
    }
    static func ocrPoint(_ a: NSRunningApplication, _ label: String) -> (CGPoint?, String) {
        let r = Ocr.read("window:" + (a.localizedName ?? ""))
        if let e = r.error { return (nil, "ocr: " + e) }
        guard let m = ocrMatch(r.lines, label) else { return (nil, "ocr: \"\(label)\" is not on the app's window") }
        return (CGPoint(x: m.cx, y: m.cy), "")
    }
    static func labelOf(_ q: [String: Any]) -> String? {
        for k in ["label", "title", "description", "value"] { if let s = q[k] as? String, !s.isEmpty { return s } }
        return nil
    }

    // MARK: act, set, focus, type

    /// v80: a button of a macOS permission question. Its whole dialog is read first. Accessibility only, never a click or OCR;
    /// the label must be the button's whole label ("Allow" never finds "Don't Allow"). The answer and the log carry "dialog" and "button".
    static func question(_ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        var q = queryOf(j); q["exact"] = true; q["role"] = "button"
        let open = els(get(ae, kAXWindowsAttribute)).count
        if open > 1, q["ref"] == nil, q["window"] == nil {
            return ["ok": false, "error": "\(open) permission questions are open: say which one (window or ref)", "code": 403]
        }
        let t = target(q, ae)
        guard let e = t.el else { return ["ok": false, "error": t.error] }
        // a stale ref must not slide to the same button of another question
        if let ref = q["ref"] as? String, t.ref != ref { return ["ok": false, "error": "stale ref \(ref): read the question again"] }
        var top = e
        for _ in 0..<80 {
            guard let p = el(get(top, kAXParentAttribute)), str(p, kAXRoleAttribute) != "AXApplication" else { break }
            top = p
        }
        let d = AXGuard.scan(top, kids: { kids($0) }, info: { n in
            .init(role: str(n, kAXRoleAttribute), subrole: str(n, kAXSubroleAttribute),
                  text: [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute].lazy.map { str(n, $0) }.first { !$0.isEmpty } ?? "")
        })
        let button = [kAXTitleAttribute, kAXDescriptionAttribute].map { str(e, $0) }.first { !$0.isEmpty } ?? ""
        var out: [String: Any] = ["action": "AXPress", "dialog": String(d.text.prefix(1000)), "button": button]
        if let why = AXGuard.refusePress(role: str(e, kAXRoleAttribute), d) { out["ok"] = false; out["error"] = why; out["code"] = 403; return out }
        out["element"] = describe(e, ref: t.ref)
        spot(e)
        let r = AXUIElementPerformAction(e, kAXPressAction as CFString)
        out["ok"] = r == .success
        if r == .success { out["route"] = "ax" } else { out["error"] = "AXPress failed: AX error \(r.rawValue)" }
        return out
    }

    static func act(_ a: NSRunningApplication, _ ae: AXUIElement, _ j: [String: Any], clicker: Clicker = engineClicker) -> [String: Any] {
        if AXGuard.isQuestion(a.bundleIdentifier ?? "") { return question(ae, j) }
        let action = normAction(j["action"] as? String ?? "AXPress")
        let fallback = (j["fallback"] as? String ?? "none").lowercased()
        let q = queryOf(j)
        let clickable: Set<String> = ["AXPress", "AXPick", "AXConfirm", "AXShowMenu", "AXOpen"]
        let t = target(j, ae)
        guard let e = t.el else {
            // AX does not see it at all: only the screen can still find it (route 3)
            guard clickable.contains(action), let label = labelOf(q) else { return ["ok": false, "error": t.error] }
            if fallback != "ocr" { return ["ok": false, "error": t.error, "needs_input": true, "next": "ocr"] }
            let (p, why) = ocrPoint(a, label)
            guard let pt = p else { return ["ok": false, "error": t.error + "; " + why] }
            do { try clicker(pt, action == "AXShowMenu") } catch { return ["ok": false, "error": "ocr click: " + error.localizedDescription] }
            return ["ok": true, "route": "ocr", "action": action, "point": ["x": Int(pt.x), "y": Int(pt.y)], "label": label]
        }
        if isSecure(e) { return ["ok": false, "error": "refused: a password field (AXSecureTextField) is never touched", "code": 403] }
        let d = describe(e, ref: t.ref)
        spot(e)
        let r = AXUIElementPerformAction(e, action as CFString)
        if r == .success { return ["ok": true, "route": "ax", "action": action, "element": d] }
        let axe = "AX error \(r.rawValue)" + (actionNames(e).contains(action) ? "" : " (the element has no \(action); it has \(actionNames(e)))")
        guard clickable.contains(action) else { return ["ok": false, "error": action + " failed: " + axe, "element": d] }
        if fallback == "none" { return ["ok": false, "error": action + " failed: " + axe, "needs_input": true, "next": "click", "element": d] }
        let (p, why) = clickPoint(e, a.processIdentifier)
        if let pt = p {
            do { try clicker(pt, action == "AXShowMenu") } catch { return ["ok": false, "error": "frame click: " + error.localizedDescription, "element": d] }
            return ["ok": true, "route": "ax-frame-click", "action": action, "point": ["x": Int(pt.x), "y": Int(pt.y)], "ax_error": axe, "element": d]
        }
        if fallback == "ocr", let label = labelOf(q) {
            let (op, owhy) = ocrPoint(a, label)
            if let pt = op {
                do { try clicker(pt, action == "AXShowMenu") } catch { return ["ok": false, "error": "ocr click: " + error.localizedDescription] }
                return ["ok": true, "route": "ocr", "action": action, "point": ["x": Int(pt.x), "y": Int(pt.y)], "ax_error": axe, "element": d]
            }
            return ["ok": false, "error": "\(axe); \(why); \(owhy)", "element": d]
        }
        return ["ok": false, "error": "\(axe); \(why)", "element": d]
    }

    static func cfValue(_ raw: Any, current: AnyObject?) -> AnyObject? {
        let curIsBool = current.map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
        let ro = raw as AnyObject
        if CFGetTypeID(ro) == CFBooleanGetTypeID() { return (raw as! NSNumber).boolValue ? kCFBooleanTrue : kCFBooleanFalse }
        if let d = raw as? [String: Any] {
            func n(_ k: String) -> CGFloat? { (d[k] as? NSNumber).map { CGFloat($0.doubleValue) } }
            if let x = n("x"), let y = n("y"), let w = n("w"), let h = n("h") { var r = CGRect(x: x, y: y, width: w, height: h); return AXValueCreate(.cgRect, &r) }
            if let x = n("x"), let y = n("y") { var p = CGPoint(x: x, y: y); return AXValueCreate(.cgPoint, &p) }
            if let w = n("w"), let h = n("h") { var s = CGSize(width: w, height: h); return AXValueCreate(.cgSize, &s) }
            if let l = d["location"] as? Int, let len = d["length"] as? Int { var r = CFRange(location: l, length: len); return AXValueCreate(.cfRange, &r) }
            return nil
        }
        if let s = raw as? String {
            if curIsBool { return ["1", "true", "yes", "on"].contains(s.lowercased()) ? kCFBooleanTrue : kCFBooleanFalse }
            if current is NSNumber, let x = Double(s) { return NSNumber(value: x) }
            return s as NSString
        }
        if let x = raw as? NSNumber { return curIsBool ? (x.boolValue ? kCFBooleanTrue : kCFBooleanFalse) : x }
        return nil
    }

    static func set(_ a: NSRunningApplication, _ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        let name = normAttr(j["attribute"] as? String ?? "AXValue")
        guard let raw = j["value"] else { return ["ok": false, "error": "set needs a value"] }
        // the value to set is not a filter: the element is found by the other fields ("match_value" filters by value)
        var j = j; j["value"] = j["match_value"]
        let q0 = queryOf(j)
        // no element named: the app itself (AXManualAccessibility, AXEnhancedUserInterface, AXFrontmost)
        let t = (q0["ref"] == nil && !hasQuery(q0) && !(q0["focused"] as? Bool ?? false)) ? (el: Optional(ae), ref: "app", error: "") : target(j, ae)
        guard let e = t.el else { return ["ok": false, "error": t.error] }
        if isSecure(e) { return ["ok": false, "error": "refused: a password field (AXSecureTextField) is never touched", "code": 403] }
        let cur = get(e, name)
        spot(e)
        guard let v = cfValue(raw, current: cur) else { return ["ok": false, "error": "cannot turn \(raw) into a value for \(name)"] }
        let role = str(e, kAXRoleAttribute)
        if !settable(e, name) {
            // a check box or switch whose value cannot be set: one press toggles it, when it is not already as wanted
            if name == kAXValueAttribute, ["AXCheckBox", "AXRadioButton", "AXToggle", "AXSwitch"].contains(role) || str(e, kAXSubroleAttribute) == "AXSwitch" {
                let want = (v as? NSNumber)?.boolValue ?? false, have = (cur as? NSNumber)?.boolValue ?? false
                if want == have { return ["ok": true, "route": "ax", "unchanged": true, "read_back": jsonValue(get(e, name)), "element": describe(e, ref: t.ref)] }
                let r = AXUIElementPerformAction(e, kAXPressAction as CFString)
                return ["ok": r == .success, "route": "ax-press-toggle", "read_back": jsonValue(get(e, name)), "element": describe(e, ref: t.ref),
                        "error": r == .success ? "" : "AXPress failed (AX error \(r.rawValue))"]
            }
            return ["ok": false, "error": "\(name) is not settable on this \(role)", "settable": attrNames(e).filter { settable(e, $0) }, "element": describe(e, ref: t.ref)]
        }
        let r = AXUIElementSetAttributeValue(e, name as CFString, v)
        Thread.sleep(forTimeInterval: 0.05)
        return ["ok": r == .success, "route": "ax", "attribute": name, "read_back": jsonValue(get(e, name)), "element": describe(e, ref: t.ref),
                "error": r == .success ? "" : "set \(name) failed (AX error \(r.rawValue))"]
    }

    static func activate(_ a: NSRunningApplication, _ ae: AXUIElement) -> Bool {
        if a.isActive { return true }
        AXUIElementSetAttributeValue(ae, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        for _ in 0..<10 { if NSWorkspace.shared.frontmostApplication?.processIdentifier == a.processIdentifier { return true }; Thread.sleep(forTimeInterval: 0.1) }
        DispatchQueue.main.sync { _ = a.activate(options: []) }
        for _ in 0..<15 { if NSWorkspace.shared.frontmostApplication?.processIdentifier == a.processIdentifier { return true }; Thread.sleep(forTimeInterval: 0.1) }
        return false
    }

    static func focus(_ a: NSRunningApplication, _ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        let t = target(j, ae)
        guard let e = t.el else { return ["ok": false, "error": t.error] }
        if isSecure(e) { return ["ok": false, "error": "refused: a password field (AXSecureTextField) is never touched", "code": 403] }
        spot(e)
        var front = a.isActive
        if j["activate"] as? Bool ?? true { front = activate(a, ae) }
        let r = AXUIElementSetAttributeValue(e, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        Thread.sleep(forTimeInterval: 0.05)
        return ["ok": r == .success, "route": "ax", "front": front, "focused_now": bool(e, kAXFocusedAttribute) ?? false, "element": describe(e, ref: t.ref),
                "error": r == .success ? "" : "AXFocused could not be set (AX error \(r.rawValue))"]
    }

    static func type(_ a: NSRunningApplication, _ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        guard let text = j["text"] as? String else { return ["ok": false, "error": "type needs text"] }
        let mode = (j["mode"] as? String ?? "insert").lowercased()
        let fallback = (j["fallback"] as? String ?? "none").lowercased()
        let q = queryOf(j)
        var e: AXUIElement?, ref = ""
        if q["ref"] != nil || hasQuery(q) {
            let t = target(j, ae); guard let x = t.el else { return ["ok": false, "error": t.error] }; e = x; ref = t.ref
        } else {
            e = el(get(ae, kAXFocusedUIElementAttribute))
            guard e != nil else { return ["ok": false, "error": "nothing is focused in \(a.localizedName ?? "the app"): give a ref or a query"] }
            ref = refFor(e!, ae) ?? ""
        }
        let f = e!
        if isSecure(f) { return ["ok": false, "error": "refused: a password field (AXSecureTextField) is never typed into", "code": 403] }
        spot(f)
        let before = str(f, kAXValueAttribute)
        var r: AXError = .attributeUnsupported, route = ""
        if mode == "insert", settable(f, kAXSelectedTextAttribute) {
            r = AXUIElementSetAttributeValue(f, kAXSelectedTextAttribute as CFString, text as CFString); route = "ax-selected-text"
        }
        if r != .success, settable(f, kAXValueAttribute) {
            let v = mode == "replace" ? text : before + text
            r = AXUIElementSetAttributeValue(f, kAXValueAttribute as CFString, v as CFString); route = mode == "replace" ? "ax-value" : "ax-value-append"
        }
        Thread.sleep(forTimeInterval: 0.05)
        let after = str(f, kAXValueAttribute)
        let verified = !text.isEmpty && after.contains(text) && (mode == "replace" || after != before)
        if r == .success && (verified || after.isEmpty) {
            return ["ok": true, "route": route, "verified": verified, "length": after.count, "element": describe(f, ref: ref)]
        }
        // route "keys": the field focused, its app in front (checked), then SendText through the engine
        if fallback != "keys" {
            return ["ok": false, "needs_input": true, "next": "keys", "error": "the field takes no AX text (AX error \(r.rawValue))", "element": describe(f, ref: ref)]
        }
        guard activate(a, ae) else { return ["ok": false, "error": "\(a.localizedName ?? "the app") did not come to the front: nothing typed"] }
        AXUIElementSetAttributeValue(f, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        Thread.sleep(forTimeInterval: 0.15)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == a.processIdentifier else { return ["ok": false, "error": "front app changed: nothing typed"] }
        if mode == "replace" { _ = runInput("Send \"^a\"".replacingOccurrences(of: "^a", with: "#a"), "AX type select all") }
        let k = runInput("SendText \"" + Script.strEscape(text) + "\"", "AX type")
        let after2 = str(f, kAXValueAttribute)
        return ["ok": k.0, "route": "keys", "verified": after2.contains(text), "error": k.0 ? "" : k.1, "element": describe(f, ref: ref)]
    }

    // MARK: menus (menu bar and status items)

    static func menuLabel(_ e: AXUIElement) -> String {
        [str(e, kAXTitleAttribute), str(e, kAXDescriptionAttribute), str(e, "AXIdentifier"), str(e, kAXHelpAttribute)].first { !$0.isEmpty } ?? ""
    }
    static func menuItems(_ e: AXUIElement) -> [AXUIElement] {
        kids(e).flatMap { str($0, kAXRoleAttribute) == "AXMenu" ? kids($0) : [$0] }
    }
    static func itemInfo(_ e: AXUIElement) -> [String: Any] {
        var o: [String: Any] = ["title": menuLabel(e), "enabled": bool(e, kAXEnabledAttribute) ?? true]
        let k = str(e, kAXMenuItemCmdCharAttribute); if !k.isEmpty { o["key"] = k; o["mods"] = (get(e, kAXMenuItemCmdModifiersAttribute) as? NSNumber)?.intValue ?? 0 }
        let mark = str(e, kAXMenuItemMarkCharAttribute); if !mark.isEmpty { o["checked"] = true }
        if !menuItems(e).isEmpty { o["submenu"] = true }
        return o
    }
    static func pickItem(_ items: [AXUIElement], _ name: String) -> AXUIElement? {
        // "#2" = the second item (status items often have no words: "#1 > Connect")
        if name.hasPrefix("#"), let n = Int(name.dropFirst()) { return n >= 1 && n <= items.count ? items[n - 1] : nil }
        var best: (AXUIElement, Int)?
        for i in items { let l = menuLabel(i); if l.isEmpty { continue }; if let g = grade(l, name, exact: false), best == nil || g < best!.1 { best = (i, g); if g == 0 { break } } }
        return best?.0
    }
    static func menu(_ a: NSRunningApplication, _ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        var parts: [String] = (j["path"] as? [String]) ?? ((j["path"] as? String) ?? "").components(separatedBy: ">")
        parts = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let list = j["list"] as? Bool ?? parts.isEmpty
        var roots: [(String, AXUIElement)] = []
        let extras = j["extras"] as? Bool
        if extras != true, let m = rootFor(ae, "m") { roots.append(("menu-bar", m)) }
        if extras != false, let x = rootFor(ae, "x") { roots.append(("status-item", x)) }
        guard !roots.isEmpty else { return ["ok": false, "error": "\(a.localizedName ?? "the app") has no menu bar and no status item"] }
        if parts.isEmpty {
            var o: [String: Any] = ["ok": true]
            for (kind, r) in roots { o[kind] = menuItems(r).map(itemInfo) }
            return o
        }
        var lastErr = ""
        for (kind, root) in roots {
            guard pickItem(menuItems(root), parts[0]) != nil else { lastErr = "no \"\(parts[0])\" in the \(kind == "menu-bar" ? "menu bar" : "status items")"; continue }
            var container = root
            var opened: [AXUIElement] = []
            func closeOpened() { for o in opened.reversed() { AXUIElementPerformAction(o, kAXCancelAction as CFString) } }
            for (i, name) in parts.enumerated() {
                let items = menuItems(container)
                guard let hit = pickItem(items, name) else {
                    closeOpened()
                    return ["ok": false, "error": "no menu item \"\(name)\" under \(parts[0..<i].joined(separator: " > "))",
                            "available": items.prefix(60).map(menuLabel).filter { !$0.isEmpty }]
                }
                let last = i == parts.count - 1
                if last && !list {
                    spot(hit)
                    if !(bool(hit, kAXEnabledAttribute) ?? true) { closeOpened(); return ["ok": false, "error": "\"\(parts.joined(separator: " > "))\" is disabled now"] }
                    let r = AXUIElementPerformAction(hit, kAXPressAction as CFString)
                    // menus often answer "cannot complete" while they close: the press went through
                    let ok = r == .success || r == .cannotComplete
                    if !ok { closeOpened() }
                    return ["ok": ok, "route": "ax", "kind": kind, "pressed": parts.joined(separator: " > "), "ax_error": r == .success ? "" : "AX error \(r.rawValue)"]
                }
                if menuItems(hit).isEmpty {          // a status item or a lazy menu: open it, wait for its items
                    AXUIElementPerformAction(hit, kAXPressAction as CFString)
                    opened.append(hit)
                    for _ in 0..<20 { if !menuItems(hit).isEmpty { break }; Thread.sleep(forTimeInterval: 0.08) }
                }
                container = hit
            }
            let items = menuItems(container).map(itemInfo)
            closeOpened()
            return ["ok": true, "route": "ax", "kind": kind, "items": items]
        }
        return ["ok": false, "error": lastErr]
    }

    // MARK: window operations

    static func windowOp(_ a: NSRunningApplication, _ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        let op = (j["op"] as? String ?? "").lowercased()
        if op == "list" || op.isEmpty { return windows(ae) }
        guard let (w, ref) = window(ae, j["window"]) else { return ["ok": false, "error": "no such window in \(a.localizedName ?? "the app")"] }
        spot(w)
        func n(_ k: String) -> CGFloat? { (j[k] as? NSNumber).map { CGFloat($0.doubleValue) } ?? (j[k] as? String).flatMap { Double($0) }.map { CGFloat($0) } }
        var r: AXError = .success, front: Bool?
        switch op {
        case "raise": r = AXUIElementPerformAction(w, kAXRaiseAction as CFString)
        case "focus", "activate":
            AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            r = AXUIElementPerformAction(w, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(w, kAXMainAttribute as CFString, kCFBooleanTrue)
            front = activate(a, ae)
        case "move", "resize", "frame":
            guard let f = frame(w) else { return ["ok": false, "error": "the window has no frame"] }
            let nf = CGRect(x: n("x") ?? f.minX, y: n("y") ?? f.minY, width: n("w") ?? f.width, height: n("h") ?? f.height)
            if op == "move" { WinMgr.setPos(w, nf.origin) } else { WinMgr.setFrame(w, nf) }
        case "minimize": r = AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        case "unminimize", "restore": r = AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        case "fullscreen", "exit-fullscreen", "toggle-fullscreen":
            let want: Bool = op == "fullscreen" ? true : op == "exit-fullscreen" ? false : !(bool(w, "AXFullScreen") ?? false)
            if settable(w, "AXFullScreen") { r = AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, want ? kCFBooleanTrue : kCFBooleanFalse) }
            else if (bool(w, "AXFullScreen") ?? false) != want, let b = el(get(w, "AXFullScreenButton")) { r = AXUIElementPerformAction(b, kAXPressAction as CFString) }
            else { r = .attributeUnsupported }
        case "close":
            guard let b = el(get(w, kAXCloseButtonAttribute)) else { return ["ok": false, "error": "the window has no close button"] }
            r = AXUIElementPerformAction(b, kAXPressAction as CFString)
            return ["ok": r == .success, "route": "ax", "op": op, "closed": ref, "error": r == .success ? "" : "AX error \(r.rawValue)"]
        case "zoom":
            guard let b = el(get(w, kAXZoomButtonAttribute)) else { return ["ok": false, "error": "the window has no zoom button"] }
            r = AXUIElementPerformAction(b, kAXPressAction as CFString)
        default:
            return ["ok": false, "error": "window op: raise, focus, move, resize, frame, minimize, unminimize, fullscreen, exit-fullscreen, toggle-fullscreen, close, zoom, list"]
        }
        Thread.sleep(forTimeInterval: op.contains("fullscreen") ? 0.8 : 0.1)
        var o: [String: Any] = ["ok": r == .success, "route": "ax", "op": op, "window": windowInfo(w, ref), "error": r == .success ? "" : "AX error \(r.rawValue)"]
        if let fr = front { o["front"] = fr }
        return o
    }

    // MARK: wait, focused, at, observe

    static func wait(_ j: [String: Any]) -> [String: Any] {
        let until = (j["until"] as? String ?? "appears").lowercased()
        let timeout = min(max((j["timeout"] as? NSNumber)?.doubleValue ?? 10, 0), 600)
        let interval = max((j["interval"] as? NSNumber)?.doubleValue ?? 0.25, 0.05)
        let want = (j["equals"] as? String) ?? (j["equals"] as? NSNumber)?.stringValue
        let exact = j["exact"] as? Bool ?? true
        let start = Date()
        var last: [String: Any] = [:]
        while true {
            let name = j["app"] as? String ?? ""
            let a = app(name)
            if let a, isWhatsApp(a) { return ["ok": false, "error": "WhatsApp app is never touched (Firefox only)", "code": 403] }
            var e: AXUIElement?, ref = ""
            if let a {
                let ae = AXUIElementCreateApplication(a.processIdentifier)
                AXUIElementSetMessagingTimeout(ae, 2)
                let q = queryOf(j)
                if hasQuery(q) || q["ref"] != nil || q["focused"] as? Bool ?? false { let t = target(j, ae); e = t.el; ref = t.ref }
                else if q["window"] != nil { if let (w, r) = window(ae, q["window"]) { e = w; ref = r } }
                else { e = ae; ref = "app" }       // just the app: running or not
            }
            var done = false
            switch until {
            case "disappears", "gone": done = e == nil
            case "value", "equals":
                if let x = e, !isSecure(x) { let v = str(x, kAXValueAttribute); last = ["value": v]
                    if let w = want { done = exact ? clean(v) == clean(w) : clean(v).contains(clean(w)) } }
            case "enabled": if let x = e { done = bool(x, kAXEnabledAttribute) ?? false }
            case "focused": if let x = e { done = bool(x, kAXFocusedAttribute) ?? false }
            default: done = e != nil
            }
            let el_ = e
            if done {
                var o: [String: Any] = ["ok": true, "until": until, "waited": (Date().timeIntervalSince(start) * 100).rounded() / 100]
                if let x = el_, until != "disappears", until != "gone" { o["element"] = describe(x, ref: ref) }
                return o
            }
            if Date().timeIntervalSince(start) >= timeout {
                return ["ok": false, "timeout": true, "until": until, "waited": timeout, "error": "\(until) not reached in \(Int(timeout)) s", "last": last]
            }
            Thread.sleep(forTimeInterval: interval)
        }
    }

    static func focused() -> [String: Any] {
        let sys = AXUIElementCreateSystemWide()
        guard let ae = el(get(sys, kAXFocusedApplicationAttribute)) else { return ["ok": false, "error": "no focused app"] }
        let pid = pidOf(ae)
        let a = NSRunningApplication(processIdentifier: pid)
        var o: [String: Any] = ["ok": true, "app": a?.localizedName ?? "", "pid": Int(pid), "bundle": a?.bundleIdentifier ?? ""]
        if let a, isWhatsApp(a) { o["refused"] = "WhatsApp is Firefox only"; return o }
        if let (w, r) = window(ae, nil) { o["window"] = windowInfo(w, r) }
        if let e = el(get(ae, kAXFocusedUIElementAttribute)) { o["element"] = describe(e, ref: refFor(e, ae)) }
        return o
    }
    static func at(_ j: [String: Any]) -> [String: Any] {
        guard let x = (j["x"] as? NSNumber)?.doubleValue, let y = (j["y"] as? NSNumber)?.doubleValue else { return ["ok": false, "error": "at needs x and y (screen points)"] }
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(x), Float(y), &hit) == .success, let e = hit else { return ["ok": false, "error": "nothing at \(Int(x)),\(Int(y))"] }
        let pid = pidOf(e), a = NSRunningApplication(processIdentifier: pid)
        if let a, isWhatsApp(a) { return ["ok": false, "error": "WhatsApp app is never touched (Firefox only)", "code": 403] }
        return ["ok": true, "app": a?.localizedName ?? "", "pid": Int(pid), "element": describe(e, ref: refFor(e, AXUIElementCreateApplication(pid)))]
    }

    static let observerCallback: AXObserverCallback = { _, element, notification, refcon in
        guard let refcon else { return }
        let box = Unmanaged<AXObsBox>.fromOpaque(refcon).takeUnretainedValue()
        var d = AXApi.brief(element)
        if !AXApi.isSecure(element), let v = AXApi.get(element, kAXValueAttribute) as? String { d["value"] = v.count > 200 ? String(v.prefix(200)) + "…" : v }
        if let r = AXApi.refFor(element, box.appEl) { d["ref"] = r }
        box.lock.lock()
        if box.events.count < 500 {
            box.events.append(["t": (Date().timeIntervalSince(box.start) * 1000).rounded() / 1000, "notification": notification as String, "element": d])
        }
        box.lock.unlock()
    }
    static func observe(_ a: NSRunningApplication, _ ae: AXUIElement, _ j: [String: Any]) -> [String: Any] {
        let secs = min(max((j["seconds"] as? NSNumber)?.doubleValue ?? 5, 0.2), 120)
        let first = j["first"] as? Bool ?? false
        var names = (j["notifications"] as? [String]) ?? []
        if names.isEmpty { names = [kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification, kAXWindowCreatedNotification,
                                    kAXUIElementDestroyedNotification, kAXValueChangedNotification, kAXTitleChangedNotification,
                                    kAXMenuOpenedNotification, kAXMenuClosedNotification, kAXSelectedChildrenChangedNotification,
                                    kAXApplicationActivatedNotification, kAXApplicationDeactivatedNotification, kAXSheetCreatedNotification] }
        else { names = names.map { $0.hasPrefix("AX") ? $0 : "AX" + $0 } }
        var on: AXUIElement = ae
        if queryOf(j)["ref"] != nil || hasQuery(queryOf(j)) { let t = target(j, ae); guard let e = t.el else { return ["ok": false, "error": t.error] }; on = e }
        var obs: AXObserver?
        guard AXObserverCreate(a.processIdentifier, observerCallback, &obs) == .success, let o = obs else { return ["ok": false, "error": "could not observe this app"] }
        let box = AXObsBox(ae)
        let refcon = Unmanaged.passRetained(box).toOpaque()
        var added: [String] = [], refused: [String] = []
        for n in names {
            if AXObserverAddNotification(o, on, n as CFString, refcon) == .success { added.append(n) } else { refused.append(n) }
        }
        let src = AXObserverGetRunLoopSource(o)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .defaultMode)
        let end = Date().addingTimeInterval(secs)
        while Date() < end {
            CFRunLoopRunInMode(.defaultMode, end.timeIntervalSinceNow, true)
            if first { box.lock.lock(); let got = !box.events.isEmpty; box.lock.unlock(); if got { break } }
        }
        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), src, .defaultMode)
        for n in added { AXObserverRemoveNotification(o, on, n as CFString) }
        box.lock.lock(); let ev = box.events; box.lock.unlock()
        Unmanaged<AXObsBox>.fromOpaque(refcon).release()
        return ["ok": true, "events": ev, "count": ev.count, "watched": added, "unsupported": refused, "seconds": secs]
    }

    // MARK: the HTTP entry (LockServer routes /ax and /ax/<verb> here, off the main thread)

    static func log(_ verb: String, _ j: [String: Any], _ out: [String: Any]) {
        var line: [String: Any] = ["at": ISO8601DateFormatter().string(from: Date()), "verb": verb, "ok": out["ok"] as? Bool ?? false,
                                   "route": out["route"] as? String ?? "", "app": out["app"] as? String ?? ""]
        var req = j; if req["text"] != nil { req["text"] = "(\((j["text"] as? String)?.count ?? 0) chars)" }
        if req["value"] is String { req["value"] = "(\((j["value"] as? String)?.count ?? 0) chars)" }
        line["request"] = req
        for k in ["dialog", "button"] { if let s = out[k] as? String { line[k] = s } }     // v80: a permission question, word for word
        if let e = out["error"] as? String, !e.isEmpty { line["error"] = e }
        guard JSONSerialization.isValidJSONObject(line), let d = try? JSONSerialization.data(withJSONObject: line) else { return }
        let p = DIR + "/ax_log.jsonl"
        if !FileManager.default.fileExists(atPath: p) { FileManager.default.createFile(atPath: p, contents: nil) }
        if let h = FileHandle(forWritingAtPath: p) { h.seekToEndOfFile(); h.write(d + Data("\n".utf8)); h.closeFile() }
    }

    static func handle(_ method: String, _ rawPath: String, _ body: [String: Any]) -> ([String: Any], Int) {
        let path = String(rawPath.split(separator: "?", maxSplits: 1).first ?? "")
        let verb = String(path.dropFirst(3)).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        var j = body
        if let qs = rawPath.split(separator: "?", maxSplits: 1).dropFirst().first {     // GET /ax/find?app=TextEdit&role=button
            for p in qs.split(separator: "&") {
                let kv = p.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? String($0) }
                guard kv.count == 2, j[kv[0]] == nil else { continue }
                if let n = Int(kv[1]) { j[kv[0]] = n } else if kv[1] == "true" { j[kv[0]] = true } else if kv[1] == "false" { j[kv[0]] = false } else { j[kv[0]] = kv[1] }
            }
        }
        if verb.isEmpty || verb == "help" {
            return (["ok": true, "verbs": VERBS, "doc": "docs/AX_API.md", "version": VERSION, "trusted": AXIsProcessTrusted()], 200)
        }
        guard AXIsProcessTrusted() else { return (["ok": false, "error": "Macro Recorder has no Accessibility permission"], 403) }
        var out: [String: Any]
        switch verb {
        case "apps": return (apps(j), 200)
        case "focused": out = focused(); return (out, out["ok"] as? Bool == true ? 200 : 404)
        case "at": out = at(j); return (out, out["ok"] as? Bool == true ? 200 : (out["code"] as? Int ?? 404))
        case "wait": out = wait(j); return (out, out["ok"] as? Bool == true ? 200 : (out["code"] as? Int ?? 408))
        default: break
        }
        guard VERBS.contains(verb) else { return (["ok": false, "error": "no verb \(verb): " + VERBS.joined(separator: ", ")], 404) }
        let name = j["app"] as? String ?? ""
        guard let a = app(name) else { return (["ok": false, "error": "not running: " + name], 404) }
        if isWhatsApp(a) { return (["ok": false, "error": "refused: the WhatsApp app is never touched; WhatsApp is used only in Firefox"], 403) }
        let ae = AXUIElementCreateApplication(a.processIdentifier)
        AXUIElementSetMessagingTimeout(ae, Float((j["ax_timeout"] as? NSNumber)?.doubleValue ?? 3))
        if WRITES.contains(verb) {
            if let why = refuseWrite(a, ae, verb, j) { let o: [String: Any] = ["ok": false, "error": why]; log(verb, j, o); return (o, 403) }
            if PauseGate.shared.paused { return (["ok": false, "paused": true, "error": "paused: Macro Recorder is paused, nothing new acts until RESUME"], 409) }
        }
        switch verb {
        case "windows": out = windows(ae)
        case "tree": out = tree(ae, j)
        case "find": out = find(ae, j)
        case "attr": out = attr(ae, j)
        case "act": out = act(a, ae, j)
        case "press": var k = j; k["action"] = "AXPress"; out = act(a, ae, k)
        case "set": out = set(a, ae, j)
        case "focus": out = focus(a, ae, j)
        case "type": out = type(a, ae, j)
        case "menu": out = menu(a, ae, j)
        case "window": out = windowOp(a, ae, j)
        case "observe": out = observe(a, ae, j)
        default: out = ["ok": false, "error": "no verb " + verb]
        }
        out["app"] = a.localizedName ?? name
        out["pid"] = Int(a.processIdentifier)
        if (out["error"] as? String)?.isEmpty == true { out["error"] = nil }
        if WRITES.contains(verb) { log(verb, j, out) }
        let ok = out["ok"] as? Bool ?? false
        let code = ok ? 200 : (out["code"] as? Int ?? ((out["needs_input"] as? Bool ?? false) ? 409 : 404))
        out["code"] = nil
        return (out, code)
    }

    // MARK: the script commands (Script.swift): AXPress, AXSetValue, AXGetValue, AXMenu, AXWait, AXType. They run on the
    // player's thread, inside the run's input lock, so the fallbacks are allowed and click through the script host.

    static func scriptApp(_ name: String) -> (NSRunningApplication, AXUIElement)? {
        guard AXIsProcessTrusted(), let a = app(name), !isWhatsApp(a) else { return nil }
        let ae = AXUIElementCreateApplication(a.processIdentifier)
        AXUIElementSetMessagingTimeout(ae, 3)
        return (a, ae)
    }
    static func script(_ verb: String, _ appName: String, _ query: String, _ extra: [String: Any], clicker: @escaping Clicker) -> [String: Any] {
        guard let (a, ae) = scriptApp(appName) else { return ["ok": false, "error": "not running or refused: " + appName] }
        var j = parseQuery(query); for (k, v) in extra { j[k] = v }
        if WRITES.contains(verb), let why = refuseWrite(a, ae, verb, j) { return ["ok": false, "error": why] }
        var out: [String: Any]
        switch verb {
        case "act": j["fallback"] = j["fallback"] ?? "ocr"; out = act(a, ae, j, clicker: clicker)
        case "set": out = set(a, ae, j)
        case "attr": out = attr(ae, j)
        case "menu": out = menu(a, ae, j)
        case "type": j["fallback"] = j["fallback"] ?? "keys"; out = type(a, ae, j)
        case "window": out = windowOp(a, ae, j)
        default: out = ["ok": false]
        }
        out["app"] = a.localizedName ?? appName
        if WRITES.contains(verb) { log(verb, j, out) }
        return out
    }
}
