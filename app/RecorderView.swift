import SwiftUI
import AppKit

struct ActionRow: Identifiable {
    let id: Int
    var source: String
    var action: String
    var value: String
    var label: String
    var comment: String

    var rendered: String {
        if action.caseInsensitiveCompare("Comment") == .orderedSame {
            return "; " + value
        }
        let joiner = value.hasPrefix("(") ? "" : " "
        let line = action.isEmpty ? source : action + (value.isEmpty ? "" : joiner + value)
        let notes = [label.isEmpty ? "" : "; label: " + label, comment.isEmpty ? "" : "; " + comment]
            .filter { !$0.isEmpty }.joined(separator: " ")
        return line + (notes.isEmpty ? "" : " " + notes)
    }
}

enum RecorderRows {
    /// the code of a line and its trailing comment. As in the language's own lexer (Script.swift): a ; starts a comment only at the
    /// start of the line or after a space, never inside a "string" or 'string', and ` escapes the next character inside a string
    /// (v43: it read a backslash as the escape, and 'a;b' was cut in two and written back as 'a ; b').
    static func splitComment(_ line: String) -> (code: String, notes: String?) {
        var quote: Character? = nil
        var escaped = false
        var previous: Character = " "
        for (index, char) in line.enumerated() {
            let before = previous
            previous = char
            if escaped { escaped = false; continue }
            if let q = quote {
                if char == "`" { escaped = true } else if char == q { quote = nil }
                continue
            }
            if char == "\"" || char == "'" { quote = char; continue }
            if char == ";", before == " " || before == "\t" {
                let p = line.index(line.startIndex, offsetBy: index)
                return (String(line[..<p]).trimmingCharacters(in: .whitespaces),
                        String(line[line.index(after: p)...]).trimmingCharacters(in: .whitespaces))
            }
        }
        return (line, nil)
    }

    static func parse(_ text: String) -> [ActionRow] {
        var out: [ActionRow] = []
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if line.hasPrefix(";") {
                let value = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                out.append(ActionRow(id: index, source: line, action: "Comment", value: value, label: "", comment: ""))
                continue
            }
            let splitLine = splitComment(line)
            let code = splitLine.code
            var label = "", comment = ""
            if let note = splitLine.notes {
                if note.lowercased().hasPrefix("label:") {
                    label = String(note.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                } else {
                    comment += (comment.isEmpty ? "" : " · ") + note
                }
            }
            let split = code.firstIndex(where: { $0 == " " || $0 == "(" })
            let action = split.map { String(code[..<$0]) } ?? code
            let value = split.map { String(code[$0...]).trimmingCharacters(in: .whitespaces) } ?? ""
            out.append(ActionRow(id: index, source: code, action: action, value: value, label: label, comment: comment))
        }
        return out
    }

    static func render(_ rows: [ActionRow]) -> String {
        rows.map(\.rendered).joined(separator: "\n") + (rows.isEmpty ? "" : "\n")
    }
}

extension String {
    var trimmedWS: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// How a command line reads as a dialog: each form returns nil when the line is not exactly that shape, and then the generic
/// editor (Action and Value as text) is used, so opening a line never rewrites what the dialog cannot hold (v43).
enum ActionForms {
    static func isNum(_ s: String) -> Bool { Double(s.trimmedWS) != nil }

    static func groups(_ pattern: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) else { return nil }
        var out: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : (s as NSString).substring(with: r))
        }
        return out
    }

    /// "Left" / "Right" / "Middle" from a quoted argument
    static func button(_ arg: String) -> String? {
        guard ArgList.isString(arg) else { return nil }
        switch ArgList.unquote(arg).lowercased() {
        case "left", "l": return "Left"
        case "right", "r": return "Right"
        case "middle", "m": return "Middle"
        default: return nil
        }
    }

    /// the text of a value that is exactly one string literal
    static func single(_ value: String) -> String? {
        let a = ArgList.split(value)
        guard !a.paren, a.args.count == 1, ArgList.isString(a.args[0]) else { return nil }
        return ArgList.unquote(a.args[0])
    }

    /// Click x, y [, "Right"] [, count]   ·   MouseClick "Left", x, y [, count]
    static func click(_ action: String, _ value: String) -> (x: String, y: String, button: String, count: String)? {
        let a = ArgList.split(value)
        guard !a.paren else { return nil }
        let v = a.args
        switch action.lowercased() {
        case "click":
            guard v.count >= 2, v.count <= 4, isNum(v[0]), isNum(v[1]) else { return nil }
            var b = "Left", c = "1"
            if v.count == 3 {
                if isNum(v[2]) { c = v[2] } else if let n = button(v[2]) { b = n } else { return nil }
            } else if v.count == 4 {
                guard let n = button(v[2]), isNum(v[3]) else { return nil }
                b = n; c = v[3]
            }
            return (v[0], v[1], b, c)
        case "mouseclick":
            guard v.count >= 3, v.count <= 4, let b = button(v[0]), isNum(v[1]), isNum(v[2]) else { return nil }
            if v.count == 4 && !isNum(v[3]) { return nil }
            return (v[1], v[2], b, v.count == 4 ? v[3] : "1")
        default:
            return nil
        }
    }

    /// MouseMove x, y   ·   MouseMove x, y, endX, endY, ms [, relative]
    static func move(_ value: String) -> (sx: String, sy: String, ex: String, ey: String, dur: String, rel: Bool)? {
        let a = ArgList.split(value)
        guard !a.paren else { return nil }
        let v = a.args
        if v.count == 2, isNum(v[0]), isNum(v[1]) { return (v[0], v[1], v[0], v[1], "0", false) }
        guard v.count == 5 || v.count == 6, v.allSatisfy({ isNum($0) }) else { return nil }
        let rel = v.count == 6 && (Double(v[5]) ?? 0) != 0
        return (v[0], v[1], v[2], v[3], v[4], rel)
    }

    /// MouseClickDrag "Left", x1, y1, x2, y2
    static func drag(_ value: String) -> (button: String, x1: String, y1: String, x2: String, y2: String)? {
        let a = ArgList.split(value)
        guard !a.paren, a.args.count == 5, let b = button(a.args[0]),
              isNum(a.args[1]), isNum(a.args[2]), isNum(a.args[3]), isNum(a.args[4]) else { return nil }
        return (b, a.args[1], a.args[2], a.args[3], a.args[4])
    }

    /// Send "{WheelDown 3}"
    static func wheel(_ value: String) -> (dir: String, amount: String)? {
        guard let inner = single(value), let g = groups(#"^\{Wheel(Up|Down|Left|Right)(?: (\d+))?\}$"#, inner) else { return nil }
        return (g[1].prefix(1).uppercased() + g[1].dropFirst().lowercased(), g[2].isEmpty ? "1" : g[2])
    }

    /// Send "{Enter}" · "{F5 2}" · "{Ctrl down}" · "a" · "^c" · "^{Enter}": exactly one key, with or without modifiers
    static func key(_ value: String) -> (name: String, option: String, count: String)? {
        guard let inner = single(value) else { return nil }
        if groups(#"^\{Wheel(Up|Down|Left|Right)(?: \d+)?\}$"#, inner) != nil { return nil }
        if let g = groups(#"^\{([^{}\s]+)(?: (\d+|down|up))?\}$"#, inner) {
            let arg = g[2].lowercased()
            if arg == "down" { return (g[1], "Key down", "1") }
            if arg == "up" { return (g[1], "Key up", "1") }
            return (g[1], "Press & release", arg.isEmpty ? "1" : arg)
        }
        if groups(#"^[\^!+#]*(?:\{[^{}\s]+(?: (?:\d+|down|up))?\}|[^{}\^!+#])$"#, inner) != nil { return (inner, "Press & release", "1") }
        return nil
    }

    /// Sleep 500   ·   Sleep(500)
    static func sleep(_ value: String) -> String? {
        let a = ArgList.split(value)
        return a.args.count == 1 && isNum(a.args[0]) ? a.args[0].trimmedWS : nil
    }

    /// SendText "text"
    static func text(_ value: String) -> String? { single(value) }
}

private enum ActionEditorKind: Equatable {
    case mouseMove, mouseClick, mouseDrag, wheel, keyPress, text, sleep, generic

    static func from(_ row: ActionRow) -> ActionEditorKind {
        switch row.action.lowercased() {
        case "mousemove": return ActionForms.move(row.value) != nil ? .mouseMove : .generic
        case "click", "mouseclick": return ActionForms.click(row.action, row.value) != nil ? .mouseClick : .generic
        case "mouseclickdrag": return ActionForms.drag(row.value) != nil ? .mouseDrag : .generic
        case "send":
            if ActionForms.wheel(row.value) != nil { return .wheel }
            return ActionForms.key(row.value) != nil ? .keyPress : .generic
        case "sleep": return ActionForms.sleep(row.value) != nil ? .sleep : .generic
        case "sendtext": return ActionForms.text(row.value) != nil ? .text : .generic
        default: return .generic
        }
    }

    var title: String {
        switch self {
        case .mouseMove: return "Mouse move"
        case .mouseClick: return "Mouse click"
        case .mouseDrag: return "Mouse drag"
        case .wheel: return "Mouse wheel"
        case .keyPress: return "Key press"
        case .text: return "Text"
        case .sleep: return "Sleep"
        case .generic: return "Action"
        }
    }
}

/// v66: a tab as Chrome draws it: round at the top, its feet running out into the bar under it
struct BrowserTab: Shape {
    func path(in r: CGRect) -> Path {
        let k: CGFloat = 8
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.minX + k, y: r.maxY - k), control: CGPoint(x: r.minX + k, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + k, y: r.minY + k))
            p.addQuadCurve(to: CGPoint(x: r.minX + 2 * k, y: r.minY), control: CGPoint(x: r.minX + k, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - 2 * k, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX - k, y: r.minY + k), control: CGPoint(x: r.maxX - k, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY - k))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.maxX - k, y: r.maxY))
            p.closeSubpath()
        }
    }
}

let KEYPAD_ROW_SAYS = "NUMBER ROW: the digits 0 to 9 above the letters run the macros and DO NOT TYPE, in any app, until KEYPAD is off or NUMPAD is chosen"

struct MainView: View {
    @ObservedObject var e = Engine.shared
    @ObservedObject private var bridge = UIBridge.shared
    var close: () -> Void
    var quit: () -> Void
    var edit: (String) -> Void
    var docs: () -> Void

