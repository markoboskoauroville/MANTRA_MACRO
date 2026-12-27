// FunctionKeys.swift (v45, 30.11.2026): the Mac's top row of keys as macro actions, and keys replaced by them.
// Marko, 30.11.2026: "have the whole row of functions available as macros, which means I can define a hotkey, choose the
// function, and then it is going to change ... I'm missing actually one switch for macro. It means auto-run."
//
// FnRow      the functions of the top row (FnKey "keyboard-light-up" in a script, `macro fn keyboard-light-up`), and the
//            forms a top-row key arrives in: a plain F key (keyDown 122 for F1), or its media form (Fn+F1 in his
//            "standard F keys" mode: a system-defined event NX_KEYTYPE_BRIGHTNESS_DOWN, or keyDown 145 on some keyboards).
// KeyRemap   one active event tap for the keys a macro replaces. Only an exact match (key + ctrl/alt/shift/cmd) is
//            swallowed, its key-up too; everything else passes untouched, the macro's own posts (MACRO_MARK) pass, and a
//            tap the system disabled is enabled again. Nothing is left behind: quit or crash and the keys are the Mac's
//            again (no hidutil mapping, nothing persistent).
import AppKit
import ApplicationServices
import CoreGraphics

/// one thing the top row of keys does; step = it repeats while the key is held
struct FnFunction { let id: String; let label: String; let step: Bool }

/// a top-row key as it arrives: the system-defined key types (NX_KEYTYPE_*) and/or keyDown codes
struct FnKeyForm { let name: String; let label: String; let row: String; let sys: [Int]; let codes: [Int]; let step: Bool }

enum FnRow {
    static let FUNCTIONS: [FnFunction] = [
        FnFunction(id: "brightness-down", label: "Display brightness down", step: true),
        FnFunction(id: "brightness-up", label: "Display brightness up", step: true),
        FnFunction(id: "screen-brightness-down", label: "Mac screen brightness down", step: true),
        FnFunction(id: "screen-brightness-up", label: "Mac screen brightness up", step: true),
        FnFunction(id: "external-brightness-down", label: "External monitor brightness down", step: true),
        FnFunction(id: "external-brightness-up", label: "External monitor brightness up", step: true),
        FnFunction(id: "keyboard-light-down", label: "Keyboard backlight down", step: true),
        FnFunction(id: "keyboard-light-up", label: "Keyboard backlight up", step: true),
        FnFunction(id: "night", label: "Night: screens dark, keyboard light at its minimum (again = back)", step: false),
        FnFunction(id: "keyboard-light-max", label: "Keyboard backlight full", step: false),
        FnFunction(id: "keyboard-light-off", label: "Keyboard backlight off", step: false),
        FnFunction(id: "mission-control", label: "Mission Control", step: false),
        FnFunction(id: "launchpad", label: "Launchpad", step: false),
        FnFunction(id: "spotlight", label: "Spotlight", step: false),
        FnFunction(id: "dictation", label: "Dictation", step: false),
        FnFunction(id: "do-not-disturb", label: "Do Not Disturb", step: false),
        FnFunction(id: "previous", label: "Previous track", step: false),
        FnFunction(id: "play-pause", label: "Play / pause", step: false),
        FnFunction(id: "next", label: "Next track", step: false),
        FnFunction(id: "mute", label: "Mute", step: false),
        FnFunction(id: "volume-down", label: "Volume down", step: true),
        FnFunction(id: "volume-up", label: "Volume up", step: true),
    ]
    static func function(_ id: String) -> FnFunction? { let l = id.lowercased(); return FUNCTIONS.first { $0.id == l } }
    static var idList: String { FUNCTIONS.map { $0.id }.joined(separator: ", ") }

