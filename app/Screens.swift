// Screens.swift (one module, the same file in Mantra Browser and Coordinator): where a window opens. Two rules of Marko's:
// 22.12.2026: a new window opens on the MacBook Pro's own screen. 23.12.2026: "When I open the window and put it on BenQ so I
// work, you are taking my window ... You don't grab my windows." So the built-in screen is only for the very first opening;
// after that the place he gave it wins, on any screen, and a window that is on the screen is never moved.
import AppKit

enum Screens {
    struct Screen { let frame: NSRect, visible: NSRect, builtIn: Bool }

    /// `saved`: he has had this window before, `f` is where he left it. It stays exactly there while any part of it is on a
    /// screen; when its screen is gone it comes to the nearest one, fitted. Not saved: the middle of the built-in screen,
    /// fitted (lid closed: the first screen). `screens` as in NSScreen.screens.
    static func frame(_ f: NSRect, saved: Bool, on screens: [Screen]) -> NSRect {
        if saved && screens.contains(where: { $0.frame.intersects(f) }) { return f }
        let near = screens.min { away(f, $0.frame) < away(f, $1.frame) }
        guard let to = saved ? near : (screens.first { $0.builtIn } ?? screens.first) else { return f }
        let v = to.visible
        var r = f
        r.size.width = min(f.width, v.width); r.size.height = min(f.height, v.height)
        if !saved { r.origin = NSPoint(x: v.midX - r.width / 2, y: v.midY - r.height / 2) }
        r.origin.x = max(v.minX, min(v.maxX - r.width, r.origin.x))
        r.origin.y = max(v.minY, min(v.maxY - r.height, r.origin.y))
        return r
    }

    /// The gap between two rectangles, squared.
    private static func away(_ a: NSRect, _ b: NSRect) -> CGFloat {
        let x = max(0, a.minX - b.maxX, b.minX - a.maxX), y = max(0, a.minY - b.maxY, b.minY - a.maxY)
        return x * x + y * y
    }

    static func isBuiltIn(_ sc: NSScreen) -> Bool {
        guard let n = sc.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
        return CGDisplayIsBuiltin(CGDirectDisplayID(n.uint32Value)) != 0
    }

    private static func fitted(_ f: NSRect, saved: Bool) -> NSRect {
        frame(f, saved: saved, on: NSScreen.screens.map { Screen(frame: $0.frame, visible: $0.visibleFrame, builtIn: isBuiltIn($0)) })
    }

    private static func put(_ w: NSWindow, saved: Bool) {
        let f = fitted(w.frame, saved: saved)
        if f != w.frame { w.setFrame(f, display: true) }
    }

    /// The place saved under `name`, read by hand: setFrameUsingName carries a place on the second screen over to the main one
    /// while the window is not shown (measured 27.12.2026: left on the MacBook, back on the BenQ).
    static func savedFrame(_ name: String) -> NSRect? {
        guard !name.isEmpty, let s = UserDefaults.standard.string(forKey: "NSWindow Frame " + name) else { return nil }
        let n = s.split(separator: " ").compactMap { Double($0) }
        return n.count >= 4 && n[2] > 0 && n[3] > 0 ? NSRect(x: n[0], y: n[1], width: n[2], height: n[3]) : nil
    }

    /// From here on the window's place is remembered under `name`; the window stands at `f` (the name alone would move it too).
    static func keep(_ w: NSWindow, at f: NSRect, name: String) {
        w.setFrameAutosaveName(name)
        if w.frame != f { w.setFrame(f, display: true) }
    }

    /// When the window is built or comes up again: his saved place, or the built-in screen when there is none. Remembers it from
    /// here on. An empty name: the built-in screen, nothing remembered (a test's window).
    static func open(_ w: NSWindow, name: String) {
        let his = savedFrame(name)
        w.setFrameAutosaveName("")               // or the move below is written down under the old name
        keep(w, at: fitted(his ?? w.frame, saved: his != nil), name: name)
    }

    /// Before every show. On the screen or in the Dock: hands off. Closed before: only a place whose screen is gone changes.
    static func beforeShow(_ w: NSWindow) {
        if !w.isVisible && !w.isMiniaturized { put(w, saved: true) }
    }
}