    @StateObject private var code = CodeText()           // v61: the text is the script
    private var rows: [ActionRow] { code.rows }          // its lines, read only; id = line index from 0
    /// the line of the caret, when something stands on it
    private var selected: Int? { code.rows.first { $0.id == code.caretLine - 1 }?.id }
    @State private var search = ""
    @State private var replace = ""
    @State private var macroName = ""                    // v66: what stands in the name box; empty = the macro has no name yet
    @State private var nameHint = "Untitled Macro 1"     // v66: the name it has now: the gray word of the empty box
    @State private var speedTyped = ""                   // v71: what he types into the speed box; empty = the box shows the speed itself
    @FocusState private var speedFocused: Bool
    @State private var showLibrary = false               // v66: the tab LIBRARY; else MACRO
    @State private var librarySearch = ""
    @AppStorage("recordedListOpen") private var recordedOpen = true
    @State private var shownRow: String?                 // v63: the History row whose text stands in the editor (an unsaved recording)
    @State private var renamingRow: String?
    @State private var rowName = ""
    @FocusState private var rowNameFocused: Bool
    @FocusState private var macroFieldFocused: Bool
    @State private var dirty = false
    @State private var owner: String?                    // v67: the stored macro whose text stands in the editor; a save goes there, whatever came into the player meanwhile
    @State private var saveTimer: DispatchWorkItem?
    @State private var previewing = false
    @State private var previewAt = Date()
    @State private var actionEditorOpen = false
    @State private var editingAction: Int?
    @State private var insertAfter: Int?
    @State private var editBaseline = ""
    @State private var applying = false
    @State private var sleepMs = ""
    @State private var allSleeps = false                 // ME2: never remembered, off at every opening
    @State private var captureNote = ""
    @State private var editorKind: ActionEditorKind = .generic
    @State private var editAction = ""
    @State private var editValue = ""
    @State private var editLabel = ""
    @State private var editComment = ""
    @State private var clickStyle = "MouseClick"
    @State private var clickX = ""
    @State private var clickY = ""
    @State private var mouseRelative = false
    @State private var mouseStartX = "0"
    @State private var mouseStartY = "0"
    @State private var mouseEndX = "0"
    @State private var mouseEndY = "0"
    @State private var mouseDuration = "50"
    @State private var mouseButton = "Left"
    @State private var mouseCount = "1"
    @State private var wheelDir = "Down"
    @State private var wheelAmount = "3"
    @State private var keyOption = "Press & release"
    @State private var keyName = "A"
    @State private var keyCount = "1"
    @State private var actionText = ""

    private var selectedName: String {
        e.current ?? nameHint
    }

    private var duration: String {
        var ms = 0.0
        for row in rows where row.action.lowercased() == "sleep" {
            ms += Double(row.value.filter { $0.isNumber }) ?? 0
        }
        let sec = Int(ms / 1000)
        return String(format: "%02d:%02d:%02d", sec / 3600, sec / 60 % 60, sec % 60)
    }

    var body: some View {
        ZStack {
            Color.ground.ignoresSafeArea()
            VStack(spacing: 0) {
                titleBar
                tabStrip
                if showLibrary { library } else {
                    transportBar
                    toolbar
                    actionTable
                    if !actionEditorOpen { recordedList }          // the dialog needs the room
                }
                statusBar
            }
        }
        .foregroundColor(.sand)
        .onAppear {
            bridge.code = code
            reload()
            bridge.flush = { flush() }
            bridge.saveState = saveWord
            bridge.shown = shownMacro
            code.locked = e.settings.editorLocked
            code.changed = {
                // v63: an unsaved recording has nothing to save: its History row takes every change
                if !previewing, let k = e.quickOpen, e.quickEdited(k, code.text) {}          // v64: a quick key's own copy: the key has it at once
                else if !previewing, let r = shownRow, r == e.settings.historyRow, e.current == nil { e.historyEdited(r, code.text) } else {
                    dirty = true
                    saveSoon()
                    // v66: an empty new macro that has its name already is in the Library from its first letter
                    if !previewing, e.pending != nil, !e.recording, !code.text.trimmedWS.isEmpty { DispatchQueue.main.async { if e.pending != nil, !e.recording { saveNamedMacro() } } }
                }
                if !applying && actionEditorOpen { closeEditor() }          // he types in the text: a dialog over an older line goes
            }
            code.caretMoved = {
                guard !applying, actionEditorOpen else { return }
                let line = code.caretLine
                applyEdit(); closeEditor()
                applying = true; code.setCaret(line: line, scroll: false); applying = false
            }
            code.doubleClicked = { n in
                if let row = code.rows.first(where: { $0.id == n - 1 }), ActionEditorKind.from(row) == .sleep { beginActionEdit(row) }
            }
            code.refused = { e.say("the text is locked: press LOCK to change it", ORANGEC, 2) }
        }
        .onChange(of: e.tick) { _ in if !dirty && !actionEditorOpen { reload() } }
        .onChange(of: e.current) { _ in
            if actionEditorOpen { applyEdit() }          // v43: what is typed in the editor is not lost when another macro comes into the player
            if dirty, owner != e.current { flush(); dirty = false }          // v67: his edit is in its own file before the other text comes
            if dirty, code.text.trimmedWS.isEmpty, e.text != nil { dirty = false }          // an empty new macro has nothing to keep
            if !dirty { reload() } else { syncName() }
        }
        .onChange(of: e.recording) { on in
            if on { leaveName(); flush(); showLibrary = false; syncName(); return }
            // New macro, then Record: the recording comes into the empty text
            if dirty, code.text.trimmedWS.isEmpty, e.text != nil { dirty = false }
            if !dirty { reload() }
            if macroFieldFocused { commitName() }          // a name he was still typing while it recorded
            syncName()
        }
        .onChange(of: speedFocused) { if !$0 { commitSpeed() } }
        .onChange(of: macroFieldFocused) { if !$0 { commitName() } }
        .onChange(of: showLibrary) { bridge.tab = $0 ? "library" : "macro" }
        .onChange(of: macroName) { bridge.nameBox = $0 }
        .onChange(of: nameHint) { bridge.name = $0 }
        .onChange(of: shownMacro) { bridge.shown = $0 }          // v60: the door tells the same
        .onChange(of: hasUnsaved || actionEditorOpen) { bridge.unsaved = $0 }
        .onChange(of: dirty) { d in bridge.dirty = d }
        .onChange(of: saveWord) { bridge.saveState = $0 }
        .onChange(of: actionEditorOpen) { o in bridge.dialogOpen = o }
        .onChange(of: search) { q in code.find(q, next: false) }
        .onChange(of: bridge.seq) { _ in runBridge(bridge.command) }
        .frame(minWidth: 760, minHeight: 480)
    }

    /// v66: an empty new macro has nothing to save
    private var hasUnsaved: Bool { dirty && !(e.current == nil && code.text.trimmedWS.isEmpty) }
    private var saveWord: String { hasUnsaved ? "unsaved" : e.current != nil && !previewing ? "saved" : "" }
    /// v60: the stored macro the window shows
    private var shownMacro: String? { previewing ? macroName : e.current }