    // the media forms of the keys; the F keys themselves are the plain names f1 … f12 (KeyMap)
    static let KEYS: [FnKeyForm] = [
        FnKeyForm(name: "brightness-down-key", label: "Brightness − key", row: "F1", sys: [3], codes: [145], step: true),
        FnKeyForm(name: "brightness-up-key", label: "Brightness + key", row: "F2", sys: [2], codes: [144], step: true),
        FnKeyForm(name: "mission-control-key", label: "Mission Control key", row: "F3", sys: [], codes: [160], step: false),
        FnKeyForm(name: "spotlight-key", label: "Spotlight key", row: "F4", sys: [], codes: [177], step: false),
        FnKeyForm(name: "launchpad-key", label: "Launchpad key", row: "F4", sys: [], codes: [131], step: false),
        FnKeyForm(name: "dictation-key", label: "Dictation key", row: "F5", sys: [], codes: [176], step: false),
        FnKeyForm(name: "do-not-disturb-key", label: "Do Not Disturb key", row: "F6", sys: [], codes: [178], step: false),
        FnKeyForm(name: "keyboard-light-down-key", label: "Keyboard light − key", row: "F5", sys: [22], codes: [], step: true),
        FnKeyForm(name: "keyboard-light-up-key", label: "Keyboard light + key", row: "F6", sys: [21], codes: [], step: true),
        FnKeyForm(name: "previous-key", label: "Previous key ⏮", row: "F7", sys: [18, 20], codes: [], step: false),
        FnKeyForm(name: "play-pause-key", label: "Play / pause key ⏯", row: "F8", sys: [16], codes: [], step: false),
        FnKeyForm(name: "next-key", label: "Next key ⏭", row: "F9", sys: [17, 19], codes: [], step: false),
        FnKeyForm(name: "mute-key", label: "Mute key", row: "F10", sys: [7], codes: [], step: false),
        FnKeyForm(name: "volume-down-key", label: "Volume − key", row: "F11", sys: [1], codes: [], step: true),
        FnKeyForm(name: "volume-up-key", label: "Volume + key", row: "F12", sys: [0], codes: [], step: true),
    ]
    static func keyForm(_ name: String) -> FnKeyForm? { KEYS.first { $0.name == name } }
    /// his keyboard setting "Use F1, F2, etc. keys as standard function keys" (com.apple.keyboard.fnState)
    static var standardF: Bool { UserDefaults.standard.bool(forKey: "com.apple.keyboard.fnState") }
    /// "Brightness − key (Fn+F1)" in his mode, "Brightness − key (F1 alone)" in Apple's default
    static func keyFormLabel(_ f: FnKeyForm) -> String { f.label + " (" + (standardF ? "Fn+" + f.row : f.row + " alone") + ")" }
    /// a key a macro may take through the tap: an F key, a media form, or any key with ctrl, alt or cmd (a plain letter would eat his typing)
    static func safeTrigger(_ mods: [String], _ key: String) -> Bool {
        if keyForm(key) != nil { return true }
        if key.hasPrefix("f"), Int(key.dropFirst()) != nil { return true }
        return mods.contains("ctrl") || mods.contains("alt") || mods.contains("cmd")
    }

    /// the functions of a macro that is nothing but FnKey lines (comments and blank lines allowed); nil for any other macro.
    /// Such a macro is a key replacement: done at once, no input lock, no PLAY note, repeated while its key is held.
    static func functionsOnly(_ text: String?) -> [String]? {
        guard let text = text else { return nil }
        var out: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l.hasPrefix(";") { continue }
            guard let r = l.range(of: #"^(?i:fnkey)\s*\(?\s*"([A-Za-z-]+)"\s*\)?\s*(;.*)?$"#, options: .regularExpression) else { return nil }
            let inner = String(l[r])
            guard let q1 = inner.firstIndex(of: "\""), let q2 = inner[inner.index(after: q1)...].firstIndex(of: "\"") else { return nil }
            let id = String(inner[inner.index(after: q1)..<q2]).lowercased()
            guard function(id) != nil else { return nil }
            out.append(id)
        }
        return out.isEmpty ? nil : out
    }

    // MARK: doing it

