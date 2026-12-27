// tests/ScreensTests.swift: v65, where the window opens: the rule on made-up screens (app/Screens.swift) and the app's own window
// without showing it. In its own home folder; no engine, no server. TESTS=ScreensTests sh tests/run_editor_tests.sh
import AppKit
@testable import MacroApp

@main struct ScreensTests {
    static func main() {
        guard NSHomeDirectory().contains("editor-test-home") else { print("needs its own home (CFFIXED_USER_HOME)"); exit(2) }
        var bad = 0
        func ok(_ c: Bool, _ w: String) { if !c { bad += 1 }; print((c ? "ok   " : "FAIL ") + w) }
        let benq = Screens.Screen(frame: NSRect(x: 0, y: 0, width: 2560, height: 1440), visible: NSRect(x: 0, y: 0, width: 2560, height: 1415), builtIn: false)
        let mac = Screens.Screen(frame: NSRect(x: 2560, y: 0, width: 1512, height: 982), visible: NSRect(x: 2560, y: 0, width: 1512, height: 950), builtIn: true)
        let new = NSRect(x: 0, y: 0, width: 1250, height: 748), his = NSRect(x: 300, y: 400, width: 1400, height: 900)
        ok(mac.visible.contains(Screens.frame(new, saved: false, on: [benq, mac])), "no saved place: whole on the built-in display, the BenQ being the main one")
        ok(Screens.frame(his, saved: true, on: [benq, mac]) == his, "left on the BenQ: there again")
        ok(mac.visible.contains(Screens.frame(his, saved: true, on: [mac])), "the BenQ unplugged: whole on the built-in display")
        ok(benq.visible.contains(Screens.frame(new, saved: false, on: [benq])), "lid closed: on the screen there is")

        NSApplication.shared.setActivationPolicy(.prohibited)
        let D = UserDefaults.standard, KEY = "NSWindow Frame " + AppDelegate.PLACE
        D.removeObject(forKey: KEY)
        let d = AppDelegate(); d.buildWindow(); d.place()
        let builtIn = NSScreen.screens.first(where: Screens.isBuiltIn) ?? NSScreen.screens[0]
        ok(builtIn.frame.contains(d.window.frame), "the app's window, first opening: \(d.window.frame)")
        let left = d.window.frame.offsetBy(dx: 30, dy: 40); d.window.setFrame(left, display: false); d.window.saveFrame(usingName: AppDelegate.PLACE)
        let s = D.string(forKey: KEY)
        d.place(test: true); ok(d.window.frame != left && D.string(forKey: KEY) == s, "a test's opening: elsewhere, his place not written over")
        d.place(); ok(d.window.frame == left, "his next opening: where he left it, \(left) saved \(s ?? "-") now \(d.window.frame)")
        d.place(test: true); let t = d.window.frame; d.windowWillMove(Notification(name: NSWindow.willMoveNotification))
        ok(d.window.frameAutosaveName == AppDelegate.PLACE && d.window.frame == t && D.string(forKey: KEY) != s, "a test's window dragged by hand becomes his")
        D.removeObject(forKey: KEY)
        print(bad == 0 ? "ALL OK" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
    }
}
