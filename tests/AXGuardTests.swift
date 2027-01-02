// v80: the writes /ax refuses (app/AXGuard.swift), with fake dialogs. Run: sh tests/run_axguard_tests.sh
import Foundation

final class Node {
    let role: String, subrole: String, text: String, kids: [Node]
    init(_ role: String, _ text: String = "", sub: String = "", _ kids: [Node] = []) { self.role = role; self.text = text; subrole = sub; self.kids = kids }
}

@main enum AXGuardTests {
    static var bad = 0
    static func check(_ ok: Bool, _ what: String, _ got: Any? = nil) { print((ok ? "ok    " : "FAIL  ") + what + (ok ? "" : "  got \(got ?? "nil")")); if !ok { bad += 1 } }
    static func scan(_ n: Node, limit: Int = 2000) -> AXGuard.Dialog {
        AXGuard.scan(n, limit: limit, kids: { $0.kids }, info: { .init(role: $0.role, subrole: $0.subrole, text: $0.text) })
    }
    static let UNC = "com.apple.UserNotificationCenter"
    static func app(_ b: String, _ n: String, _ titles: [String] = [], verb: String = "press", action: String = "AXPress") -> String? {
        AXGuard.refuseApp(bundle: b, name: n, windowTitles: titles, verb: verb, action: action)
    }