    /// does the function; returns a short line of what happened (any thread)
    @discardableResult static func perform(_ id: String) -> String {
        switch id.lowercased() {
        case "brightness-down": postAux(3); return "display brightness down"
        case "brightness-up": postAux(2); return "display brightness up"
        case "screen-brightness-down": return screen(MacScreen.step(-1.0 / 16), "Mac screen")
        case "screen-brightness-up": return screen(MacScreen.step(1.0 / 16), "Mac screen")
        case "external-brightness-down": return external(-1)
        case "external-brightness-up": return external(1)
        case "keyboard-light-down": return light(MacBacklight.step(-1.0 / 16))
        case "keyboard-light-up": return light(MacBacklight.step(1.0 / 16))
        case "night": return Night.toggle()
        case "keyboard-light-max": return light(MacBacklight.set(1))
        case "keyboard-light-off": return light(MacBacklight.set(0))
        case "mission-control": open("/System/Applications/Mission Control.app"); return "Mission Control"
        case "launchpad": open("/System/Applications/Launchpad.app"); return "Launchpad"
        case "spotlight":
            // his own Spotlight chord (System Settings → Keyboard Shortcuts; on this Mac ⌃Space), ⌘Space when none is set
            if !symbolic(64) { postKey(49, [.maskCommand]) }
            return "Spotlight"
        case "dictation": postKey(176, [.maskSecondaryFn]); return "Dictation"
        case "do-not-disturb": postKey(178, [.maskSecondaryFn]); return "Do Not Disturb"
        case "previous": postAux(18); return "previous track"
        case "play-pause": postAux(16); return "play / pause"
        case "next": postAux(17); return "next track"
        case "mute": postAux(7); return "mute"
        case "volume-down": postAux(1); return "volume down"
        case "volume-up": postAux(0); return "volume up"
        default: return "no function " + id
        }
    }
    /// a screen level (0...1 for the Mac, 0...100 for the external one) as a short line and a grey note
    private static func screen(_ v: Float?, _ name: String) -> String {
        guard let v = v else { return "no " + name + " brightness answer (DisplayServices)" }
        let t = name + " brightness \(Int((name == "Mac screen" ? v * 100 : v).rounded())) %"
        Engine.shared.say(t, GREYC, 0.9)
        return t
    }
    /// the external monitors; no monitor = nothing, and the key is still taken (it never falls through to the Mac screen)
    private static func external(_ dir: Int) -> String {
        guard let t = ExternalScreen.step(dir) else { return "no external monitor attached: nothing changed" }
        if t.contains("does not answer") || t.contains("refused") || t.contains("not installed") { RunLog.shared.add(["event": "external_brightness", "note": t]) }
        Engine.shared.say(t, GREYC, 0.9)
        return t
    }
    private static func light(_ v: Float?) -> String {
        guard let v = v else { return "no keyboard backlight on this Mac" }
        let t = "keyboard light \(Int((v * 100).rounded())) %"
        Engine.shared.say(t, GREYC, 0.9)
        return t
    }
    private static func open(_ path: String) { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
    /// a media key (NX_SYSDEFINED, subtype 8, NX_KEYTYPE_*), down and up, marked so our own tap lets it through
    static func postAux(_ key: Int) {
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            guard let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                              modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                                              timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                              data1: (key << 16) | (state << 8), data2: -1),
                  let cg = ev.cgEvent else { continue }
            cg.markedPost()
        }
    }
    static func postKey(_ code: Int, _ flags: CGEventFlags) {
        for down in [true, false] {
            guard let ev = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down) else { continue }
            ev.flags = flags
            ev.markedPost()
        }
    }
    /// presses the chord of a macOS shortcut (com.apple.symbolichotkeys), when it is on and has a key
    static func symbolic(_ n: Int) -> Bool {
        guard let all = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys"),
              let e = all[String(n)] as? [String: Any], (e["enabled"] as? Bool) ?? ((e["enabled"] as? Int) == 1),
              let v = e["value"] as? [String: Any], let p = v["parameters"] as? [Any], p.count >= 3 else { return false }
        func num(_ x: Any) -> Int? { (x as? Int) ?? (x as? NSNumber)?.intValue ?? Int("\(x)") }
        guard let code = num(p[1]), let fl = num(p[2]), code != 65535 else { return false }
        postKey(code, CGEventFlags(rawValue: UInt64(fl)))
        return true
    }

    // MARK: who else listens (conflicts are said, never stolen in silence)

    /// the other apps with an active tap on the media keys (BetterDisplay, SoundSource, G815 Lights ...)
    static func otherMediaListeners() -> [String] {
        var n: UInt32 = 0
        guard CGGetEventTapList(0, nil, &n) == .success, n > 0 else { return [] }
        var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n))
        let cap = n
        guard CGGetEventTapList(cap, &list, &n) == .success else { return [] }
        let me = getpid()
        var names = Set<String>()
        for t in list.prefix(Int(n)) where t.enabled && t.options == .defaultTap && t.tappingProcess != me && (t.eventsOfInterest & (1 << 14)) != 0 {
            names.insert(NSRunningApplication(processIdentifier: t.tappingProcess)?.localizedName ?? "process \(t.tappingProcess)")
        }
        return names.sorted()
    }
    /// what this key already means elsewhere on this Mac; empty when nothing is known
    static func conflicts(_ mods: [String], _ key: String) -> [String] {
        var out: [String] = []
        if mods.isEmpty, key.hasPrefix("f") {
            let vox = UserDefaults(suiteName: "com.mantra.voicetotext")
            let en = (vox?.string(forKey: "hotkey") ?? "F1").lowercased(), hr = (vox?.string(forKey: "hotkeyHR") ?? "F2").lowercased()
            if has("/Applications/Vox to Txt (Mantra).app") {
                if key == en { out.append(key.uppercased() + " is the talk key of Vox to Txt (English): it will no longer reach it") }
                if key == hr { out.append(key.uppercased() + " is the Croatian talk key of Vox to Txt: it will no longer reach it") }
            }
            if key == "f1", NSWorkspace.shared.runningApplications.contains(where: { ($0.localizedName ?? "").hasPrefix("Speechify") }) {
                out.append("F1 also starts Speechify's dictation while it runs")
            }
        }
        if let f = keyForm(key) {
            let others = otherMediaListeners()
            if !others.isEmpty {
                out.append(others.joined(separator: ", ") + " also listen to the media keys (BetterDisplay: brightness, SoundSource: volume); Macro Recorder goes first and takes the key back when apps start or screens change")
            }
            if mods.contains("ctrl") && (f.name == "volume-down-key" || f.name == "volume-up-key") {
                out.append("G815 Lights uses Ctrl + the volume wheel for the MacBook keyboard light")
            }
        }
        return out
    }
}

