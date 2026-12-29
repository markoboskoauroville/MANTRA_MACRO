// NPW Notice Test: a small app that raises notifications of its own and writes down which action each one received.
// --log <file> --ask            the permission question of macOS (Allow / Don't Allow); the answer is written
// --log <file> --post <title>   a notification with two buttons (and Close, which is told too)
import AppKit
import UserNotifications

final class D: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let a = CommandLine.arguments
    func arg(_ n: String) -> String? { a.firstIndex(of: n).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
    func say(_ s: String) {
        let p = arg("--log")!
        if !FileManager.default.fileExists(atPath: p) { FileManager.default.createFile(atPath: p, contents: nil) }
        let h = FileHandle(forWritingAtPath: p)!; h.seekToEndOfFile(); h.write(Data((s + "\n").utf8)); try? h.close()
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        let c = UNUserNotificationCenter.current(); c.delegate = self
        c.getNotificationSettings { s in
            self.say("status \(s.authorizationStatus.rawValue) style \(s.alertStyle.rawValue)")
            if self.a.contains("--ask") { c.requestAuthorization(options: [.alert]) { ok, _ in self.say("answer \(ok)") } }
            guard let t = self.arg("--post") else { return }
            c.setNotificationCategories([UNNotificationCategory(identifier: "two", actions: [
                UNNotificationAction(identifier: "FIRST", title: "First"), UNNotificationAction(identifier: "SECOND", title: "Second")],
                intentIdentifiers: [], options: [.customDismissAction])])
            let m = UNMutableNotificationContent(); m.title = t; m.body = "two buttons"; m.categoryIdentifier = "two"
            c.add(UNNotificationRequest(identifier: UUID().uuidString, content: m, trigger: nil)) { self.say("posted \($0.map { "\($0)" } ?? "ok")") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(0) }
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler h: @escaping (UNNotificationPresentationOptions) -> Void) { h([.banner, .list]) }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler h: @escaping () -> Void) {
        say("action \(r.actionIdentifier)"); h()
    }
}

@main struct Main {
    static func main() { let d = D(); NSApplication.shared.delegate = d; NSApplication.shared.setActivationPolicy(.accessory); NSApplication.shared.run() }
}