    static func main() {
        let allow = Node("AXButton", "Allow"), dont = Node("AXButton", "Don’t Allow")
        let words = Node("AXStaticText", "Allow “Example” to find devices on local networks?")
        let question = scan(Node("AXWindow", "", sub: "AXDialog", [Node("AXGroup", "", [words]), dont, allow]))

        // the permission question: a press passes, both rules
        check(app(UNC, "UserNotificationCenter") == nil, "permission question: press passes", app(UNC, "UserNotificationCenter"))
        check(app(UNC, "UserNotificationCenter", verb: "act") == nil, "permission question: act AXPress passes")
        check(AXGuard.refusePress(role: "AXButton", question) == nil, "Allow, no password field: passes", AXGuard.refusePress(role: "AXButton", question))
        check(question.text.contains("find devices on local networks") && question.text.contains("Allow"), "the dialog's text is there for the log", question.text)

        // anything else in it does not
        for v in ["set", "type", "focus", "menu", "window"] { check(app(UNC, "UserNotificationCenter", verb: v) != nil, "permission question: \(v) is refused") }
        check(app(UNC, "UserNotificationCenter", verb: "act", action: "AXShowMenu") != nil, "permission question: another action is refused")
        check(AXGuard.refusePress(role: "AXCheckBox", question) != nil, "permission question: only a button")

        // a password field, at any depth, by role or by subrole; a dialog that could not be read to its end
        for f in [Node("AXSecureTextField"), Node("AXTextField", "", sub: "AXSecureTextField")] {
            let d = scan(Node("AXWindow", "", [Node("AXGroup", "", [Node("AXGroup", "", [f])]), allow]))
            check(AXGuard.refusePress(role: "AXButton", d)?.contains("password") == true, "a password field in the dialog: refused", AXGuard.refusePress(role: "AXButton", d))
        }
        check(AXGuard.refusePress(role: "AXButton", scan(Node("AXWindow", "", [words, dont, allow]), limit: 2)) != nil, "not read to its end: refused")
        check(AXGuard.refusePress(role: "AXButton", scan(Node("AXWindow", "", [Node(""), allow]))) != nil, "an element that does not answer: refused")
        check(AXGuard.refusePress(role: "AXButton", scan(Node("AXWindow", "", [allow]))) != nil, "a dialog without words: refused (nothing to log)")

        // every name that stays
        let stay: [(String, String)] = [("com.apple.SecurityAgent", "SecurityAgent"), ("com.apple.coreautha", "coreautha"),
            ("com.apple.LocalAuthentication.UIAgent", "LocalAuthenticationRemoteService"), ("com.apple.keychainaccess", "Keychain Access"),
            ("com.apple.Passwords", "Passwords"), ("com.1password.1password", "1Password"), ("com.bitwarden.desktop", "Bitwarden"),
            ("com.apple.authorizationhost", "authorizationhost"), ("com.apple.installer", "Installer"), ("com.apple.tccd", "tccd"),
            ("com.apple.coreservices.uiagent", "CoreServicesUIAgent"), ("com.apple.accessibility.universalAccessAuthWarn", "universalAccessAuthWarn"),
            ("com.apple.ScreenTimeAgent", "ScreenTimeAgent")]
        for (b, n) in stay { for v in ["press", "act", "set", "type", "focus", "menu", "window"] { check(app(b, n, verb: v) != nil, "\(n): \(v) stays refused") } }
        check(app("com.example.fake", "UserNotificationCenter") != nil, "another program with that name: refused")
        check(app("com.example.usernotificationcenter", "x") != nil, "a bundle id that only contains it: refused")

        for t in ["Privacy & Security", "Passwords", "Touch ID & Password", "Users & Groups", "Login Items", "Lock Screen"] {
            check(app("com.apple.systempreferences", "System Settings", [t]) != nil, "System Settings on \(t): refused")
        }
        check(app("com.apple.systempreferences", "System Settings", ["Displays"]) == nil, "System Settings on Displays: as before")
        check(app("com.apple.TextEdit", "TextEdit", ["Untitled"], verb: "type") == nil, "an ordinary app: as before")

        // v81: the inbox verb ax-press takes its answer from pressWay
        func way(_ b: String, _ n: String, _ t: [String] = []) -> AXGuard.Press { AXGuard.pressWay(bundle: b, name: n, windowTitles: t) }
        func no(_ w: AXGuard.Press) -> Bool { if case .refused(let why) = w { return why.hasPrefix("refused: ") }; return false }
        for (b, n) in stay { check(no(way(b, n)), "ax-press, \(n): refused", way(b, n)) }
        check(way(UNC, "UserNotificationCenter") == .question, "ax-press, permission question: judged as a question", way(UNC, "UserNotificationCenter"))
        check(no(way("com.example.fake", "UserNotificationCenter")), "ax-press, another program with that name: refused")
        check(no(way("com.apple.systempreferences", "System Settings", ["Privacy & Security"])), "ax-press, System Settings on Privacy & Security: refused")
        check(way("com.apple.systempreferences", "System Settings", ["Displays"]) == .plain, "ax-press, System Settings on Displays: pressed")
        check(no(way("net.whatsapp.WhatsApp", "WhatsApp")), "ax-press, the WhatsApp app: refused")
        check(way("com.apple.TextEdit", "TextEdit", ["Passwords"]) == .plain, "ax-press, an ordinary app: pressed")
        check(AXGuard.isSecure(role: "AXTextField", subrole: "AXSecureTextField") && AXGuard.isSecure(role: "AXSecureTextField", subrole: ""), "a password field, by role or by subrole")
        check(!AXGuard.isSecure(role: "AXTextField", subrole: ""), "an ordinary field is not one")

        // v82: ax-focus-end (focus), AXClick (press) and MenuSelect (menu) take their answer from the same rules, by verb
        for (b, n) in stay { for v in ["focus", "press", "menu"] { check(no(AXGuard.way(bundle: b, name: n, windowTitles: [], verb: v)), "way, \(n): \(v) refused") } }
        for v in ["focus", "press", "menu"] {
            check(no(AXGuard.way(bundle: "net.whatsapp.WhatsApp", name: "WhatsApp", windowTitles: [], verb: v)), "way, the WhatsApp app: \(v) refused")
            check(no(AXGuard.way(bundle: "com.apple.systempreferences", name: "System Settings", windowTitles: ["Privacy & Security"], verb: v)), "way, System Settings on Privacy & Security: \(v) refused")
            check(AXGuard.way(bundle: "com.apple.systempreferences", name: "System Settings", windowTitles: ["Displays"], verb: v) == .plain, "way, System Settings on Displays: \(v) passes")
            for (b, n) in [("com.google.Chrome", "Google Chrome"), ("com.anthropic.claudefordesktop", "Claude"), ("com.blackmagic-design.DaVinciResolve", "DaVinci Resolve")] {
                check(AXGuard.way(bundle: b, name: n, windowTitles: ["Passwords"], verb: v) == .plain, "way, \(n): \(v) passes, as the stored macros need")
            }
        }
        check(AXGuard.way(bundle: UNC, name: "UserNotificationCenter", windowTitles: [], verb: "press") == .question, "way, permission question: a press is judged as a question")
        for v in ["focus", "menu"] { check(no(AXGuard.way(bundle: UNC, name: "UserNotificationCenter", windowTitles: [], verb: v)), "way, permission question: \(v) refused") }

        print(bad == 0 ? "ALL PASS" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
    }
}