/// the MacBook's built-in keyboard backlight through the private CoreBrightness KeyboardBrightnessClient
/// (brightnessForKeyboard: / setBrightness:forKeyboard:, 0...1); G815_LIGHTS app/Macros.swift MacBacklight, proven on macOS 15
enum MacBacklight {
    private typealias Get = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias Put = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private static let client: NSObject? = {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()
    private static let kid: UInt64 = {
        if let a = client?.perform(Selector(("copyKeyboardBacklightIDs")))?.takeUnretainedValue() as? [NSNumber], let f = a.first { return f.uint64Value }
        return 1
    }()
    static func get() -> Float? {
        guard let c = client else { return nil }
        let sel = Selector(("brightnessForKeyboard:"))
        return unsafeBitCast(c.method(for: sel), to: Get.self)(c, sel, kid)
    }
    static func set(_ value: Float) -> Float? {
        guard let c = client else { return nil }
        let v = max(0, min(1, value))
        let sel = Selector(("setBrightness:forKeyboard:"))
        _ = unsafeBitCast(c.method(for: sel), to: Put.self)(c, sel, v, kid)
        return v
    }
    /// change by delta (1/16 = one of Apple's 16 steps), on the step grid, clamped
    static func step(_ delta: Float) -> Float? {
        guard let now = get() else { return nil }
        return set((now * 16).rounded() / 16 + delta)
    }
}

/// the Mac's own screen: DisplayServices (private, works on Apple Silicon without BetterDisplay), 0...1, 1/16 steps
enum MacScreen {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Put = @convention(c) (UInt32, Float) -> Int32
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static var builtin: UInt32? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16); var n: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &n) == .success else { return nil }
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }
    static func get() -> Float? {
        guard let l = lib, let sym = dlsym(l, "DisplayServicesGetBrightness"), let d = builtin else { return nil }
        var f: Float = -1
        return unsafeBitCast(sym, to: Get.self)(d, &f) == 0 ? f : nil
    }
    static func set(_ v: Float) -> Float? {
        guard let l = lib, let sym = dlsym(l, "DisplayServicesSetBrightness"), let d = builtin else { return nil }
        let x = max(0, min(1, v))
        return unsafeBitCast(sym, to: Put.self)(d, x) == 0 ? x : nil
    }
    static func step(_ delta: Float) -> Float? {
        guard let now = get() else { return nil }
        return set((now * 16).rounded() / 16 + delta)
    }
}

