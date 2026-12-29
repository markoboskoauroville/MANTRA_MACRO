// The watcher of the notification pop-ups alone (app/NoticeWatch.swift), beside the installed app: no engine, no door, no window.
// NoticeHost <log file> <only pop-ups with this text>; "on", "off", "status" on stdin. tests/test_notices.py builds, starts and ends it.
import AppKit

@main struct Host {
    static func main() {
        let a = CommandLine.arguments
        guard a.count == 3, !a[2].isEmpty else { print("a log file and a text of its own"); exit(2) }
        let w = NoticeWatch.shared
        w.log = a[1]; w.only = a[2]
        print("up \(AXIsProcessTrusted())"); fflush(stdout)
        DispatchQueue.global().async {
            while let l = readLine() {
                if l == "on" || l == "off" { w.set(l == "on") }
                let d = try! JSONSerialization.data(withJSONObject: w.status())
                print(String(decoding: d, as: UTF8.self)); fflush(stdout)
            }
            exit(0)          // the test is gone
        }
        RunLoop.main.run()
    }
}