    private var titleBar: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 22, height: 22)
            Text("MACRO RECORDER (MANTRA)").font(.system(size: 12, weight: .bold, design: .monospaced))
            Menu("File") {
                Button("New macro") { newMacro() }
                Divider()
                Button("Quit") { quit() }
            }
            Menu("Record and Edit") {
                Button("Start recording") { e.toggleRecording() }
                Button("Dialog for this line…") { editCurrent() }
                Button("Add action") { beginNewAction("Send \"\"") }
                Button("Move line up (⌥↑)") { code.moveLine(-1) }
                Button("Move line down (⌥↓)") { code.moveLine(1) }
                Divider()
                Button("Define hotkey…") { e.captureKey("record") }
            }
            Menu("Playback") {
                Button(e.playing ? "Stop" : "Play") { playShown() }
                Button("Play from selected action") { playFromSelection() }
                Button("Stop all") { e.stopAll() }
                Divider()
                Button("Define hotkey…") { e.captureKey("play") }
            }
            Menu("View") {
                Button("Library") { settle(); showLibrary = true }
                Button("Macros folder") { mkdirs(MAC_DIR); NSWorkspace.shared.open(URL(fileURLWithPath: MAC_DIR)) }
                Button("The language") { docs() }
            }
            Menu("Help") {
                Button("Settings") { RecorderSettingsWindow.show() }
                Button("The macro language") { docs() }
                Button("Website") { NSWorkspace.shared.open(URL(string: RELEASES)!) }
            }
            Spacer()
            if !Permissions.state().all {
                toolbarButton("Permissions") { Permissions.openMissing() }.foregroundColor(.amber)
            }
            toolbarButton("Top", color: e.settings.onTop ? .on : .idle) {
                e.settings.onTop.toggle(); e.settings.save()
                NSApp.windows.first { $0.title == APP_NAME }?.level = e.settings.onTop ? .floating : .normal
                e.changed()
            }
            // v60 (Marko, 27.12.2026: "top right, I want to see version number"): a click looks for a new release and starts it
            if !bridge.updateStatus.isEmpty {
                Text(bridge.updateStatus).font(.system(size: 11)).foregroundColor(.amber).lineLimit(1).fixedSize()
            }
            Button(action: { Updater.click() }) {
                Text("v" + BUNDLE_VERSION).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(.sand)
                    .fixedSize().padding(.vertical, 5).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("the version; a click looks for a new one and installs it").accessibilityIdentifier("version")
            Button(action: { InputCapture.shared.cancel(); close() }) { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundColor(.off).frame(width: 24, height: 24)
        }
        .padding(.horizontal, 12).frame(height: 42)
        .background(Color.card)
    }

    // MARK: v66, two tabs as in a browser (Marko, 27.12.2026: "lets make it as tabs inside Chrome browser. I have 2 tabs")

    private var tabStrip: some View {
        HStack(alignment: .bottom, spacing: 0) {
            tabButton("MACRO", "record.circle", !showLibrary) { showLibrary = false }
            tabButton("LIBRARY", "books.vertical", showLibrary) { settle(); showLibrary = true }
            Spacer(minLength: 0)
        }
        .padding(.leading, 4).padding(.top, 6).frame(height: 40, alignment: .bottom)
        .background(Color.ground)
    }
    private func tabButton(_ title: String, _ icon: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .bold, design: .monospaced))
            }
            .foregroundColor(on ? .on : .idle).frame(width: 168, height: 34)
            .background(BrowserTab().fill(on ? Color.card : .clear)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("tab-" + title.lowercased()).accessibilityValue(on ? "on" : "off")
    }

    // MARK: v66, the name box, Play, Record, Stop, New macro, and the key of the open macro

    private var transportBar: some View {
        let n = e.current, t = n.flatMap { e.settings.triggers[$0] }
        let warn = (t?.on ?? false) ? FnRow.conflicts(t!.mods, t!.key) : []
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField(nameHint, text: $macroName)
                    .textFieldStyle(.plain).font(.system(size: 13, weight: .medium, design: .monospaced))
                    .focused($macroFieldFocused).disabled(previewing)
                    .onSubmit { leaveName() }.onExitCommand { macroName = Macros.isUntitled(nameHint) ? "" : nameHint; macroFieldFocused = false }
                    .padding(.horizontal, 10).frame(width: 236, height: 32)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate))
                    .help("the name of this macro; a name puts it into the Library")
                    .accessibilityIdentifier("macro-name").inRow("name")
                transportButton("Play", e.playing ? "stop.fill" : "play.fill", .on) { leaveName(); playShown() }.inRow("play")
                speedControl.inRow("speed")
                transportButton(e.recording ? "Stop recording" : "Record", "record.circle.fill", .rec, width: 126) { settle(); e.toggleRecording() }.inRow("record")
                transportButton("Stop", "stop.fill", .sand) { e.stopAll() }.inRow("stop")
                transportButton("New macro", "plus", .sand) { newMacro() }.accessibilityIdentifier("new-macro").inRow("new")
                Spacer(minLength: 8)
                if let n { keyControls(n) }
            }
            if !warn.isEmpty {
                Text("⚠ " + warn.joined(separator: " · ")).font(.system(size: 10)).foregroundColor(.amber)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 4)
        .background(Color.card)
    }

    // MARK: v71, the playback speed (Marko, 27.12.2026: "When I play any macro, there should be speed applied"): a click on the number empties the
    // box for another one, the arrow has the list; gray at 1x, orange when macros play at another speed

    private var speedControl: some View {
        let v = e.settings.speed, word = Settings.speedWord(v), tint: Color = v == 1 ? .idle : .on
        return HStack(spacing: 0) {
            TextField("", text: $speedTyped)
                .textFieldStyle(.plain).font(.system(size: 12, weight: .semibold, design: .monospaced)).multilineTextAlignment(.center)
                .focused($speedFocused).onSubmit { commitSpeed(); speedFocused = false }.onExitCommand { speedTyped = ""; speedFocused = false }
                .frame(width: 46, height: 32)
                .overlay {          // not the prompt: AppKit draws that in its own gray
                    if speedTyped.isEmpty && !speedFocused { Text(word).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundColor(tint).lineLimit(1).fixedSize().allowsHitTesting(false) }
                }
                .accessibilityIdentifier("speed").accessibilityLabel("Playback speed").accessibilityValue(word)
            Menu {
                ForEach(e.settings.speedChoices, id: \.self) { s in
                    Button((s == v ? "✓ " : "    ") + Settings.speedWord(s)) { speedTyped = ""; speedFocused = false; e.setSpeed(s) }
                }
            } label: { Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundColor(tint).frame(width: 22, height: 32).contentShape(Rectangle()) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityIdentifier("speed-list").accessibilityLabel("Playback speeds")
        }
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate))
        .help("the playback speed of every macro: 2x halves each Sleep, 0.5x doubles it; pick one, or type any from 0.1 to 20")
        .onAppear { bridge.speedBox = word }.onChange(of: word) { bridge.speedBox = $0 }
    }
    /// the box is left: a speed is taken, an empty box changes nothing, anything else is said
    private func commitSpeed() {
        let t = speedTyped.trimmedWS
        speedTyped = ""
        guard !t.isEmpty else { return }
        if let v = Settings.speed(from: t) { e.setSpeed(v) } else { tell("the speed is a number from 0.1 to 20, not " + t) }
    }

    /// the name of what is open: its file, the name waiting for a recording, the key's copy, the recording's row; else the next free Untitled
    private func openName() -> String {
        if e.recording { return e.pending ?? e.untitled() }
        return e.current ?? e.pending ?? e.quickOpen.flatMap { e.quick.slots[$0]?.name } ?? e.history[shownRow]?.name ?? e.untitled()
    }
    private func syncName(force: Bool = false) {
        guard !previewing, force || !macroFieldFocused else { return }
        nameHint = openName()
        macroName = Macros.isUntitled(nameHint) ? "" : nameHint
    }
    /// the box is left: what he typed becomes the name
    private func leaveName() { commitName(); macroFieldFocused = false; commitSpeed(); speedFocused = false }
    /// a name = in the Library: a stored macro is renamed, a recording or a written text is stored under it, an empty new macro keeps
    /// it for the recording that comes. An empty box or a name that is taken changes nothing.
    private func commitName() {
        guard !previewing else { return }
        let n = Macros.clean(macroName)
        guard !n.isEmpty, n != nameHint else { return syncName(force: true) }
        if Macros.exists(n) { tell("there is already a macro called " + n) }
        else if e.recording { e.pending = n }
        else if let was = e.current { e.rename(was, n); owner = e.current }
        else if code.text.trimmedWS.isEmpty { e.pending = n }
        else { macroName = n; saveNamedMacro() }
        syncName(force: true)
    }

    // MARK: v45, the macro in the player: its KEY and AUTO-RUN (Marko, 30.11.2026: "I'm missing actually one switch for macro.
    // It means auto-run ... It needs to have some kind of tag to be active, how to run or how to load")

    private func keyOf(_ n: String) -> String {
        guard let t = e.settings.triggers[n], !t.key.isEmpty else { return "" }
        return (t.mods + [t.key]).joined(separator: "+")
    }
    private func keyChoiceLabel(_ k: String) -> String {
        if k.isEmpty { return "NONE" }
        let parts = k.split(separator: "+").map(String.init)
        return keyLabel(Binding(mods: Array(parts.dropLast()), key: parts.last ?? k))
    }
    private func keyControls(_ n: String) -> some View {
        let cur = keyOf(n)
        var choices = [""] + (1...12).map { "f\($0)" } + FnRow.KEYS.map { $0.name }
        if !cur.isEmpty && !choices.contains(cur) { choices.append(cur) }
        let sel = SwiftUI.Binding<String>(get: { cur }, set: { v in e.setFKey(n, v) })
        let auto = e.isAutoRun(n), learning = e.capturing == "learn:" + n, line = e.autoRunLine(n)
        return HStack(spacing: 8) {
            if line != "AUTO-RUN off" {          // what the switch and the key say already is not said twice
                Text(line.replacingOccurrences(of: "AUTO-RUN · ", with: "")).font(.system(size: 11)).foregroundColor(auto ? .on : .idle)
                    .lineLimit(1).truncationMode(.tail).help(line).accessibilityIdentifier("autorun-tag")
            }
            Text("KEY").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(.off).fixedSize()
            Picker("", selection: sel) {
                ForEach(choices, id: \.self) { (k: String) in Text(k == cur && !k.isEmpty ? keyLabel(e.settings.triggers[n].map { Binding(mods: $0.mods, key: $0.key) }) : keyChoiceLabel(k)).tag(k) }
            }.labelsHidden().pickerStyle(.menu).frame(width: 180).accessibilityIdentifier("macro-key").inRow("key")
            Button(learning ? "Press it now…" : "Press a key…") { e.learnKey(n) }.fixedSize()
                .help("the next key you press becomes this macro's key: an F key, a top-row key with Fn, or a chord with ctrl, alt or cmd")
                .accessibilityIdentifier("learn-key").inRow("learn")
            Button(action: { e.setAutoRun(n, !auto) }) {
                HStack(spacing: 6) { capsule(auto); Text("AUTO-RUN").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(auto ? .on : .idle) }
                    .fixedSize().contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("AUTO-RUN").accessibilityValue(auto ? "on" : "off")
            .help("on: active whenever Macro Recorder runs (its key works from the start; a macro without a key runs once at start). Off: its key does nothing")
            .accessibilityIdentifier("autorun").inRow("autorun")
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            categoryMenu("Mouse", "cursorarrow.motionlines") {
                Button("Click") { beginNewAction("MouseClick \"Left\", 100, 100", blank: true) }
                Button("Double click") { beginNewAction("MouseClick \"Left\", 100, 100, 2", blank: true) }
                Button("Right click") { beginNewAction("MouseClick \"Right\", 100, 100", blank: true) }
                Button("Move mouse") { beginNewAction("MouseMove 0, 0, 0, 0, 50, 0", blank: true) }
                Button("Drag mouse") { beginNewAction("MouseClickDrag \"Left\", 100, 100, 300, 300", blank: true) }
                Button("Mouse wheel") { beginNewAction("Send \"{WheelDown 3}\"") }
            }.inRow("mouse")
            categoryMenu("Text/key", "keyboard") {
                Button("Type text") { beginNewAction("SendText \"text\"", blank: true) }
                Button("Key press") { beginNewAction("Send \"A\"", blank: true) }
                Button("Shortcut") { beginNewAction("Send \"^c\"", blank: true) }
                Button("Set clipboard") { beginNewAction("A_Clipboard := \"text\"") }
            }.inRow("text")
            categoryMenu("Wait", "clock") {
                Button("Wait") { beginNewAction("Sleep 1000") }
                Button("Wait for image") { beginNewAction("WaitImage \"button.png\", 10") }
                Button("Wait for text") { beginNewAction("WaitText \"text\", 10") }
                Button("Wait for window") { beginNewAction("WinWaitActive \"App\", , 10") }
            }.inRow("wait")
            categoryMenu("Image/OCR", "viewfinder") {
                Button("Click image") { beginNewAction("ClickImage \"button.png\"") }
                Button("Click text") { beginNewAction("ClickText \"text\", 10") }
                Button("Find text") { beginNewAction("FindText(\"text\")") }
                Button("Snap button") { e.snap("") { file in if let file { beginNewAction("ClickImage \"\(file)\"") } } }
            }.inRow("image")
            categoryMenu("Misc", "ellipsis.circle") {
                Button("Activate window") { beginNewAction("WinActivate \"App\"") }
                Button("Run app or command") { beginNewAction("Run \"open -a App\"") }
                Button("Comment") { beginNewAction("; comment") }
                Button("Recalibrate") { if let current = e.current { e.recalibrate(current) } }
                // v45: what a key of the Mac's top row does (FnKey); a macro of only these lines with a key replaces that key
                Menu("Top-row key function") {
                    ForEach(FnRow.FUNCTIONS.map { $0.id }, id: \.self) { (f: String) in
                        Button(FnRow.function(f)?.label ?? f) { beginNewAction("FnKey \"" + f + "\"") }
                    }
                }
            }.inRow("misc")
            Spacer(minLength: 0)          // v64: the room of the pencil comes from here and from the padding of the two words
            HStack(spacing: 2) { quickMenu.inRow("quick"); quickEditor.inRow("quick-edit") }
            keypadSwitch
            keypadKeys.inRow("pad-keys")
        }
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 12)
        .background(Color.card)
    }

    // MARK: v61, LOCK (Marko, 27.12.2026: "Instead of edit button, make a lock. When I press lock, I cannot change anything in text")

    private var lockButton: some View {          // v67: the icon alone, in the lower right (Marko: "the lock can be without text")
        Button(action: setLock) {
            Image(systemName: code.locked ? "lock.fill" : "lock.open.fill").font(.system(size: 14, weight: .semibold))
                .foregroundColor(code.locked ? .on : .idle).frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(code.locked ? "LOCKED: nothing in the text can change; press to unlock" : "press to lock the text: nothing in it can change")
        .accessibilityIdentifier("lock").accessibilityLabel("Lock").accessibilityValue(code.locked ? "on" : "off")
    }
    private func setLock() {
        if !code.locked { applyEdit(); closeEditor() }
        code.locked.toggle()
        e.settings.editorLocked = code.locked; e.settings.save()
    }

    // MARK: v59, QUICK ASSIGN (Marko, 27.12.2026: "drop-down menu in the far right in the line of commands"): the 16 keypad keys

    private var quickMenu: some View {
        Menu {
            SwiftUI.Section("Store this macro under a key; ⌃⌥⌘ + the key runs it") {
                ForEach(QuickKeys.KEYS, id: \.id) { k in
                    Button(k.label + "    " + (e.quick.slots[k.id]?.name ?? "empty")) { quickAssign(k) }
                }
            }
        } label: {
            // v60: the signs of the keys this macro is on, in place of the words; more than eight stand in two lines
            let on = e.quick.signs(shownMacro), half = on.count > 8 ? 8 : on.count
            let words = on.isEmpty ? "Quick assign" : on.prefix(half).joined(separator: " ")
                + (on.count > half ? "\n" + on.dropFirst(half).joined(separator: " ") : "")
            Label(words, systemImage: "square.grid.3x3.fill").font(.system(size: on.count > 8 ? 10 : 12, weight: .semibold))
                .foregroundColor(e.quick.slots.isEmpty ? .idle : .on).frame(minWidth: 76, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate))
        }
        .menuStyle(.borderlessButton).fixedSize()
        .help("store this macro under a key of the numeric keypad; ⌃⌥⌘ and that key run it (a digit also on the number row)")
        .accessibilityIdentifier("quick-assign")
    }

    // MARK: v64, QUICK ASSIGN EDITOR (Marko, 27.12.2026: "so I can quickly switch to that macro under that number and do manual editing")

    private var quickEditor: some View {
        Menu {
            SwiftUI.Section("Quick Assign Editor: edit the macro under a key") {
                ForEach(QuickKeys.KEYS, id: \.id) { k in
                    Button(k.label + "    " + (e.quick.slots[k.id]?.name ?? "empty")) { openSlot(k.id) }.disabled(e.quick.slots[k.id] == nil)
                }
            }
        } label: {
            Image(systemName: "square.and.pencil").font(.system(size: 13, weight: .semibold)).foregroundColor(.sand)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width: 26, height: 32)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate))
        .help("Quick Assign Editor: pick a key of the keypad, its macro opens here for editing")
        .accessibilityIdentifier("quick-assign-editor").accessibilityLabel("Quick Assign Editor")
    }
    private func openSlot(_ id: String) {
        guard let s = e.quick.slots[id], confirmLeave("Opening " + s.name + " replaces it.") else { return }
        if let why = e.quickEdit(id) { return tell(why) }
        macroFieldFocused = false; showLibrary = false; dirty = false; previewing = false
        reload(); syncName(force: true)
        if code.locked { setLock() }
        code.setCaret(line: 1); code.view.window?.makeFirstResponder(code.view)
    }

    /// v64: the one switch of this window, orange on, gray off
    private func capsule(_ on: Bool) -> some View {
        Capsule().fill(on ? Color.on : .idle).frame(width: 30, height: 16)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(Color.ground).frame(width: 12, height: 12).padding(2) }
    }

    // MARK: v60, KEYPAD ALONE (Marko: "my numeric key become a hotkey trigger without any of modifier keys. So there should be a switch.")

    private var keypadSwitch: some View {
        let on = e.settings.keypadAlone
        return Button(action: { e.setKeypadAlone(!on) }) {
            HStack(spacing: 6) {          // v61: the word beside the switch, both on the row's middle line (Marko: "always align buttons")
                capsule(on).inRow("switch")
                Text("KEYPAD").font(.system(size: 12, weight: .semibold)).foregroundColor(on ? .on : .idle).inRow("word")
            }.fixedSize().frame(minHeight: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(!on ? "KEYPAD is off: every key types; ⌃⌥⌘ and the key run a macro" : e.settings.keypadRow ? KEYPAD_ROW_SAYS
              : "KEYPAD is on: a key of the numeric keypad with a macro runs it by itself and does not type")
        .accessibilityIdentifier("keypad-alone").accessibilityLabel("Keypad alone").accessibilityValue(on ? "on" : "off")
    }

    // MARK: v69, which keys KEYPAD takes (Marko: "I need to have another switch. Is it numeric keypad, or above the letters"). It always stands
    // there, gray and still while KEYPAD is off, so nothing in the row moves

    private var keypadKeys: some View {
        let on = e.settings.keypadAlone
        func part(_ word: String, _ row: Bool, _ width: CGFloat, _ help: String) -> some View {
            let chosen = e.settings.keypadRow == row
            return Button(action: { e.setKeypadRow(row) }) {
                Text(word).font(.system(size: 11, weight: .semibold)).foregroundColor(chosen && on ? .ground : .idle).frame(width: width, height: 24)
                    .background(RoundedRectangle(cornerRadius: 4).fill(chosen && on ? Color.on : .clear))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(chosen && !on ? Color.idle : .clear, lineWidth: 1)).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(help)
            .accessibilityIdentifier(row ? "keypad-keys-row" : "keypad-keys-numpad").accessibilityValue(chosen ? "on" : "off")
        }
        return HStack(spacing: 4) {
            part("NUMPAD", false, 64, "NUMPAD: the numeric keypad of the big keyboard runs the macros; the digits above the letters type")
            part("NUMBER ROW", true, 92, KEYPAD_ROW_SAYS)
        }
        .padding(4).background(RoundedRectangle(cornerRadius: 5).fill(Color.slate)).disabled(!on)
    }

    private func quickAssign(_ k: QuickKeys.Key) {
        if e.recording { _ = e.stopRecording(); if e.current == nil { code.load(e.text ?? "") } }
        leaveName()
        if !previewing && (dirty || e.current == nil) {          // what the window shows is what is stored: saved first
            guard !rows.isEmpty else { e.say("record or open a macro first", ORANGEC, 3); return }
            if e.current == nil && Macros.exists(nameToSave) { macroName = e.untitled() }
            saveNamedMacro()
            guard !dirty, e.current != nil else { return }
        }
        let n = previewing ? macroName : e.current ?? ""
        var r = e.quickAssign(k.id, n, overwrite: false)
        if case .taken(let was) = r {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "Do you want to overwrite macro " + was + "?"
            a.informativeText = "It is stored under " + Engine.quickLabel(k) + ". " + n + " takes its place there."
            a.addButton(withTitle: "Overwrite")
            a.addButton(withTitle: "Cancel")
            guard a.runModal() == .alertFirstButtonReturn else { return }
            r = e.quickAssign(k.id, n, overwrite: true)
        }
        if case .refused(let why) = r { e.say(why, ORANGEC, 4) }
    }

    // MARK: v66, the LIBRARY: the macros he saved; a click opens one in MACRO

    private var libraryList: [String] {
        let q = librarySearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return q.isEmpty ? Macros.list() : Macros.list().filter { $0.lowercased().contains(q) }
    }
    private var library: some View {
        let list = libraryList
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.off)
                TextField("Search the Library", text: $librarySearch).textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .monospaced)).accessibilityIdentifier("library-search")
                if !librarySearch.isEmpty {
                    Button(action: { librarySearch = "" }) { Image(systemName: "xmark.circle.fill").foregroundColor(.off) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).frame(height: 32).background(RoundedRectangle(cornerRadius: 5).fill(Color.slate))
            .padding(12).background(Color.card)
            List(list, id: \.self) { name in
                let info = Macros.info(name)
                HStack(spacing: 8) {
                    Button(action: { chooseMacro(name) }) {
                        HStack(spacing: 10) {
                            Image(systemName: e.current == name ? "circle.fill" : "doc.text")
                                .foregroundColor(e.current == name ? .on : .off).frame(width: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).font(.system(size: 13, weight: .medium, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                                Text(info.bad ? "cannot read" : (info.kind + " · "
                                    + (info.kind == "script" ? "\(info.lines) line" + (info.lines == 1 ? "" : "s") : "\(info.events) events")))
                                    .font(.system(size: 10)).foregroundColor(.off)
                            }
                            Spacer(minLength: 0)
                            if e.isAutoRun(name) {
                                Text("AUTO-RUN").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(.on).fixedSize()
                            }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help(name)
                    libraryButtons(name)
                }
                .padding(.vertical, 4)
                .listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .overlay {
                if list.isEmpty {
                    Text(librarySearch.isEmpty ? "No saved macros yet. Give a macro a name and it comes here." : "No macros match “\(librarySearch)”.")
                        .foregroundColor(.off)
                }
            }
        }
    }

    /// v68: Open, Run / Stop, Hotkey, Delete: the same widths in every row, so they stand under each other (Library.swift)
    private func libraryButtons(_ n: String) -> some View {
        let runs = e.isRunning(n), waits = e.capturing == "learn:" + n, t = e.settings.triggers[n]
        let key = t.map { keyLabel(Binding(mods: $0.mods, key: $0.key)) }
        return HStack(spacing: 8) {
            rowButton("open", n, "Open", 60, .sand, "opens it in the editor (MACRO)") { chooseMacro(n) }
            rowButton("run", n, runs ? "Stop" : "Run", 60, runs ? .on : .sand, runs ? "it runs: a click stops it" : "runs it now") { tell(e.libraryRun(n)) }
            rowButton("hotkey", n, waits ? "Press a key…" : key ?? "Hotkey", 190, waits ? .on : key == nil || t?.on != true ? .off : .sand,
                      waits ? "press any key or combination; Esc keeps the old one, a click here takes the key away"
                          : (key.map { $0 + (t?.on == true ? " plays it. " : " is switched off. ") } ?? "no key yet. ") + "A click waits for a new key") { e.hotkeyClick(n) }
            rowButton("delete", n, "Delete…", 72, .sand, "asks first; it stays in the recorded list") { askLibraryDelete(n) }
        }
    }
    private func rowButton(_ kind: String, _ n: String, _ title: String, _ width: CGFloat, _ color: Color, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(color).lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 6).frame(width: width, height: 28)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help).accessibilityIdentifier("library-" + kind).inRow("library-" + kind + ":" + n)
    }
    private func askLibraryDelete(_ n: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Delete " + n + " from the Library?"
        a.informativeText = Engine.DELETE_SAYS
        a.addButton(withTitle: "Delete"); a.addButton(withTitle: "Cancel")
        if a.runModal() == .alertFirstButtonReturn { tell(e.libraryDelete(n)) }
    }

    // MARK: v63, HISTORY; v66: under the open macro (Marko: "One is Macro, and this is something I recorded at this moment or before")

    private static let rowDate: DateFormatter = { let f = DateFormatter(); f.dateFormat = "d.M.yyyy HH:mm:ss"; return f }()

    private var recordedList: some View {
        let rows = e.history.rows
        return VStack(spacing: 0) {
            HStack {
                Button(action: { recordedOpen.toggle() }) {
                    HStack(spacing: 8) {
                        Image(systemName: recordedOpen ? "chevron.down" : "chevron.right").frame(width: 18)
                        Text("RECORDED, NEWEST FIRST (\(rows.count))")
                    }.font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(.off).fixedSize().contentShape(Rectangle())
                }.buttonStyle(.plain).help("show or hide the recordings").accessibilityIdentifier("recorded-toggle")
                Spacer()
                if recordedOpen { Button("Delete all…") { askDelete(rows.map(\.id), "all \(rows.count) recordings") }.disabled(rows.isEmpty).accessibilityIdentifier("history-delete-all") }
            }
            .padding(.horizontal, 10).frame(height: 30).background(Color.slate.opacity(0.7))
            if recordedOpen { List(rows) { r in historyRow(r).listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10)) }
                .listStyle(.plain).scrollContentBackground(.hidden).frame(minHeight: 60, maxHeight: 180)
                .overlay { if rows.isEmpty { Text("Nothing recorded yet. Every recording comes here by itself.").foregroundColor(.off) } }
            }
        }
    }

    private func historyRow(_ r: History.Row) -> some View {
        let shown = r.id == shownRow || (r.macro != nil && r.macro == e.current)
        let long: String = r.seconds < 60 ? String(format: "%.1f s", r.seconds) : "\(Int(r.seconds) / 60) min \(Int(r.seconds) % 60) s"
        var facts: String = Self.rowDate.string(from: r.recorded) + " · " + long
        facts += " · \(r.lines) line" + (r.lines == 1 ? "" : "s")
        if let m = r.macro { facts += " · in the Library as " + m }
        return HStack(spacing: 8) {
            Image(systemName: shown ? "circle.fill" : "clock.arrow.circlepath").foregroundColor(shown ? .on : .off).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                if renamingRow == r.id {
                    TextField("Name", text: $rowName).textFieldStyle(.roundedBorder).frame(maxWidth: 360).focused($rowNameFocused)
                        .onSubmit { endRename(r.id) }.onExitCommand { renamingRow = nil }.accessibilityIdentifier("history-name")
                } else {
                    Text(r.name).font(.system(size: 13, weight: .medium, design: .monospaced)).lineLimit(1)
                }
                Text(facts)
                    .font(.system(size: 10)).foregroundColor(.off).lineLimit(1)
            }
            Spacer()
            historyButtons(r)
        }
        .padding(.vertical, 4)
    }
    private func historyButtons(_ r: History.Row) -> some View {
        HStack(spacing: 8) {
            Button("Run") { tell(e.historyRun(r.id)) }.accessibilityIdentifier("history-run")
            Button("Open") { openRow(r) }.accessibilityIdentifier("history-open")
            Button(renamingRow == r.id ? "OK" : "Rename") {
                if renamingRow == r.id { endRename(r.id) } else { rowName = r.name; renamingRow = r.id; rowNameFocused = true }
            }.accessibilityIdentifier("history-rename")
            Button("Save to Library") { tell(e.historySave(r.id)) }.disabled(r.macro != nil).accessibilityIdentifier("history-save")
            Button("Delete…") { askDelete([r.id], r.name) }.accessibilityIdentifier("history-delete")
        }
    }
    private func tell(_ why: String?) { if let why { e.say(why, ORANGEC, 4) } }
    private func endRename(_ id: String) { tell(e.historyRename(id, rowName)); renamingRow = nil }
    private func openRow(_ r: History.Row) {
        guard confirmLeave("Opening " + r.name + " replaces it.") else { return }
        if let why = e.historyOpen(r.id) { return tell(why) }
        dirty = false; previewing = false; macroFieldFocused = false; showLibrary = false
        reload(); syncName(force: true)
    }
    private func askDelete(_ ids: [String], _ what: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Delete " + what + " from the recorded macros?"
        a.informativeText = "Gone from the disk for good. Macros you saved stay in the Library."
        a.addButton(withTitle: "Delete"); a.addButton(withTitle: "Cancel")
        if a.runModal() == .alertFirstButtonReturn { tell(e.historyDelete(ids)) }
    }

    // MARK: the script view, drawn as a code editor (ScriptView.swift): line numbers, colours, indentation

    private var actionTable: some View {
        VStack(spacing: 0) {
            scriptList
            if actionEditorOpen {
                actionEditor
            }
            HStack(spacing: 8) {          // v67: always here; the lock stands where Save changes stood
                TextField("Find", text: $search).frame(width: 180).onSubmit { code.find(search, next: true) }.inRow("find")
                TextField("Replace", text: $replace).frame(width: 180).inRow("replace-with")
                Button("Replace all") { replaceAll() }.inRow("replace-all")
                Spacer(minLength: 8)
                lockButton.inRow("lock")
            }
            .padding(.horizontal, 12).padding(.vertical, 8).background(Color.card)
            .background(Button("") { leaveName(); saveNamedMacro() }.keyboardShortcut("s", modifiers: .command).opacity(0).accessibilityHidden(true))
        }
    }

    private var scriptList: some View {
        CodeEditorView(code: code)
            .overlay {
                if code.text.isEmpty && !e.recording {
                    VStack(spacing: 8) {
                        Image(systemName: "record.circle").font(.system(size: 38)).foregroundColor(.off)
                        Text("Record a new macro, or write one here.").foregroundColor(.off)
                    }.allowsHitTesting(false)
                }
            }
    }

    private var statusBar: some View {
        HStack {
            let actionCount = rows.filter { $0.action.caseInsensitiveCompare("Comment") != .orderedSame }.count
            if showLibrary {
                Text("\(libraryList.count) saved macros")
            } else {
                Text("\(actionCount) action\(actionCount == 1 ? "" : "s")")
            }
            if shownRow != nil && !showLibrary { Text("· kept by itself, a name puts it into the Library") }
            if let k = e.quickOpen, e.current == nil, !showLibrary { Text("· the copy on quick key " + k + ", kept there") }
            if !saveWord.isEmpty && !showLibrary {          // v67: one width for both words, nothing beside it moves
                Text("· unsaved").hidden().overlay(alignment: .leading) { Text("· " + saveWord).foregroundColor(hasUnsaved ? .amber : .off).fixedSize() }
                    .accessibilityIdentifier("save-state")
            }
            if e.recording { Text("· recording \(e.pending ?? "")").foregroundColor(.rec) }
            if e.playing { Text("· playing \(e.playName)").foregroundColor(.on) }
            if !showLibrary, let why = code.problems[code.caretLine] {
                Text("! line \(code.caretLine): \(why)" + (code.locked ? "" : "  ·  Tab corrects it")).foregroundColor(.amber).lineLimit(1)
            }
            Spacer()
            if showLibrary {
                Text(e.note).lineLimit(1).truncationMode(.middle)          // v68: a key refused, a macro deleted: said here too
            } else {
                TextField("Search the text", text: $search).frame(width: 210).onSubmit { code.find(search, next: true) }
                Text(duration).font(.system(size: 11, design: .monospaced))
            }
        }
        .font(.system(size: 11)).foregroundColor(.off)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Color.card)
    }

    // MARK: the action editor: ONE dialog for insert and edit, with CAPTURE on every action that has something to capture

    private var editorHeading: String {
        let what = editorKind.title.uppercased()
        if editingAction == nil { return "INSERT " + what }
        let n = (rows.firstIndex(where: { $0.id == editingAction }) ?? -1) + 1
        return "EDIT " + what + (n > 0 ? " · LINE \(n)" : "")
    }

    private var actionEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(editorHeading).font(.system(size: 11, weight: .bold, design: .monospaced))
                Spacer()
                if editingAction != nil {
                    Text("what you changed here is applied as you leave the line")
                        .font(.system(size: 10)).foregroundColor(.off)
                }
            }
            actionEditorFields
            if !captureNote.isEmpty {
                Text(captureNote).font(.system(size: 11, design: .monospaced)).foregroundColor(.on)
            }
            HStack(spacing: 8) {
                editorField("Label") { TextField("Optional label", text: $editLabel).frame(width: 150) }
                editorField("Comment") { TextField("Optional comment", text: $editComment) }
                Spacer()
                Button("Cancel") { closeEditor() }.keyboardShortcut(.cancelAction)
                Button("OK") { commitActionEdit() }.keyboardShortcut(.defaultAction).disabled(!editorValid)
                Button("Help") { docs() }
            }
        }
        .padding(14)
        .background(Color.card)
    }

    @ViewBuilder
    private var actionEditorFields: some View {
        switch editorKind {
        case .sleep:
            HStack(alignment: .bottom, spacing: 14) {
                editorField("Milliseconds") { TextField("1000", text: $sleepMs).frame(width: 120).accessibilityIdentifier("sleep-ms") }
                if editingAction != nil {
                    Toggle("Change all sleeps", isOn: $allSleeps).toggleStyle(.checkbox).accessibilityIdentifier("all-sleeps")
                        .help("every Sleep of this macro gets this time")
                }
            }
        case .mouseMove:
            Text("The mouse jumps to the start, then moves to the end over the duration. Leave the start empty to move straight to the end.")
                .font(.system(size: 11)).foregroundColor(.off)
            Toggle("Relative to the current mouse position", isOn: $mouseRelative)
            HStack(alignment: .bottom, spacing: 10) {
                coordinateField("Start X", $mouseStartX)
                coordinateField("Start Y", $mouseStartY)
                coordinateField("End X", $mouseEndX)
                coordinateField("End Y", $mouseEndY)
                coordinateField("Duration", $mouseDuration, suffix: "ms", width: 110)
            }
            HStack(spacing: 8) {
                CaptureButton(slot: "mstart", title: "CAPTURE START", help: "Then click where the move starts") { captureMovePoint(start: true) }
                CaptureButton(slot: "mend", title: "CAPTURE END", help: "Then click where the move ends") { captureMovePoint(start: false) }
                CaptureButton(slot: "mdrag", title: "CAPTURE START → END", help: "Then press at the start, drag, release at the end") { captureMoveDrag() }
                Spacer()
            }
        case .mouseClick:
            HStack(alignment: .bottom, spacing: 10) {
                editorField("Button") {
                    Picker("", selection: $mouseButton) {
                        Text("Left").tag("Left")
                        Text("Right").tag("Right")
                        Text("Middle").tag("Middle")
                    }.labelsHidden().frame(width: 120)
                }
                coordinateField("X", $clickX, width: 90)
                coordinateField("Y", $clickY, width: 90)
                coordinateField("Count", $mouseCount, width: 70)
                CaptureButton(slot: "click", title: "CAPTURE CLICK", help: "Then click anywhere on the screen: position, button and click count are filled in") { captureClick() }
                Spacer()
            }
            Text("CAPTURE CLICK hides this window; click where you want it. The click is only registered, the app under it does not get it.")
                .font(.system(size: 11)).foregroundColor(.off)
        case .mouseDrag:
            HStack(alignment: .bottom, spacing: 10) {
                editorField("Button") {
                    Picker("", selection: $mouseButton) {
                        Text("Left").tag("Left")
                        Text("Right").tag("Right")
                        Text("Middle").tag("Middle")
                    }.labelsHidden().frame(width: 120)
                }
                coordinateField("Start X", $mouseStartX, width: 90)
                coordinateField("Start Y", $mouseStartY, width: 90)
                coordinateField("End X", $mouseEndX, width: 90)
                coordinateField("End Y", $mouseEndY, width: 90)
                CaptureButton(slot: "drag", title: "CAPTURE DRAG", help: "Then press at the start, drag, release at the end") { captureDrag() }
                Spacer()
            }
        case .wheel:
            Text("Scroll the wheel by notches: up, down, left or right.")
                .font(.system(size: 11)).foregroundColor(.off)
            HStack(alignment: .bottom, spacing: 10) {
                editorField("Direction") {
                    Picker("", selection: $wheelDir) {
                        Text("Up").tag("Up")
                        Text("Down").tag("Down")
                        Text("Left").tag("Left")
                        Text("Right").tag("Right")
                    }.labelsHidden().frame(width: 110)
                }
                coordinateField("Notches", $wheelAmount, width: 90)
                CaptureButton(slot: "scroll", title: "CAPTURE SCROLL", help: "Then scroll: direction and amount are filled in") { captureScroll() }
                Spacer()
            }
        case .keyPress:
            Text("Press CAPTURE KEY, then press the key: Enter, Esc, Tab, the arrows, F keys, or a shortcut with ⌘ ⌥ ⌃ ⇧. Typing its name works too.")
                .font(.system(size: 11)).foregroundColor(.off)
            HStack(alignment: .bottom, spacing: 10) {
                editorField("Key press option") {
                    Picker("", selection: $keyOption) {
                        Text("Press & release").tag("Press & release")
                        Text("Key down").tag("Key down")
                        Text("Key up").tag("Key up")
                    }.labelsHidden().frame(width: 150)
                }
                editorField("Key") { TextField("Enter, F5, ^c, a", text: $keyName).frame(width: 150) }
                coordinateField("Count", $keyCount, width: 70)
                CaptureButton(slot: "key", title: "CAPTURE KEY", help: "Then press the key or the shortcut: it is written here instead of acting on this window") { captureKey() }
                Spacer()
            }
            if keyOption != "Press & release" {
                Text("Key down and Key up take the last key of a shortcut only: hold the modifiers with their own Key down lines.")
                    .font(.system(size: 11)).foregroundColor(.off)
            }
        case .text:
            Text("Type exactly this text, including spaces and line breaks. Nothing to capture here: type or paste it.")
                .font(.system(size: 11)).foregroundColor(.off)
            TextEditor(text: $actionText)
                .font(.system(size: 12, design: .monospaced))
                .frame(minHeight: 60, maxHeight: 100)
                .scrollContentBackground(.hidden)
                .background(Color.ground)
        case .generic:
            HStack(spacing: 8) {
                editorField("Action") { TextField("Action", text: $editAction).frame(width: 150) }
                editorField("Value") { TextField("Value", text: $editValue) }
            }
            genericCaptures
        }
    }

    private var lowerAction: String { editAction.trimmedWS.lowercased() }

    /// which argument of the command is a picture, a search area, a window name
    private var pictureIndex: Int? {
        switch lowerAction {
        case "clickimage", "waitimage", "findimage", "imageexist": return 0
        case "imagesearch": return 6
        default: return nil
        }
    }
    private var areaIndex: Int? {
        switch lowerAction {
        case "clicktext", "waittext": return 2
        case "findtext": return 1
        case "ocrtext": return 0
        default: return nil
        }
    }
    private var windowIndex: Int? {
        switch lowerAction {
        case "winactivate", "winwaitactive", "winexist", "winactive", "winminimize", "winmaximize", "winrestore",
             "winmovetop", "winmovebottom", "winsnap", "axclick", "menuselect": return 0
        case "wingetpos", "winmove": return 4
        default: return nil
        }
    }

    @ViewBuilder
    private var genericCaptures: some View {
        let picture = pictureIndex, area = areaIndex, win = windowIndex
        if picture != nil || area != nil || win != nil || lowerAction == "pixelgetcolor" {
            HStack(spacing: 8) {
                if let p = picture {
                    CaptureButton(slot: "picture", title: "CAPTURE PICTURE", help: "Then drag over the button or the part of the screen to look for") { capturePicture(p) }
                    Menu("Stored pictures") {
                        ForEach(Pictures.list(), id: \.self) { f in
                            Button(f) { patchArg(p, f, quoted: true); captureNote = "picture " + f }
                        }
                    }.menuStyle(.borderlessButton).fixedSize()
                }
                if let a = area {
                    CaptureButton(slot: "region", title: "CAPTURE REGION", help: "Then press at one corner, drag, release at the other: the search is limited to that rectangle") { captureRegion(a) }
                }
                if let w = win {
                    CaptureButton(slot: "window", title: lowerAction == "winmove" ? "CAPTURE WINDOW + PLACE" : "CAPTURE WINDOW",
                                  help: "Then click the window: its app name is filled in") { captureWindow(w) }
                }
                if lowerAction == "pixelgetcolor" {
                    CaptureButton(slot: "pixel", title: "CAPTURE POINT + COLOUR", help: "Then click the pixel: x and y are filled in and its colour is shown") { capturePixel() }
                }
                Spacer()
            }
        }
    }

    private func coordinateField(_ title: String, _ text: SwiftUI.Binding<String>, suffix: String = "", width: CGFloat = 120) -> some View {
        editorField(title) {
            HStack {
                TextField(title, text: text)
                if !suffix.isEmpty { Text(suffix).foregroundColor(.off) }
            }.frame(width: width)
        }
    }

    private func editorField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 10)).foregroundColor(.off)
            content()
        }
    }

    private func transportButton(_ title: String, _ icon: String, _ color: Color, width: CGFloat = 66, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.system(size: 12, weight: .semibold))
                .foregroundColor(color).fixedSize().padding(.horizontal, 6).frame(minWidth: width, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate))
        }.buttonStyle(.plain)
    }

    private func categoryMenu<Content: View>(_ title: String, _ icon: String, @ViewBuilder content: () -> Content) -> some View {
        Menu(content: content) {
            Label(title, systemImage: icon).font(.system(size: 12, weight: .semibold))
                .foregroundColor(.sand).frame(minWidth: 76, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.slate))
        }.menuStyle(.borderlessButton).fixedSize()          // v59: as wide as its word, so the row has room for Quick assign
    }

    private func toolbarButton(_ title: String, pad: CGFloat = 7, color: Color = .sand, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(.plain).font(.system(size: 12, weight: .medium))
            .fixedSize().foregroundColor(color).padding(.horizontal, pad).padding(.vertical, 5).contentShape(Rectangle())
    }

    // MARK: CAPTURE: each one fills the fields of the dialog it is pressed in (InputCapture.swift)

    private func whole(_ v: CGFloat) -> String { String(Int(v.rounded())) }

    private func captureKey() {
        InputCapture.shared.key("key") { mods, name in
            keyName = ScriptKeys.field(mods, name)
            captureNote = "captured key: " + keyName
        }
    }

    private func captureClick() {
        InputCapture.shared.click("click", count: true) { p, button, count, _ in
            clickX = whole(p.x); clickY = whole(p.y); mouseButton = button; mouseCount = String(count)
            captureNote = "captured \(button) click at \(whole(p.x)), \(whole(p.y))" + (count > 1 ? " × \(count)" : "")
        }
    }

    private func captureMovePoint(start: Bool) {
        InputCapture.shared.click(start ? "mstart" : "mend") { p, _, _, _ in
            if start { mouseStartX = whole(p.x); mouseStartY = whole(p.y) } else { mouseEndX = whole(p.x); mouseEndY = whole(p.y) }
            captureNote = "captured the \(start ? "start" : "end") at \(whole(p.x)), \(whole(p.y))"
        }
    }

    private func captureMoveDrag() {
        InputCapture.shared.drag("mdrag") { a, b, _ in
            mouseStartX = whole(a.x); mouseStartY = whole(a.y); mouseEndX = whole(b.x); mouseEndY = whole(b.y)
            captureNote = "captured the move from \(whole(a.x)), \(whole(a.y)) to \(whole(b.x)), \(whole(b.y))"
        }
    }

    private func captureDrag() {
        InputCapture.shared.drag("drag") { a, b, button in
            mouseButton = button
            mouseStartX = whole(a.x); mouseStartY = whole(a.y); mouseEndX = whole(b.x); mouseEndY = whole(b.y)
            captureNote = "captured the drag from \(whole(a.x)), \(whole(a.y)) to \(whole(b.x)), \(whole(b.y))"
        }
    }

    private func captureScroll() {
        InputCapture.shared.scroll("scroll") { direction, amount in
            wheelDir = direction; wheelAmount = String(amount)
            captureNote = "captured scroll \(direction) × \(amount)"
        }
    }

    private func capturePicture(_ index: Int) {
        InputCapture.shared.picture("picture") { file in
            guard let file else { captureNote = "no picture taken"; return }
            patchArg(index, file, quoted: true)
            captureNote = "captured picture " + file
        }
    }

    private func captureRegion(_ index: Int) {
        InputCapture.shared.drag("region") { a, b, _ in
            let x = min(a.x, b.x), y = min(a.y, b.y), w = abs(a.x - b.x), h = abs(a.y - b.y)
            guard w >= 2, h >= 2 else { captureNote = "drag a rectangle, not a click"; return }
            patchArg(index, "rect:\(whole(x)),\(whole(y)),\(whole(w)),\(whole(h))", quoted: true, pad: index == 2 ? [1: "10"] : [:])
            captureNote = "captured the region \(whole(x)), \(whole(y)), \(whole(w)) × \(whole(h))"
        }
    }

    private func captureWindow(_ index: Int) {
        InputCapture.shared.window("window") { w in
            guard let w else { captureNote = "no window under that click"; return }
            if lowerAction == "winmove" {
                patchArg(0, whole(w.frame.minX), quoted: false); patchArg(1, whole(w.frame.minY), quoted: false)
                patchArg(2, whole(w.frame.width), quoted: false); patchArg(3, whole(w.frame.height), quoted: false)
            }
            patchArg(index, w.app, quoted: true)
            captureNote = "captured window " + w.app + (w.title.isEmpty ? "" : " · " + w.title)
        }
    }

    private func capturePixel() {
        InputCapture.shared.click("pixel", colour: true) { p, _, _, colour in
            patchArg(0, whole(p.x), quoted: false); patchArg(1, whole(p.y), quoted: false)
            captureNote = "captured the point \(whole(p.x)), \(whole(p.y)) · colour " + (colour ?? "unknown (Screen Recording?)")
        }
    }

    /// writes one argument of the Value field (a command with arguments split at the commas), keeping the rest
    private func patchArg(_ index: Int, _ text: String, quoted: Bool, pad: [Int: String] = [:]) {
        var split = ArgList.split(editValue)
        while split.args.count <= index { split.args.append("") }
        for (i, d) in pad where i < index && split.args[i].isEmpty { split.args[i] = d }
        split.args[index] = quoted ? ArgList.quote(text) : text
        editValue = ArgList.join(split)
    }

    // MARK: what the dialog says, as a line of script

    private func composed() -> (action: String, value: String) {
        switch editorKind {
        case .mouseMove:
            let sx = mouseStartX.trimmedWS, sy = mouseStartY.trimmedWS, ex = mouseEndX.trimmedWS, ey = mouseEndY.trimmedWS
            let dur = mouseDuration.trimmedWS.isEmpty ? "0" : mouseDuration.trimmedWS
            if !mouseRelative && sx.isEmpty && sy.isEmpty { return ("MouseMove", "\(ex), \(ey)") }
            if !mouseRelative && sx == ex && sy == ey && dur == "0" { return ("MouseMove", "\(ex), \(ey)") }
            return ("MouseMove", [sx, sy, ex, ey, dur, mouseRelative ? "1" : "0"].joined(separator: ", "))
        case .mouseClick:
            let x = clickX.trimmedWS, y = clickY.trimmedWS, count = max(1, Int(mouseCount.trimmedWS) ?? 1)
            if clickStyle == "Click" {
                var v = "\(x), \(y)"
                if mouseButton != "Left" { v += ", " + ArgList.quote(mouseButton) }
                if count > 1 { v += ", \(count)" }
                return ("Click", v)
            }
            return ("MouseClick", ArgList.quote(mouseButton) + ", \(x), \(y)" + (count > 1 ? ", \(count)" : ""))
        case .mouseDrag:
            return ("MouseClickDrag", [ArgList.quote(mouseButton), mouseStartX.trimmedWS, mouseStartY.trimmedWS,
                                       mouseEndX.trimmedWS, mouseEndY.trimmedWS].joined(separator: ", "))
        case .wheel:
            let n = max(1, Int(wheelAmount.trimmedWS) ?? 1)
            return ("Send", ArgList.quote(n == 1 ? "{Wheel\(wheelDir)}" : "{Wheel\(wheelDir) \(n)}"))
        case .keyPress:
            let name = keyName.trimmedWS
            let count = max(1, Int(keyCount.trimmedWS) ?? 1)
            let isExpression = name.contains("{") || (name.count > 1 && "^!+#".contains(name.first!))
            var bare = name
            while let f = bare.first, "^!+#".contains(f), bare.count > 1 { bare.removeFirst() }
            bare = bare.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
            if keyOption == "Key down" { return ("Send", ArgList.quote("{\(bare) down}")) }
            if keyOption == "Key up" { return ("Send", ArgList.quote("{\(bare) up}")) }
            if isExpression { return ("Send", ArgList.quote(String(repeating: name, count: count))) }
            return ("Send", ArgList.quote(count > 1 ? "{\(name) \(count)}" : "{\(name)}"))
        case .sleep:
            return ("Sleep", sleepMs.trimmedWS)
        case .text:
            return ("SendText", ArgList.quote(actionText))
        case .generic:
            return (editAction.trimmedWS, editValue)
        }
    }

    private func signature() -> String {
        let c = composed()
        return [c.action, c.value, editLabel, editComment, allSleeps ? "all" : ""].joined(separator: "\u{1}")
    }

    private var editorValid: Bool {
        func n(_ s: String) -> Bool { ActionForms.isNum(s) }
        switch editorKind {
        case .mouseMove:
            let startBlank = mouseStartX.trimmedWS.isEmpty && mouseStartY.trimmedWS.isEmpty
            let startOK = startBlank ? !mouseRelative : (n(mouseStartX) && n(mouseStartY))
            return startOK && n(mouseEndX) && n(mouseEndY) && n(mouseDuration)
        case .mouseClick: return n(clickX) && n(clickY) && (Int(mouseCount.trimmedWS) ?? 0) > 0
        case .mouseDrag: return n(mouseStartX) && n(mouseStartY) && n(mouseEndX) && n(mouseEndY)
        case .wheel: return (Int(wheelAmount.trimmedWS) ?? 0) > 0
        case .keyPress: return !keyName.trimmedWS.isEmpty
        case .sleep: return (Double(sleepMs.trimmedWS) ?? -1) >= 0
        case .text: return editingAction != nil || !actionText.isEmpty
        case .generic: return !editAction.trimmedWS.isEmpty
        }
    }

    // MARK: opening, switching and closing the editor

    private func closeEditor() {
        InputCapture.shared.cancel()                 // a capture left armed would outlive its dialog
        actionEditorOpen = false
        editingAction = nil
        insertAfter = nil
        captureNote = ""
    }

    /// Writes what the dialog says into the script (in memory; the file is saved by Save). Returns false when nothing was changed.
    /// This is what happens to the changes of a line you leave: they are applied, never silently dropped. A NEW action that was not
    /// touched since it was opened is dropped instead (it would only be the template).
    @discardableResult
    private func applyEdit() -> Bool {
        guard actionEditorOpen, signature() != editBaseline else { return false }
        guard editorValid else {
            e.say("the changes to the line you left were not applied: a field is empty or is not a number", ORANGEC, 3)
            return false
        }
        let c = composed()
        let made = ActionRow(id: 0, source: (c.action + " " + c.value).trimmedWS, action: c.action, value: c.value, label: editLabel, comment: editComment).rendered
        var ls = code.lines
        let line: Int                                // from 0, where the caret stands afterwards
        if let id = editingAction {
            guard id < ls.count else { return false }
            line = id
            ls[id] = String(ls[id].prefix { $0 == " " || $0 == "\t" }) + made
        } else {
            // a new line goes under the line of the caret; an empty line is used up
            let at = min(insertAfter ?? ls.count - 1, ls.count - 1)
            let indent = String(ls[at].prefix { $0 == " " || $0 == "\t" })
            if ls[at].trimmedWS.isEmpty { line = at; ls[at] = indent + made } else { line = at + 1; ls.insert(indent + made, at: line) }
            if line == ls.count - 1 { ls.append("") }
        }
        var text = ls.joined(separator: "\n")
        if editorKind == .sleep && allSleeps { text = Script.allSleeps(text, to: c.value) }
        applying = true
        let done = code.writeAll(text)               // one undo step
        if done { code.setCaret(line: line + 1, col: (code.lines[line] as NSString).length) }
        applying = false
        guard done else { return false }
        editBaseline = signature()
        return true
    }

    private func commitActionEdit() {
        applyEdit()
        closeEditor()
        code.view.window?.makeFirstResponder(code.view)
    }

    private func beginActionEdit(_ given: ActionRow) {
        guard !code.locked else { code.refused?(); return }
        applyEdit()
        InputCapture.shared.cancel()
        let row = rows.first(where: { $0.id == given.id }) ?? given
        showLibrary = false
        editingAction = row.id
        insertAfter = nil
        actionEditorOpen = true
        captureNote = ""
        editAction = row.action
        editValue = row.value
        editLabel = row.label
        editComment = row.comment
        editorKind = ActionEditorKind.from(row)
        allSleeps = false
        loadFields(row)
        editBaseline = signature()
    }

    private func beginNewAction(_ source: String, blank: Bool = false) {
        guard let row = RecorderRows.parse(source + "\n").first else { return }
        guard !code.locked else { code.refused?(); return }
        applyEdit()
        let after = code.caretLine - 1
        showLibrary = false
        InputCapture.shared.cancel()
        editingAction = nil
        insertAfter = after
        actionEditorOpen = true
        captureNote = ""
        editAction = row.action
        editValue = row.value
        editLabel = ""
        editComment = ""
        editorKind = ActionEditorKind.from(row)
        allSleeps = false
        loadFields(row)
        if blank { blankFields() }
        editBaseline = signature()
    }

    private func loadFields(_ row: ActionRow) {
        switch editorKind {
        case .mouseMove:
            if let m = ActionForms.move(row.value) {
                mouseStartX = m.sx; mouseStartY = m.sy; mouseEndX = m.ex; mouseEndY = m.ey; mouseDuration = m.dur; mouseRelative = m.rel
            }
        case .mouseClick:
            if let c = ActionForms.click(row.action, row.value) {
                clickStyle = row.action.lowercased() == "click" ? "Click" : "MouseClick"
                clickX = c.x; clickY = c.y; mouseButton = c.button; mouseCount = c.count
            }
        case .mouseDrag:
            if let d = ActionForms.drag(row.value) {
                mouseButton = d.button; mouseStartX = d.x1; mouseStartY = d.y1; mouseEndX = d.x2; mouseEndY = d.y2
            }
        case .wheel:
            if let w = ActionForms.wheel(row.value) { wheelDir = w.dir; wheelAmount = w.amount }
        case .keyPress:
            if let k = ActionForms.key(row.value) { keyName = k.name; keyOption = k.option; keyCount = k.count }
        case .text:
            actionText = ActionForms.text(row.value) ?? ""
        case .sleep:
            sleepMs = ActionForms.sleep(row.value) ?? ""
        case .generic:
            break
        }
    }

    /// a new action starts empty where a default would be dangerous (a click at 100, 100 or a typed "A" nobody asked for)
    private func blankFields() {
        switch editorKind {
        case .mouseMove:
            mouseStartX = ""; mouseStartY = ""; mouseEndX = ""; mouseEndY = ""; mouseDuration = "0"; mouseRelative = false
        case .mouseClick:
            clickX = ""; clickY = ""
        case .mouseDrag:
            mouseStartX = ""; mouseStartY = ""; mouseEndX = ""; mouseEndY = ""
        case .keyPress:
            keyName = ""; keyOption = "Press & release"; keyCount = "1"
        case .text:
            actionText = ""
        default:
            break
        }
    }

    // MARK: the script

    private func reload() {
        if previewing && Date().timeIntervalSince(previewAt) < 300 { return }      // a picture of another macro is on show (UIApi)
        previewing = false
        let text = e.text ?? e.current.flatMap { Macros.read($0).text } ?? (readText(LAST_AHK) ?? "")
        if text != code.text { closeEditor() }       // a dialog over a line of the macro that goes
        shownRow = e.current == nil && e.text != nil ? e.settings.historyRow : nil
        code.load(text)                              // the same text again changes nothing: the caret and undo stay
        owner = e.current
        if !macroFieldFocused {
            syncName()
        }
        dirty = false
    }

    // MARK: v67, AUTOSAVE (Marko, 27.12.2026: "after everything I type, changes are saved automatically after 2 seconds. When I stop typing")

    private func saveSoon() {
        saveTimer?.cancel()
        let w = DispatchWorkItem { flush() }
        saveTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: w)
    }
    /// what is typed is in its file now: 2 s after the last key, and at once on another macro, a tab, Play, Record, closing, quitting.
    /// true = nothing is left unsaved. An emptied text is never written by itself: cmd S does it, or the question when he leaves it.
    @discardableResult private func flush() -> Bool {
        saveTimer?.cancel(); saveTimer = nil
        guard dirty, !previewing else { return true }
        guard !code.text.trimmedWS.isEmpty else { return !hasUnsaved }
        if owner == nil && e.current == nil && !e.recording { saveNamedMacro(quiet: true) } else {
            // the file it came from; when that is gone (deleted meanwhile) a new Untitled one, never another macro
            let r = e.saveScript(owner.flatMap { Macros.exists($0) ? $0 : nil } ?? e.untitled(), code.text)
            if r.ok { dirty = false } else { e.say(r.warn ?? "not saved", REDC, 4) }
        }
        if !dirty { bridge.dirty = false; bridge.unsaved = actionEditorOpen }          // the door asks before the window is drawn again
        return !dirty
    }
    /// a button takes him elsewhere: the name, the open dialog and the text are kept first
    private func settle() { leaveName(); applyEdit(); flush() }

    /// what the autosave could not keep (an emptied macro, a file that cannot be written): ask before it is replaced
    private func confirmLeave(_ what: String) -> Bool {
        leaveName()
        applyEdit()
        if flush() { return true }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Save the changes to " + nameToSave + "?"
        a.informativeText = "You changed the script and did not save it. " + what
        a.addButton(withTitle: "Save")
        a.addButton(withTitle: "Don't save")
        a.addButton(withTitle: "Cancel")
        switch a.runModal() {
        case .alertFirstButtonReturn:
            saveNamedMacro()
            return !dirty
        case .alertSecondButtonReturn:
            dirty = false
            return true
        default:
            return false
        }
    }

    private func chooseMacro(_ name: String) {
        guard confirmLeave("Opening " + name + " replaces it.") else { return }
        guard e.loadMacro(name, quiet: true) else { return }
        showLibrary = false
        dirty = false
        previewing = false
        reload(); syncName(force: true)
    }

    private func replaceAll() {
        guard !search.isEmpty else { return }
        applyEdit()
        closeEditor()
        code.writeAll(code.text.replacingOccurrences(of: search, with: replace))
    }

    /// the name in the box, or the one the macro has while the box is empty
    private var nameToSave: String { let n = Macros.clean(macroName); return n.isEmpty ? nameHint : n }

    private func saveNamedMacro(quiet: Bool = false) {          // v67: quiet = the autosave: no word, and his typing in a dialog or the name box goes on
        if !quiet { applyEdit() }                    // what is typed in the editor is part of what is saved
        if e.recording {
            _ = e.stopRecording()
            if !dirty, let text = e.text { code.load(text) }
        }
        let name = !quiet ? nameToSave : Macros.exists(nameHint) ? e.untitled() : nameHint
        if let current = e.current, current != name {
            if Macros.exists(name) {
                e.say("a macro called \(name) already exists", ORANGEC, 3)
                return
            }
            e.rename(current, name)
            guard e.current == name else { return }
        } else if e.current == nil && Macros.exists(name) {
            e.say("choose that saved macro to edit it, or use a new name", ORANGEC, 3)
            return
        }
        let copyOf = e.current == nil ? e.quickOpen : nil          // v64: a key's own copy saved as a macro: the key follows that macro
        let result = e.saveScript(name, code.text)
        if !result.ok {
            e.say(result.warn ?? "not saved", REDC, 4)
        } else {
            if let k = copyOf, e.quick.slots[k]?.text == code.text { _ = e.quick.assign(k, name, overwrite: true) }
            e.current = name
            e.text = code.text
            e.settings.current = name
            _ = Slots.autoPlace(&e.settings.slots, name)
            e.settings.save()
            if let r = shownRow { e.historySaved(r, as: name); shownRow = nil }          // v63: the row follows the macro from now on
            e.pending = nil
            if !quiet { macroFieldFocused = false }
            owner = name; nameHint = name
            dirty = false
            previewing = false
            syncName(force: !quiet)
            if !quiet { if let warning = result.warn { e.say(warning, ORANGEC, 4) } else { e.say("saved " + name, GREENC, 1.6) } }
        }
        e.changed()
    }

    private func newMacro() {
        guard confirmLeave("A new macro replaces it.") else { return }
        if e.recording { _ = e.stopRecording() }
        closeEditor()
        owner = nil
        e.current = nil; e.quickOpen = nil
        e.text = nil
        e.settings.current = nil
        e.pending = nil; e.settings.historyRow = nil; shownRow = nil; showLibrary = false
        e.settings.save()
        code.load("")
        previewing = false
        dirty = true
        syncName(force: true)
        macroFieldFocused = true
        e.changed()
    }

    private func editCurrent() {
        if let id = selected, let row = rows.first(where: { $0.id == id }) { beginActionEdit(row) }
    }

    /// PLAY plays what the window shows; v67: saved first (a preview, or a file that cannot be written: the text itself runs)
    private func playShown() {
        if e.playing || e.recording { e.togglePlay(); return }
        applyEdit(); flush()
        if dirty && !rows.isEmpty {
            e.runScript(code.text, selectedName)
        } else {
            e.togglePlay()
        }
    }

    private func playFromSelection() {
        applyEdit()
        e.runScript(code.lines[(code.caretLine - 1)...].joined(separator: "\n"), selectedName + " · from selected action")
    }

    // MARK: the window's own API (UIApi.swift): open, show another macro, open a dialog, for screenshots and tests

    private func runBridge(_ c: [String: Any]) {
        switch c["op"] as? String ?? "" {
        case "preview":
            let name = c["macro"] as? String ?? ""
            guard let text = Macros.read(name).text else { return }
            closeEditor()
            shownRow = nil; showLibrary = false
            code.load(text)
            code.setCaret(line: 1)
            macroName = name
            dirty = false
            previewing = true
            previewAt = Date()
        case "reset":
            closeEditor()
            previewing = false
            dirty = false
            reload()
        case "dialog":
            previewAt = Date()
            switch c["kind"] as? String ?? "" {
            case "key", "shortcut": beginNewAction("Send \"A\"", blank: true)
            case "click": beginNewAction("MouseClick \"Left\", 100, 100", blank: true)
            case "move": beginNewAction("MouseMove 0, 0, 0, 0, 50, 0", blank: true)
            case "drag": beginNewAction("MouseClickDrag \"Left\", 100, 100, 300, 300", blank: true)
            case "wheel": beginNewAction("Send \"{WheelDown 3}\"")
            case "text": beginNewAction("SendText \"text\"", blank: true)
            case "image": beginNewAction("ClickImage \"button.png\"")
            case "waittext": beginNewAction("WaitText \"text\", 10")
            case "window": beginNewAction("WinActivate \"App\"")
            default: break
            }
        case "select", "edit":
            if previewing { previewAt = Date() }
            let line = (c["line"] as? Int) ?? 0
            guard line >= 1, line <= code.lines.count else { return }
            code.setCaret(line: line)
            if (c["op"] as? String) == "edit", let row = rows.first(where: { $0.id == line - 1 }) { beginActionEdit(row) }
        // v61, for tests: a key pressed in the text, the double click on a line, the LOCK, the Sleep dialog
        case "key":
            if previewing { previewAt = Date() }
            // what NSTextView makes of a key: no focus is needed for it, and isEditable (the LOCK) is asked as for a real key
            for ch in c["chars"] as? String ?? "" {
                switch ch {
                case "\t": code.view.doCommand(by: #selector(NSResponder.insertTab(_:)))
                case "\r", "\n": code.view.doCommand(by: #selector(NSResponder.insertNewline(_:)))
                case "\u{7f}": code.view.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
                default: code.view.insertText(String(ch), replacementRange: NSRange(location: NSNotFound, length: 0))
                }
            }
        case "play": playShown()
        case "save": leaveName(); saveNamedMacro()
        case "name": macroName = c["name"] as? String ?? ""; commitName()          // v66: typed into the name box, and the box left
        case "speed": speedTyped = c["typed"] as? String ?? ""; commitSpeed()          // v71
        case "new": newMacro()
        case "library-open": chooseMacro(c["macro"] as? String ?? "")
        case "quick-edit": openSlot(c["key"] as? String ?? "")
        case "tab": settle(); showLibrary = c["tab"] as? String == "library"
        case "undo": code.view.undoManager?.undo()
        case "double-click":
            code.setCaret(line: c["line"] as? Int ?? 1)
            code.doubleClicked?(code.caretLine)
        case "lock": if (c["on"] as? Bool ?? true) != code.locked { setLock() }
        case "sleep":
            guard actionEditorOpen, editorKind == .sleep else { return }
            sleepMs = c["ms"] as? String ?? sleepMs
            allSleeps = c["all"] as? Bool ?? allSleeps
            DispatchQueue.main.async { commitActionEdit() }
        case "close-dialog":
            closeEditor()
        default:
            break
        }
    }
}