/// ⌃⌥⌘F1, the night chord (Marko, 5.12.2026: "both the screen should go dark, and my keyboard should go to the minimum brightness ...
/// It should work with this keyboard as well, not only G815"): the Mac screen to 0, every external monitor to its DDC minimum,
/// the MacBook backlight to its lowest lit step (1/16), and G815 Lights' night API (the G815's own RGB, when it is attached).
/// Again = the saved levels back. The levels are kept in ~/.mantra_macro/night.json so a restart does not lose them.
enum Night {
    private struct Saved: Codable { var kb: Float?; var screen: Float?; var ext: [String: Int]; var extContrast: [String: Int]? }
    private static let file = NSHomeDirectory() + "/.mantra_macro/night.json"
    private static func load() -> Saved? { (try? Data(contentsOf: URL(fileURLWithPath: file))).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } }
    static var isOn: Bool { load() != nil }
    private static func g815(_ on: Bool) {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "community.auroville.g815lights").isEmpty else { return }
        DistributedNotificationCenter.default().postNotificationName(.init("community.auroville.g815lights.night"), object: nil,
            userInfo: ["on": on ? "1" : "0"], deliverImmediately: true)
    }
    static func toggle() -> String {
        if let s = load() {
            let ext = ExternalScreen.setAll(s.ext.isEmpty ? nil : s.ext)
            if let c = s.extContrast, !c.isEmpty { _ = ExternalScreen.setAll(c, control: "contrast") }   // v50: contrast back too
            if let sc = s.screen { _ = MacScreen.set(Swift.max(sc, 0.25)) }           // never back into a dark screen
            if let k = s.kb { _ = MacBacklight.set(k) }
            g815(false)
            try? FileManager.default.removeItem(atPath: file)
            let t = "night off: screen " + String(Int(((s.screen ?? 0) * 100).rounded())) + " %, keyboard " + String(Int(((s.kb ?? 0) * 100).rounded())) + " %, external " + (s.ext.isEmpty ? "none" : ext)
            Engine.shared.say(t, GREYC, 1.5)
            return t
        }
        let s = Saved(kb: MacBacklight.get(), screen: MacScreen.get(), ext: ExternalScreen.snapshot(), extContrast: ExternalScreen.snapshot("contrast"))
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: URL(fileURLWithPath: file)) }
        _ = MacScreen.set(0)
        // v50 (Marko, 11.12.2026: "does not darken the screen of BenQ ... It darkens a little bit but not completely"): the
        // backlight at its DDC minimum is still bright on the BenQ; contrast 0 with it takes the picture to black
        let ext = ExternalScreen.setAll(nil)
        _ = ExternalScreen.setAll(nil, control: "contrast")
        _ = MacBacklight.set(1.0 / 16)
        g815(true)
        let t = "night on: Mac screen 0 %, external " + (s.ext.isEmpty ? "none" : ext) + ", keyboard light 6 % (lowest lit step)"
        return t
    }
}

