// Spotlight.swift: v51 (13.12.2026), THE SPOTLIGHT, part of the one guard. Marko, 13.12.2026: "While you are testing anything,
// you need to darken the screen and highlight only what you are testing. So everything is dark and I can see it's like a
// spotlight. ... First you darken the screen, then you wait for two seconds so I can notice it, and then you start action."
//
// When the input lock is taken by Claude (a guard holder, a `macro do`, an AX fallback), every display fades (0.4 s) to dark
// (78 % black); the first action waits until 2 s after the fade (readyAt: the guard client sleeps `settle_ms`, a macro run's
// player thread calls waitReady()). A clear rounded hole with a thin guard-orange outline sits on what is being worked on and
// glides there (0.25 s) before every AX action (AXApi.spot) and every click (MacHost.click -> focusPoint); a calm caption sits
// under the hole. TAKE OVER, ⌃⌥⌘Esc, release-all fade it out at once; the end of the lock fades it out (0.4 s), THEN the guard
// gives Marko his app, window, caret and keys back (InputLock.off). The panels ignore the mouse (clicks pass through), sit one
// level under the lock bar, and are kept out of screen captures where macOS allows it (sharingType none), so OCR and
// capture-window see the real screen.
// API: POST /spotlight {rect:{x,y,w,h}} | {app, window} | {app, ref|q|role/title/...} | {caption} | {off: true}; GET /spotlight.
// `macro spotlight ...`, `guard run --spotlight <target>`, `--no-dim` / GUARD_DIM=0 / MACRO_DIM=0 / "; no-dim" to skip it.
import AppKit

