// AXGuard.swift (v80, 2.1.2027): which writes /ax and the AX script commands refuse in security dialogs, password dialogs and
// permission questions. Pure: no app, no window. Tests: sh tests/run_axguard_tests.sh
// v80 (2.1.2027): a button in a permission question of macOS (UserNotificationCenter: "Allow ... to find devices
// on local networks?") may be pressed. Nothing else changed: passwords, sign-ins and the privacy settings stay refused.
import Foundation

enum AXGuard {
    /// the process that shows the permission questions; by its bundle id, whole, never by a name that only looks like it
    static func isQuestion(_ bundle: String) -> Bool { bundle.lowercased() == "com.apple.usernotificationcenter" }

    static let SECURITY_APPS: [String] = ["securityagent", "coreautha", "usernotificationcenter", "universalaccessauthwarn",
        "coreservicesuiagent", "localauthentication", "keychain access", "keychainaccess", "passwords", "1password", "bitwarden",
        "screentime", "tccd", "authorizationhost", "installer"]
    static let SETTINGS_PAGES = ["privacy", "security", "password", "users & groups", "login", "touch id", "lock screen"]

    /// by the app: the reason a write must not happen there, else nil
    static func refuseApp(bundle: String, name: String, windowTitles: [String], verb: String, action: String) -> String? {
        if isQuestion(bundle) {          // the dialog itself is judged in refusePress, once the button is known
            if verb == "press" || (verb == "act" && action == "AXPress") { return nil }
            return "refused: in a permission question only a button may be pressed"
        }
        let b = bundle.lowercased(), n = name.lowercased()
        for s in SECURITY_APPS where b.contains(s.replacingOccurrences(of: " ", with: "")) || n.contains(s) {
            return "refused: \(name) is a security, password or permission dialog; Marko answers those himself"
        }
        if b == "com.apple.systempreferences" || b == "com.apple.settings" || n == "system settings" {
            for t in windowTitles.map({ $0.lowercased() }) where SETTINGS_PAGES.contains(where: { t.contains($0) }) {
                return "refused: System Settings is on \"\(t)\"; permissions and passwords are Marko's"
            }
        }
        return nil
    }

    struct Info { let role: String, subrole: String, text: String }
    struct Dialog { var text = "", secure = false, whole = true }

    /// a dialog read from its window down: its words, whether it has a password field, whether it was read to its end
    static func scan<T>(_ root: T, limit: Int = 2000, kids: (T) -> [T], info: (T) -> Info) -> Dialog {
        var d = Dialog(), words: [String] = [], stack = [root], seen = 0
        while let e = stack.popLast() {
            seen += 1
            if seen > limit { d.whole = false; break }
            let i = info(e)
            if i.role.isEmpty { d.whole = false }                // gone, or it did not answer
            if i.role == "AXSecureTextField" || i.subrole == "AXSecureTextField" { d.secure = true }
            else if i.role == "AXStaticText" && !i.text.isEmpty { words.append(i.text) }
            stack.append(contentsOf: kids(e).reversed())
        }
        d.text = words.joined(separator: " ")
        return d
    }

    /// by the dialog, right before the press: the reason, else nil
    static func refusePress(role: String, _ d: Dialog) -> String? {
        if d.secure { return "refused: this dialog has a password field; passwords are never answered here" }
        if !d.whole { return "refused: the permission question could not be read to its end" }
        if d.text.isEmpty { return "refused: the permission question shows no text" }
        if role != "AXButton" { return "refused: in a permission question only a button may be pressed" }
        return nil
    }
}