/// EVERY external monitor attached now (Marko, 5.12.2026: "universal control for an attached monitor to the HDMI out port",
/// not only the BenQ): its own backlight over DDC/CI, through m1ddc (Homebrew; on this MacBook Pro M1 Pro the built-in HDMI
/// port and USB-C both answer). Found again at each press (nothing keyed to a name, serial or display ID), its own maximum
/// is read from the reply, a step is max/16 (at least 1), all external monitors move together, each from its own level.
/// None attached: nothing happens (the key does not fall through). One that does not answer DDC: skipped, a line in the log.
enum ExternalScreen {
    private static let q = DispatchQueue(label: "macro.ddc")
    private struct Mon { var index: Int; var name: String; var max: Int; var level: Int; var at: Date }
    private static var cache: [String: Mon] = [:]            // by system UUID, only to save reads while a key repeats
    static var tool: String? { ["/opt/homebrew/bin/m1ddc", "/usr/local/bin/m1ddc"].first { FileManager.default.isExecutableFile(atPath: $0) } }
    private static func run(_ args: [String]) -> String? {
        guard let t = tool else { return nil }
        let p = Process(); p.executableURL = URL(fileURLWithPath: t); p.arguments = args
        let o = Pipe(); p.standardOutput = o; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return p.terminationStatus == 0 ? String(data: d, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }
    /// (index, name, uuid) of every attached display that is not the built-in panel
    static func attached() -> [(Int, String, String)] {
        guard let out = run(["display", "list", "detailed"]) else { return [] }
        var res: [(Int, String, String)] = []
        var idx: Int?, name = "", uuid = ""
        for l in out.components(separatedBy: "\n") {
            if l.hasPrefix("["), let e = l.firstIndex(of: "]") {
                idx = Int(l[l.index(after: l.startIndex)..<e])
                let rest = l[l.index(after: e)...].trimmingCharacters(in: .whitespaces)
                name = rest.components(separatedBy: " (").first ?? rest
                uuid = rest.components(separatedBy: "(").last?.replacingOccurrences(of: ")", with: "") ?? rest
            }
            if l.contains("IO Location"), !l.contains("/disp0@"), let i = idx { res.append((i, name, uuid)) }
        }
        return res
    }
    private static func monitor(_ i: Int, _ name: String, _ uuid: String) -> Mon? {
        if let m = cache[uuid], m.index == i, Date().timeIntervalSince(m.at) < 5 { return m }
        guard let mx = run(["display", String(i), "max", "luminance"]).flatMap({ Int($0) }), mx > 0,
              let cur = run(["display", String(i), "get", "luminance"]).flatMap({ Int($0) }) else { return nil }
        return Mon(index: i, name: name, max: mx, level: cur, at: Date())
    }
    /// steps every attached external monitor by `direction` (-1 / +1); returns the line to say, nil when none is attached
    static func step(_ direction: Int) -> String? {
        q.sync { () -> String? in
            guard tool != nil else { return "external monitor brightness: m1ddc is not installed (brew install m1ddc)" }
            let list = attached()
            if list.isEmpty { return nil }
            var parts: [String] = []
            for (i, name, uuid) in list {
                guard var m = monitor(i, name, uuid) else {
                    parts.append(name + " does not answer DDC/CI"); continue            // skipped, said in the line and the log
                }
                let st = Swift.max(1, Int((Double(m.max) / 16).rounded()))
                let grid = Int((Double(m.level) / Double(st)).rounded()) * st
                let want = Swift.max(0, Swift.min(m.max, grid + direction * st))
                if run(["display", String(i), "set", "luminance", String(want)]) == nil { parts.append(name + " refused the write"); continue }
                m.level = want; m.at = Date(); cache[uuid] = m
                parts.append(name + " " + String(Int((Double(want) / Double(m.max) * 100).rounded())) + " %")
            }
            return parts.joined(separator: ", ")
        }
    }
    /// every attached external monitor's level, by system UUID (the night chord keeps them to give them back)
    static func snapshot(_ control: String = "luminance") -> [String: Int] {
        q.sync { () -> [String: Int] in
            var r: [String: Int] = [:]
            for (i, _, u) in attached() { if let c = run(["display", String(i), "get", control]).flatMap({ Int($0) }) { r[u] = c } }
            return r
        }
    }
    /// every attached external monitor to its saved level (by UUID), or to 0 (its DDC minimum) when none is given
    static func setAll(_ levels: [String: Int]?, control: String = "luminance") -> String {
        q.sync { () -> String in
            cache.removeAll()
            let list = attached()
            if list.isEmpty { return "no external monitor" }
            var parts: [String] = []
            for (i, name, u) in list {
                let want = levels == nil ? 0 : (levels?[u] ?? -1)
                if want < 0 { continue }
                parts.append(name + (run(["display", String(i), "set", control, String(want)]) != nil ? " " + String(want) : " does not answer DDC/CI"))
            }
            return parts.joined(separator: ", ")
        }
    }
    /// each monitor's own answer (name, level, max), for tests
    static func read() -> [(String, Int, Int)] {
        q.sync { () -> [(String, Int, Int)] in
            var out: [(String, Int, Int)] = []
            for (i, name, _) in attached() {
                if let mx = run(["display", String(i), "max", "luminance"]).flatMap({ Int($0) }), let c = run(["display", String(i), "get", "luminance"]).flatMap({ Int($0) }) { out.append((name, c, mx)) }
            }
            return out
        }
    }
}

// MARK: the tap

final class KeyRemap {
    static let shared = KeyRemap()
    /// one armed key: the macro, its chord, and its functions (nil = an ordinary macro, played by the engine)
    struct Entry { let macro: String; let mods: [String]; let key: String; let functions: [String]? }
    private struct Press { let id: String; let down: Bool; let rep: Bool; let mods: [String]; let code: Int?; let sys: Int? }

