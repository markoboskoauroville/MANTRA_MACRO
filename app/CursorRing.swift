// CursorRing.swift: v55 (22.12.2026), THE TUTORIAL LOOK of the one guard. Marko, 22.12.2026: "for tutorial should be different.
// There should be a circle around the mouse, red circle and that's it. So I know it's tutorial and I'm blocked from touching
// the screen, but it's not blacked out."
//
// The same lock (his keys and clicks blocked, the bar with TAKE OVER), but no dark and no hole: a red ring, 56 pt wide with a
// 4 pt line and no fill, follows the pointer on every screen while the lock is on, and pulses once at each click of the macro.
// A port of MACRO_SKILLS tools/cursor_ring.py. Click-through, above every window, seen by screen recordings (a lesson is filmed).
// InputLock turns it on and off (syncRing), `guard begin|run --tutorial`, GUARD_TUTORIAL=1, POST /lock {tutorial: true}.
import AppKit

private final class RingView: NSView {
    var pulse: CGFloat = 0                       // 1 at the click, 0 when it is over
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override func draw(_ r: NSRect) {
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        func circle(_ radius: CGFloat, _ line: CGFloat, _ alpha: CGFloat) {
            let p = NSBezierPath(ovalIn: NSRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            p.lineWidth = line; CursorRing.RED.withAlphaComponent(alpha).setStroke(); p.stroke()
        }
        circle((CursorRing.WIDTH - CursorRing.LINE) / 2, CursorRing.LINE, 1)
        if pulse > 0 { circle(28 + 10 * (1 - pulse), 3, pulse) }      // a second ring runs outwards and fades
    }
}

/// main thread only
final class CursorRing {
    static let shared = CursorRing()
    static let RED = NSColor(srgbRed: 0.93, green: 0.11, blue: 0.14, alpha: 1)
    static let WIDTH: CGFloat = 56, LINE: CGFloat = 4, PANEL: CGFloat = 80, PULSE: TimeInterval = 0.35
    private var panel: NSPanel?
    private var view: RingView?
    private var timer: Timer?
    private var pulseAt: Date?
    private var pulses = 0
    var isOn: Bool { panel != nil }

    func set(_ on: Bool) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard on != isOn else { return }
        timer?.invalidate(); timer = nil; pulseAt = nil
        guard on else { panel?.orderOut(nil); panel?.close(); panel = nil; view = nil; return }
        let box = NSRect(x: 0, y: 0, width: CursorRing.PANEL, height: CursorRing.PANEL)
        let p = NSPanel(contentRect: box, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = "Macro Recorder ring"
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        InputLock.overlay(p)
        p.level = NSWindow.Level(rawValue: InputLock.LEVEL.rawValue + 1)
        p.ignoresMouseEvents = true
        let v = RingView(frame: box)
        p.contentView = v
        panel = p; view = v
        follow()
        p.orderFrontRegardless()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.follow() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func click() {
        guard isOn else { return }
        pulses += 1; pulseAt = Date()
    }
    private func follow() {
        guard let p = panel, let v = view else { return }
        let m = NSEvent.mouseLocation, half = CursorRing.PANEL / 2
        let o = NSPoint(x: m.x - half, y: m.y - half)
        if p.frame.origin != o { p.setFrameOrigin(o) }
        guard let t = pulseAt else { return }
        let k = Date().timeIntervalSince(t) / CursorRing.PULSE
        v.pulse = k < 1 ? CGFloat(1 - k) : 0
        if k >= 1 { pulseAt = nil }
        v.needsDisplay = true
    }
    func status() -> [String: Any] {
        var o: [String: Any] = ["on": isOn, "pulses": pulses]
        if let p = panel { o["on_screen"] = InputLock.onScreen(p) }
        return o
    }
}