private final class SpotPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class SpotView: NSView {
    var hole: CGRect?            // view coordinates
    var caption = ""
    var dim: CGFloat = Spotlight.DIM
    var showCaption = false
    var clock: [(String, NSColor)] = []           // the corner clock's lines (ELAPSED, REMAINING / over / unknown, step)
    var bottomInset: CGFloat = 0                  // the Dock and the lock bar: the clock sits above them
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override func draw(_ r: NSRect) {
        let path = NSBezierPath(rect: bounds)
        if let h = hole { path.append(NSBezierPath(roundedRect: h, xRadius: 12, yRadius: 12)); path.windingRule = .evenOdd }
        NSColor(white: 0, alpha: dim).setFill()
        path.fill()
        if let h = hole {
            // a soft edge: three faint rings fading outwards, then the thin orange outline
            for (i, a) in [0.10, 0.06, 0.03].enumerated() {
                let g = NSBezierPath(roundedRect: h.insetBy(dx: -CGFloat(3 + i * 3), dy: -CGFloat(3 + i * 3)), xRadius: CGFloat(14 + i * 3), yRadius: CGFloat(14 + i * 3))
                g.lineWidth = 3; InputLock.ORANGE.withAlphaComponent(a).setStroke(); g.stroke()
            }
            let o = NSBezierPath(roundedRect: h.insetBy(dx: -1, dy: -1), xRadius: 13, yRadius: 13)
            o.lineWidth = 2; InputLock.ORANGE.withAlphaComponent(0.85).setStroke(); o.stroke()
        }
        drawClock()
        guard showCaption, !caption.isEmpty else { return }
        let font = NSFont.systemFont(ofSize: 14, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(white: 1, alpha: 0.88)]
        let s = caption as NSString
        let size = s.size(withAttributes: attrs)
        let w = min(size.width + 28, bounds.width - 40), h = size.height + 12
        var x: CGFloat, y: CGFloat
        if let hl = hole {
            x = hl.midX - w / 2
            y = hl.minY - h - 14                                  // under the hole
            if y < 60 { y = hl.maxY + 14 }                        // no room under it: above
            if y + h > bounds.height - 30 { y = max(60, hl.midY - h / 2) }
        } else { x = bounds.midX - w / 2; y = bounds.midY - h / 2 }
        x = max(20, min(x, bounds.width - w - 20))
        let pill = NSRect(x: x, y: y, width: w, height: h)
        NSColor(white: 0.08, alpha: 0.85).setFill()
        NSBezierPath(roundedRect: pill, xRadius: h / 2, yRadius: h / 2).fill()
        let dot = NSRect(x: pill.minX + 11, y: pill.midY - 3, width: 6, height: 6)
        InputLock.ORANGE.setFill(); NSBezierPath(ovalIn: dot).fill()
        s.draw(with: NSRect(x: pill.minX + 22, y: pill.minY + 6, width: w - 28, height: size.height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
    }
}

extension SpotView {
    /// the corner clock: lower right, above the Dock and the bar; upper right when the hole is there
    func drawClock() {
        guard !clock.isEmpty else { return }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .semibold)
        let sizes = clock.map { ($0.0 as NSString).size(withAttributes: [.font: font]) }
        let lineH = (sizes.map { $0.height }.max() ?? 20) + 4
        let w = (sizes.map { $0.width }.max() ?? 100) + 32, h = lineH * CGFloat(clock.count) + 18
        var box = NSRect(x: bounds.width - w - 28, y: bottomInset + 14, width: w, height: h)
        if let hl = hole, hl.insetBy(dx: -16, dy: -16).intersects(box) { box.origin.y = bounds.height - h - 44 }
        NSColor(white: 0.06, alpha: 0.88).setFill()
        NSBezierPath(roundedRect: box, xRadius: 12, yRadius: 12).fill()
        let o = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        o.lineWidth = 1; InputLock.ORANGE.withAlphaComponent(0.35).setStroke(); o.stroke()
        for (i, line) in clock.enumerated() {
            let y = box.maxY - 9 - lineH * CGFloat(i + 1) + 2
            (line.0 as NSString).draw(at: NSPoint(x: box.minX + 16, y: y), withAttributes: [.font: font, .foregroundColor: line.1])
        }
    }
}

final class Spotlight {
    static let shared = Spotlight()
    static var capturable = ProcessInfo.processInfo.environment["MACRO_SPOT_CAPTURE"] == "1"
    static let FADE: TimeInterval = 0.4, NOTICE: TimeInterval = 2.0, MOVE: TimeInterval = 0.25, DIM: CGFloat = 0.78
    private var panels: [(panel: NSPanel, view: SpotView, frame: NSRect)] = []
    private(set) var active = false
    private let lk = NSLock()
    private var _readyAt = Date.distantPast
    private var _active = false                  // the same as active, readable from any thread
    private var hole: CGRect?                    // global, top-left origin (AX / CG coordinates)
    private var caption = ""
    private var anim: Timer?
    private var standaloneEnd: DispatchWorkItem?
    private(set) var standalone = false          // POST /spotlight without a lock: ends by itself
    private var generation = 0
    // the corner clock (Marko, 13.12.2026: "a countdown ... lower right corner ... time going forward and then backwards going
    // time, estimated time to finish"): ELAPSED from the moment it went dark, REMAINING to the holder's estimate with the clock
    // time it should end, "+m:ss over" in a calm grey when it runs past, "estimate unknown" without one
    private var darkAt = Date()
    private var estEnd: Date?
    private var step = ""
    private var clockTimer: Timer?

    var readyAt: Date { lk.lock(); defer { lk.unlock() }; return _readyAt }
    var isOn: Bool { lk.lock(); defer { lk.unlock() }; return _active }
    /// v77: a holder without the lock's bar draws the dark itself (TakeOver's veil): what is worked on is kept as `hole`, no panel is shown.
    /// It ends with the lock that asked for it.
    private var _keeps = false
    private var keeps: Bool { lk.lock(); defer { lk.unlock() }; return _keeps }
    func keepTarget(_ on: Bool) { lk.lock(); _keeps = on; lk.unlock(); if !active { hole = nil } }
    /// is the target of an action wanted (any thread)
    var follows: Bool { lk.lock(); defer { lk.unlock() }; return _active || _keeps }
    private func setState(_ on: Bool, ready: Date) { lk.lock(); _active = on; _readyAt = ready; lk.unlock() }

    // MARK: on and off (main thread)