    private(set) var entries: [Entry] = []
    // v53 (15.12.2026): the tap has its own thread (TapGuard.swift): every key of the Mac waits for a filter tap, and on the
    // main run loop it waited for whatever this app was doing. The callback reads only `plan`, made ready on the main thread
    // (the key names come from the keyboard layout, which only the main thread may ask).
    private struct Armed { let index: Int; let mods: [String]; let codes: Set<Int>; let sys: Set<Int>; let paused: Bool }
    private struct Plan { var armed: [Armed] = []; var learning = false; var names: [Int: String] = [:]; var sysNames: [Int: String] = [:]; var held = Set<String>(); var pads: [Int: String] = [:] }
    private var plan = Plan()
    private let planLock = NSLock()
    private lazy var tap = TapGuard("macro keys", types: [.keyDown, .keyUp], extra: 1 << 14, log: { NSLog("[keys] %@", $0) },
                                    onGap: { [weak self] in self?.forgetHeld() }) { [weak self] type, e in self?.handle(type, e) ?? false }
    /// v60, KEYPAD ALONE: key code (v69: of the numeric block or of the number row) -> quick key, empty while the switch is off. Only the bare key: with a modifier it is not ours.
    var pads: [Int: String] = [:]
    var onPad: ((String) -> Void)?
    var recording = false { didSet { if recording != oldValue { publish() } } }     // the keypad types while he records
    var capturing = false { didSet { if capturing != oldValue { publish() } } }     // and while the app waits for a key
    private(set) var problem: String?
    private(set) var replaced = 0
    private(set) var lastLine = ""
    var onMacro: ((String) -> Void)?
    private var learning: ((_ mods: [String], _ key: String?) -> Void)? { didSet { publish() } }
    private var learnTimer: Timer?

    var active: Bool { tap.made }

    /// arms exactly these keys (main thread); false when the tap could not be made (no Accessibility)
    @discardableResult func arm(_ list: [Entry]) -> Bool {
        entries = list          // v68: what may be a key is decided in Engine.setTrigger
        publish()
        if entries.isEmpty && pads.isEmpty && learning == nil { stopTap(); return true }
        return startTap()
    }
    /// made again, so it stands at the head of the chain (BetterDisplay or SoundSource may have made theirs after ours)
    func rearm() {
        guard tap.made else { return }
        stopTap(); _ = startTap()
    }
    private func startTap() -> Bool {
        guard tap.start() else {
            problem = "macOS did not give Macro Recorder the keys (Accessibility is missing): no key is replaced"
            return false
        }
        problem = nil
        return true
    }
    func stopTap() { tap.stop(); forgetHeld() }
    private func forgetHeld() { planLock.lock(); plan.held.removeAll(); planLock.unlock() }

    /// main thread: what the tap decides from. Called when the armed keys, the learning or a PAUSE in the Dashboard change.
    func publish() {
        let paused = Dashboard.shared.sessionPaused
        let armed = entries.enumerated().map { i, en -> Armed in
            if let f = FnRow.keyForm(en.key) {
                return Armed(index: i, mods: en.mods, codes: Set(f.codes), sys: Set(f.sys), paused: paused.contains("hk:" + en.macro))
            }
            return Armed(index: i, mods: en.mods, codes: Set([KeyMap.codes[en.key]].compactMap { $0 }), sys: [], paused: paused.contains("hk:" + en.macro))
        }
        // the name a press goes by: its media form, else its key name
        var names = KeyMap.names, sysNames: [Int: String] = [:]
        for f in FnRow.KEYS.reversed() { for c in f.codes { names[c] = f.name }; for c in f.sys { sysNames[c] = f.name } }
        let learn = learning != nil
        let p = recording || capturing ? [:] : pads
        planLock.lock(); plan.pads = p; plan.armed = armed; plan.learning = learn; plan.names = names; plan.sysNames = sysNames; planLock.unlock()
    }

    /// the next top-row key or chord he presses (any form) is handed back; Escape or the time running out gives nil
    func learn(timeout: TimeInterval = 10, _ done: @escaping (_ mods: [String], _ key: String?) -> Void) {
        learning = done
        _ = startTap()
        learnTimer?.invalidate()
        learnTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in self?.endLearn([], nil) }
    }
    func cancelLearn() { endLearn([], nil) }
    private func endLearn(_ mods: [String], _ key: String?) {
        guard let f = learning else { return }
        learning = nil; learnTimer?.invalidate(); learnTimer = nil
        if entries.isEmpty && pads.isEmpty { stopTap() }
        f(mods, key)
    }

