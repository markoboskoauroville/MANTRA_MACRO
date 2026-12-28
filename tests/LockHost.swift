// v77: the input lock, its bar, its spotlight and its routes alone, on a port and in a home of their own (CFFIXED_USER_HOME), so a
// test can hold them while the installed app runs. No engine, no hotkey, no window. tests/test_no_bar.py builds, starts and ends it.
import AppKit
@testable import MacroApp

@main struct Host {
    static func main() {
        guard let p = ProcessInfo.processInfo.environment["LOCKHOST_PORT"].flatMap({ UInt16($0) }), p != 8829,
              NSHomeDirectory() != String(cString: getpwuid(getuid()).pointee.pw_dir) else { print("a port and a home of its own"); exit(2) }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        InputLock.shared.startupCheck()
        LockServer.PORT = p
        LockServer.shared.start()
        // the test that started it is gone: nothing may stay held
        let parent = getppid()
        let t = Timer(timeInterval: 0.5, repeats: true) { _ in if getppid() != parent { exit(0) } }
        RunLoop.main.add(t, forMode: .common)
        // "click x y": what MacHost.click asks of the spotlight before it clicks, without the click
        DispatchQueue.global().async {
            while let l = readLine() {
                let a = l.split(separator: " ").compactMap { Double($0) }
                if a.count == 2 { Spotlight.shared.focusPoint(CGPoint(x: a[0], y: a[1])); print("shown"); fflush(stdout) }
            }
        }
        print("up \(AXIsProcessTrusted())"); fflush(stdout)
        app.run()
    }
}
