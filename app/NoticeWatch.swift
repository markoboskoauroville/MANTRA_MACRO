// NoticeWatch.swift: v78 (29.12.2026). A notification pop-up that has stood longer than 3 seconds is closed, on every screen.
// Marko: "this kind of pop-ups does not survive more than 3 seconds. They need to be closed automatically."
// macOS removes the "temporary" ones by itself; the "persistent" ones, the permission questions and its own alerts stay for ever.
// The one thing done to a pop-up is its own accessibility action Close: no mouse, no key, no focus, and never Allow, Don't Allow,
// Show Details or a press. What it said is written into the log BEFORE it is closed.
// When he opens the Notification Center himself nothing in it is touched: the old notices stand there with the same names.
// A permission question that is closed counts as "no" for that app (macOS says so already while the question stands).
// Cost: with no pop-up on the screen the Notification Center has no window, so a look is one question a second.
import AppKit
import ApplicationServices

final class NoticeWatch {
    static let shared = NoticeWatch()
    static let LIMIT = 3.0
    static let EVERY = 1.01                 // three looks after the first one are more than LIMIT, the fourth is not needed
    static let CENTER = "com.apple.notificationcenterui"
    static let CLOSE = "Name:Close"         // the first line of the action's name; Target and Selector lines follow it

    struct Notice { let key: String; let el: AXUIElement; let kind: String; let bundle: String; let text: String; let actions: [String] }

    var log = NSHomeDirectory() + "/.mantra_macro/notices.jsonl"
    var only: String?                       // tests: pop-ups with this in their text, no other
    private let q = DispatchQueue(label: "notices", qos: .utility)
    private var timer: DispatchSourceTimer?  // strict: macOS stretched a plain one to 1.13 s
    private var on: Bool { timer != nil }
    private var seen: [String: Date] = [:], left = Set<String>()
    private var closed = 0

    func set(_ v: Bool) {
        q.async {
            guard v != self.on else { return }
            self.timer?.cancel(); self.timer = nil; self.seen = [:]; self.left = []
            guard v else { return }
            let t = DispatchSource.makeTimerSource(flags: .strict, queue: self.q)
            t.schedule(deadline: .now(), repeating: Self.EVERY, leeway: .milliseconds(5))
            t.setEventHandler { [weak self] in self?.tick() }
            self.timer = t; t.resume()
        }
    }
    func status() -> [String: Any] {
        q.sync { ["ok": true, "on": on, "seconds": Self.LIMIT, "closed": closed, "standing": seen.count, "log": log, "trusted": AXIsProcessTrusted()] }
    }

    private func tick() {
        let now = Date()                    // before the reading, which takes longer on a busy Mac
        guard let here = Self.standing() else { seen = [:]; left = []; return }          // he has the Notification Center open
        let all = here.filter { only == nil || $0.text.contains(only!) }
        let keys = Set(all.map { $0.key })
        seen = seen.filter { keys.contains($0.key) }; left.formIntersection(keys)
        for n in all {
            guard let t = seen[n.key] else { seen[n.key] = now; continue }
            var age = now.timeIntervalSince(t)
            if age < Self.LIMIT - 0.3 || left.contains(n.key) { continue }
            // a look some hundredths early waits them out: the next one would be a whole second late
            age = Date().timeIntervalSince(t)
            if age < Self.LIMIT { Thread.sleep(forTimeInterval: Self.LIMIT - age); age = Date().timeIntervalSince(t) }
            guard let close = Self.closeAction(n.actions) else {
                left.insert(n.key); write(n, age, "left: it has no Close"); continue
            }
            guard write(n, age, "close") else { continue }          // nothing is closed that could not be written down
            let e = AXUIElementPerformAction(n.el, close as CFString)
            if e == .success { closed += 1; seen[n.key] = nil }
            else { left.insert(n.key); write(n, age, "left: Close failed (\(e.rawValue))") }
        }
    }

    /// Close and nothing else: not "Close All", not "Clear All", not a press
    static func closeAction(_ a: [String]) -> String? { a.first { $0.components(separatedBy: "\n")[0] == CLOSE } }

    // MARK: what stands on the screen

    static func attr(_ e: AXUIElement, _ a: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
    }

    /// the buttons that stand beside the list only when the Notification Center is open (measured on macOS 15.0)
    static let OPENED = ["gear", "widget-editor-button", "xmark"]

    /// the pop-ups on the screen; nil = the Notification Center is open
    static func standing() -> [Notice]? {
        guard let p = NSRunningApplication.runningApplications(withBundleIdentifier: CENTER).first else { return [] }
        let app = AXUIElementCreateApplication(p.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1)
        var out: [Notice] = []
        for w in attr(app, "AXWindows") as? [AXUIElement] ?? [] { guard walk(w, 0, &out) else { return nil } }
        return out
    }

    private static func walk(_ e: AXUIElement, _ depth: Int, _ out: inout [Notice]) -> Bool {
        let sub = attr(e, "AXSubrole") as? String ?? ""
        if sub.hasPrefix("AXNotificationCenter") { out.append(notice(e, sub)); return true }
        let id = attr(e, "AXIdentifier") as? String ?? ""
        if OPENED.contains(id) { return false }
        if depth > 8 || id.hasPrefix("widget") { return true }      // his widgets are 200 elements
        for c in attr(e, "AXChildren") as? [AXUIElement] ?? [] { guard walk(c, depth + 1, &out) else { return false } }
        return true
    }

    private static func notice(_ e: AXUIElement, _ sub: String) -> Notice {
        let text = (attr(e, "AXAttributedDescription") as? NSAttributedString)?.string ?? attr(e, "AXDescription") as? String ?? ""
        let stack = attr(e, "AXStackingIdentifier") as? String ?? ""
        let from = stack.components(separatedBy: "bundleIdentifier=")          // a permission question has a number there, no app
        let bundle = from.count < 2 ? "" : from[1].components(separatedBy: CharacterSet(charactersIn: ",;& "))[0]
        var names: CFArray?
        AXUIElementCopyActionNames(e, &names)
        let id = attr(e, "AXIdentifier") as? String ?? ""
        return Notice(key: id + "|" + stack + "|" + text, el: e, kind: sub.replacingOccurrences(of: "AXNotificationCenter", with: "").lowercased(),
                      bundle: bundle, text: text, actions: names as? [String] ?? [])
    }

    // MARK: the log, one line a pop-up; only his own account can read it (messages stand in it)

    @discardableResult private func write(_ n: Notice, _ age: Double, _ did: String) -> Bool {
        let f = ISO8601DateFormatter(); f.timeZone = .current
        let o: [String: Any] = ["time": f.string(from: Date()), "app": n.text.components(separatedBy: ", ")[0], "bundle": n.bundle,
                                "text": n.text.isEmpty ? "(no text could be read)" : n.text, "kind": n.kind, "stood": (age * 10).rounded() / 10,
                                "buttons": n.actions.map { $0.components(separatedBy: "\n")[0] }.filter { $0.hasPrefix("Name:") }.map { String($0.dropFirst(5)) },
                                "did": did]
        guard var d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]) else { return false }
        d.append(10)
        if !FileManager.default.fileExists(atPath: log) {
            FileManager.default.createFile(atPath: log, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        guard let h = FileHandle(forWritingAtPath: log) else { return false }
        defer { try? h.close() }
        do { try h.seekToEnd(); try h.write(contentsOf: d); return true } catch { return false }
    }
}