    private static func decode(_ type: CGEventType, _ e: CGEvent) -> Press? {
        let mods = KeyMap.mods(e.flags)
        if type == .keyDown || type == .keyUp {
            let c = Int(e.getIntegerValueField(.keyboardEventKeycode))
            return Press(id: "c:\(c)", down: type == .keyDown, rep: e.getIntegerValueField(.keyboardEventAutorepeat) != 0, mods: mods, code: c, sys: nil)
        }
        guard type.rawValue == 14, let ns = NSEvent(cgEvent: e), ns.type == .systemDefined, ns.subtype.rawValue == 8 else { return nil }
        let d1 = ns.data1
        let key = (d1 & 0xFFFF0000) >> 16, flags = d1 & 0xFFFF, state = (flags & 0xFF00) >> 8
        guard state == 0xA || state == 0xB else { return nil }
        return Press(id: "s:\(key)", down: state == 0xA, rep: flags & 1 == 1, mods: mods, code: nil, sys: key)
    }
    private static let notKeys: Set<String> = ["shift", "rightshift", "cmd", "rightcmd", "alt", "rightalt", "ctrl", "rightctrl", "capslock", "fn"]

    /// On the tap's own thread; true = swallowed. Only the plan is read here, the work goes to the main thread.
    private func handle(_ type: CGEventType, _ e: CGEvent) -> Bool {
        if e.getIntegerValueField(.eventSourceUserData) == MACRO_MARK { return false }   // our own posts
        guard let p = KeyRemap.decode(type, e) else { return false }
        planLock.lock(); defer { planLock.unlock() }
        if !p.down { return plan.held.remove(p.id) != nil }
        if plan.learning {
            let name = p.code == kVK_Escape_ ? nil : (p.sys.map { plan.sysNames[$0] } ?? p.code.map { plan.names[$0] }) ?? nil
            if p.code != kVK_Escape_ { guard let n = name, !KeyRemap.notKeys.contains(n) else { return false } }
            plan.held.insert(p.id); plan.learning = false
            let m = name == nil ? [] : p.mods
            DispatchQueue.main.async { self.endLearn(m, name) }
            return true
        }
        if p.mods.isEmpty, let c = p.code, let id = plan.pads[c] {
            plan.held.insert(p.id)
            if !p.rep { DispatchQueue.main.async { self.onPad?(id) } }
            return true
        }
        guard let a = plan.armed.first(where: { (p.sys.map($0.sys.contains) ?? p.code.map($0.codes.contains) ?? false) && sameMods($0.mods, p.mods) }) else { return false }
        if a.paused { return false }                              // paused in the Dashboard: the key is the Mac's
        plan.held.insert(p.id)
        let rep = p.rep
        DispatchQueue.main.async { if a.index < self.entries.count { self.fire(self.entries[a.index], rep) } }
        return true
    }
    /// v69, the door /ui/keypad-event: a made-up press goes through the same handler and never to another app; true = it would not type
    func tryKey(_ code: Int, _ mods: [String]) -> Bool {
        let src = CGEventSource(stateID: .privateState)
        guard let d = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: true),
              let u = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: false) else { return false }
        d.flags = KeyMap.keyFlags(CGKeyCode(code), mods); u.flags = d.flags
        let taken = handle(.keyDown, d); _ = handle(.keyUp, u)
        return taken
    }
    private func fire(_ en: Entry, _ rep: Bool) {
        let label = keyLabel(Binding(mods: en.mods, key: en.key))
        if let fs = en.functions {
            let todo = rep ? fs.filter { FnRow.function($0)?.step == true } : fs
            var done: [String] = []
            for f in todo { done.append(FnRow.perform(f)) }
            if rep { return }
            replaced += 1
            lastLine = label + " → " + done.joined(separator: ", ")
            RunLog.shared.add(["event": "trigger_fired", "kind": "hotkey trigger", "name": en.macro, "by": "key " + label, "replaced": true, "did": done.joined(separator: ", ")])
            Engine.shared.changed()
        } else if !rep {
            onMacro?(en.macro)
        }
    }

    /// GET /keyremap: what is armed, for tests and the Dashboard
    func status() -> [String: Any] {
        [
            "active": tap.made, "problem": problem ?? "", "replaced": replaced, "last": lastLine, "reenabled": tap.status()["switched_off_by_macos"] ?? 0, "tap": tap.status(),
            "learning": learning != nil,
            "keys": entries.map { ["macro": $0.macro, "key": $0.key, "mods": $0.mods, "label": keyLabel(Binding(mods: $0.mods, key: $0.key)),
                                   "functions": $0.functions ?? [], "kind": $0.functions == nil ? "plays the macro" : "replaces the key"] as [String: Any] },
        ]
    }
}
private let kVK_Escape_ = 53