    /// the screens go dark (0.4 s); the first action waits for readyAt (2 s after the fade)
    func begin(_ text: String, standalone alone: Bool = false) {
        dispatchPrecondition(condition: .onQueue(.main))
        caption = Spotlight.captionFor(text)
        if active { panels.forEach { $0.view.caption = caption; $0.view.needsDisplay = true }; if !alone { standalone = false; standaloneEnd?.cancel() }; return }
        generation += 1
        active = true; standalone = alone; hole = nil
        setState(true, ready: Date().addingTimeInterval(Spotlight.FADE + Spotlight.NOTICE))
        darkAt = Date(); step = ""
        build()
        updateClock()
        clockTimer?.invalidate()
        clockTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.updateClock() }
        RunLoop.main.add(clockTimer!, forMode: .common)
        NSAnimationContext.runAnimationGroup { c in
            c.duration = Spotlight.FADE
            c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panels.forEach { $0.panel.animator().alphaValue = 1 }
        }
    }
    /// fade out (0.4 s, or 0.15 s when Marko takes over), then `then` (the guard's give-back)
    func end(fast: Bool = false, then: (() -> Void)? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        standaloneEnd?.cancel(); standaloneEnd = nil
        keepTarget(false)
        guard active else { then?(); return }
        active = false; standalone = false
        setState(false, ready: .distantPast)
        anim?.invalidate(); anim = nil
        clockTimer?.invalidate(); clockTimer = nil
        estEnd = nil; step = ""
        let old = panels; panels = []; hole = nil
        let g = generation
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = fast ? 0.15 : Spotlight.FADE
            c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            old.forEach { $0.panel.animator().alphaValue = 0 }
        }, completionHandler: {
            old.forEach { $0.panel.orderOut(nil); $0.panel.close() }
            _ = g
            then?()
        })
    }
    /// the holder's estimate: `seconds` from now (nil or 0 = unknown); `step` e.g. "step 3 of 7"
    func setEstimate(_ seconds: Double?, step st: String? = nil) {
        if let s = seconds { estEnd = s > 0 ? Date().addingTimeInterval(min(s, 7200)) : nil }
        if let st { step = st }
        updateClock()
    }
    /// the lock's own length counts from the moment it went dark (the default estimate)
    func setEstimateFromStart(_ seconds: Double) { if seconds > 0 { estEnd = darkAt.addingTimeInterval(min(seconds, 7200)); updateClock() } }
    static func mmss(_ t: TimeInterval) -> String { let s = max(0, Int(t.rounded(.down))); return String(format: "%d:%02d", s / 60, s % 60) }
    func clockLines() -> [(String, NSColor)] {
        let now = Date()
        let orange = InputLock.ORANGE, grey = NSColor(white: 0.72, alpha: 1)
        var l: [(String, NSColor)] = [("ELAPSED    " + Spotlight.mmss(now.timeIntervalSince(darkAt)), orange)]
        if let e = estEnd {
            let left = e.timeIntervalSince(now)
            let f = DateFormatter(); f.dateFormat = "HH:mm"
            if left >= 0 { l.append(("REMAINING  " + Spotlight.mmss(left) + "   ≈ " + f.string(from: e), orange)) }
            else { l.append(("+" + Spotlight.mmss(-left) + " over   (was ≈ " + f.string(from: e) + ")", grey)) }
        } else { l.append(("estimate unknown", grey)) }
        if !step.isEmpty { l.append((step, grey)) }
        return l
    }
    private func updateClock() {
        guard active else { return }
        let lines = clockLines()
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        _ = top
        for p in panels {
            p.view.clock = lines
            let scr = NSScreen.screens.first { $0.frame == p.frame }
            p.view.bottomInset = (scr.map { $0.visibleFrame.minY - $0.frame.minY } ?? 0) + InputLock.BAR_H + 6
            p.view.needsDisplay = true
        }
    }
    func setCaption(_ text: String) {
        caption = Spotlight.captionFor(text)
        panels.forEach { $0.view.caption = caption; $0.view.needsDisplay = true }
    }
    static func captionFor(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == "working" { return "Claude is working here. Hands off for a moment, please." }
        return "Claude is working here: " + (t.count > 90 ? String(t.prefix(90)) + "…" : t)
    }
    func screensChanged() { if active { let h = hole; build(); panels.forEach { $0.panel.alphaValue = 1 }; if let h { place(h) } } }

    private func build() {
        panels.forEach { $0.panel.orderOut(nil); $0.panel.close() }
        panels = []
        for s in NSScreen.screens {
            let p = SpotPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.title = "Macro Recorder spotlight"
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
            InputLock.overlay(p)
            p.level = NSWindow.Level(rawValue: InputLock.LEVEL.rawValue - 1)      // under the lock bar and its button
            p.ignoresMouseEvents = true
            p.sharingType = Spotlight.capturable ? .readOnly : .none
            p.alphaValue = 0
            let v = SpotView(frame: NSRect(origin: .zero, size: s.frame.size))
            v.caption = caption; v.showCaption = s == (NSScreen.main ?? NSScreen.screens[0])
            p.contentView = v
            p.setFrame(s.frame, display: false)
            p.orderFrontRegardless()
            panels.append((p, v, s.frame))
        }
    }

    // MARK: the hole

    private func place(_ g: CGRect) {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let cocoa = CGRect(x: g.minX, y: top - g.maxY, width: g.width, height: g.height)
        var captionDone = false
        for p in panels {
            let local = CGRect(x: cocoa.minX - p.frame.minX, y: cocoa.minY - p.frame.minY, width: cocoa.width, height: cocoa.height)
            let on = local.intersects(CGRect(origin: .zero, size: p.frame.size))
            p.view.hole = on ? local : nil
            // the caption goes with the hole (the screen that holds its centre), else stays on the main screen
            let holds = p.frame.contains(CGPoint(x: cocoa.midX, y: cocoa.midY))
            p.view.showCaption = holds && !captionDone
            if holds { captionDone = true }
            p.view.needsDisplay = true
        }
        if !captionDone, let m = panels.first(where: { $0.frame == (NSScreen.main ?? NSScreen.screens[0]).frame }) { m.view.showCaption = true }
    }
    /// glide the hole to a rect (global, top-left origin), padded a little
    func moveTo(_ r: CGRect, animated: Bool = true) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard active || keeps, r.width > 0, r.height > 0 else { return }
        let target = r.insetBy(dx: -8, dy: -8)
        if !active { hole = target; return }
        anim?.invalidate(); anim = nil
        guard animated, let from = hole else { hole = target; place(target); return }
        let t0 = Date()
        anim = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] t in
            guard let s = self else { t.invalidate(); return }
            let k = min(1, Date().timeIntervalSince(t0) / Spotlight.MOVE)
            let e = k < 0.5 ? 2 * k * k : 1 - pow(-2 * k + 2, 2) / 2          // ease in-out
            func m(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * CGFloat(e) }
            let cur = CGRect(x: m(from.minX, target.minX), y: m(from.minY, target.minY), width: m(from.width, target.width), height: m(from.height, target.height))
            s.hole = cur; s.place(cur)
            if k >= 1 { t.invalidate(); s.anim = nil }
        }
        RunLoop.main.add(anim!, forMode: .common)
    }

    // MARK: from the worker threads (AXApi, the player)

    /// wait until the 2 s after the fade are over (never on the main thread)
    func waitReady() {
        guard !Thread.isMainThread else { return }
        let left = readyAt.timeIntervalSinceNow
        if left > 0 && left < 5 { Thread.sleep(forTimeInterval: left) }
    }
    /// the hole goes to this rect before the action; returns after the glide (and after the notice time)
    func focusSync(_ r: CGRect) {
        guard follows, r.width >= 1, r.height >= 1 else { return }
        if Thread.isMainThread { moveTo(r); return }
        DispatchQueue.main.async { self.moveTo(r) }      // the hole shows the target during the notice time already
        Thread.sleep(forTimeInterval: Spotlight.MOVE + 0.03)
        waitReady()
    }
    /// a click at a point: the hole goes to the element under it (its own AX frame), else a small box round the point
    func focusPoint(_ p: CGPoint) {
        guard follows else { return }
        var r = CGRect(x: p.x - 60, y: p.y - 24, width: 120, height: 48)
        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &hit) == .success, let h = hit,
           AXApi.pidOf(h) != getpid(), let f = AXApi.frame(h), f.width >= 4, f.height >= 4, f.width <= 900, f.height <= 500, f.contains(p) {
            r = f
        }
        focusSync(r)
    }

    // MARK: the API: POST /spotlight, GET /spotlight (LockServer, off the main thread)

    func api(_ method: String, _ j: [String: Any]) -> ([String: Any], Int) {
        if method == "GET" { return (DispatchQueue.main.sync { status() }, 200) }
        // {"capture": true|false}: the dark panels seen by screen captures or not (tests and screenshots of the spotlight itself)
        if let cap = j["capture"] as? Bool {
            DispatchQueue.main.sync { Spotlight.capturable = cap; self.panels.forEach { $0.panel.sharingType = cap ? .readOnly : .none } }
            if j.count == 1 { return (["ok": true, "capture": cap], 200) }
        }
        if j["off"] as? Bool ?? false {
            DispatchQueue.main.sync { if self.standalone || InputLock.shared.state != .on { self.end() } }
            return (["ok": true, "active": false], 200)
        }
        var rect: CGRect?, what = ""
        if let d = j["rect"] as? [String: Any], let x = (d["x"] as? NSNumber)?.doubleValue, let y = (d["y"] as? NSNumber)?.doubleValue,
           let w = (d["w"] as? NSNumber)?.doubleValue, let h = (d["h"] as? NSNumber)?.doubleValue, w > 0, h > 0 {
            rect = CGRect(x: x, y: y, width: w, height: h); what = "rect"
        } else if let name = j["app"] as? String {
            guard let a = AXApi.app(name) else { return (["ok": false, "error": "not running: " + name], 404) }
            if AXApi.isWhatsApp(a) { return (["ok": false, "error": "refused: the WhatsApp app is never touched (Firefox only)"], 403) }
            let ae = AXUIElementCreateApplication(a.processIdentifier)
            AXUIElementSetMessagingTimeout(ae, 3)
            let q = AXApi.queryOf(j)
            if q["ref"] != nil || AXApi.hasQuery(q) {
                let t = AXApi.target(j, ae)
                guard let e = t.el, let f = AXApi.frame(e) else { return (["ok": false, "error": t.error.isEmpty ? "the element has no frame" : t.error], 404) }
                rect = f; what = "element " + t.ref
            } else if let (w, ref) = AXApi.window(ae, q["window"]), let f = AXApi.frame(w) {
                rect = f; what = "window " + ref
            } else { return (["ok": false, "error": "no window of " + name], 404) }
        }
        let caption = j["caption"] as? String
        let est = (j["estimate"] as? NSNumber)?.doubleValue, stepText = j["step"] as? String
        let secs = min(max((j["seconds"] as? NSNumber)?.doubleValue ?? 30, 1), 300)
        let out: [String: Any] = DispatchQueue.main.sync { () -> [String: Any] in
            if InputLock.shared.state == .on && InputLock.shared.tutorial {      // v55: a tutorial hold is never darkened
                return ["ok": false, "error": "tutorial look: no spotlight, the red ring is on"]
            }
            if !self.active && !self.keeps {
                if !(j["start"] as? Bool ?? true) { return ["ok": false, "error": "the spotlight is off (no guarded run now)"] }
                let lockText: String = InputLock.shared.state == .on ? ((InputLock.shared.status()["text"] as? String) ?? "") : ""
                self.begin(caption ?? lockText, standalone: InputLock.shared.state != .on)
            } else if self.active, let c = caption { self.setCaption(c) }
            if self.standalone {
                self.standaloneEnd?.cancel()
                let w = DispatchWorkItem { [weak self] in if self?.standalone == true { self?.end() } }
                self.standaloneEnd = w
                DispatchQueue.main.asyncAfter(deadline: .now() + secs, execute: w)
            }
            if self.active && (est != nil || stepText != nil) { self.setEstimate(est, step: stepText) }
            if let r = rect { self.moveTo(r) }
            var o = self.status(); o["ok"] = true; o["target"] = what
            return o
        }
        return (out, 200)
    }
    func status() -> [String: Any] {
        var o: [String: Any] = ["active": active, "standalone": standalone, "caption": caption, "screens": panels.count,
                                "ready_in_ms": max(0, Int(readyAt.timeIntervalSinceNow * 1000))]
        if let h = hole { o["hole"] = AXApi.rectJSON(h) }
        if active { o["clock"] = clockLines().map { $0.0 }; o["elapsed"] = Int(Date().timeIntervalSince(darkAt))
                    if let e = estEnd { o["remaining"] = Int(e.timeIntervalSinceNow) } }
        return o
    }
}
