// CodeEditor.swift: v61 (27.12.2026). The script of the recorder window as a plain text editor.
// Marko, 27.12.2026: "Please make macro editor normal text editor so I can normally use it, replace everything as I'm in the
// text, pure text mode." "So there is no need for edit mode. Remove edit mode. Instead of edit button, make a lock. When I
// press lock, I cannot change anything in text. Otherwise I can. It's normal text editor."
//
// The text is the script: nothing is drawn from a list of rows any more, so blank lines and indentation stay as he writes them.
// CodeText holds the one NSTextView. The gutter beside it draws the line numbers, with ! before the number of a line that
// cannot run (SyntaxFix.swift). Tab on such a line writes the right line; anywhere else Tab is a tab. Everything that writes
// into the text (typing, Tab, the dialogs, Replace all) goes through `write`, one undo step each, and none passes the LOCK.
import AppKit
import SwiftUI

final class CodeTextView: NSTextView {
    weak var code: CodeText?
    override func insertTab(_ sender: Any?) { if code?.fixLine() != true { super.insertTab(sender) } }
    override func keyDown(with e: NSEvent) {
        if e.modifierFlags.contains(.option), !e.modifierFlags.contains(.command), !e.modifierFlags.contains(.control), !e.modifierFlags.contains(.shift),
           e.keyCode == 126 || e.keyCode == 125 { code?.moveLine(e.keyCode == 126 ? -1 : 1); return }        // ⌥↑ ⌥↓ move the line
        super.keyDown(with: e)
    }
    override func mouseDown(with e: NSEvent) {
        super.mouseDown(with: e)                                     // a double click selects the word, as in every editor
        if e.clickCount == 2 { code?.doubleClicked?(code?.caretLine ?? 0) }
    }
}

final class CodeGutter: NSView {
    weak var code: CodeText?
    override var isFlipped: Bool { true }
    override func draw(_ dirty: NSRect) {
        GROUND.setFill(); bounds.fill()
        NSColor(white: 0, alpha: 0.28).setFill(); bounds.fill()
        guard let c = code, let lm = c.view.layoutManager, let tc = c.view.textContainer else { return }
        let ns = c.view.string as NSString
        let top = c.view.visibleRect.minY - c.view.textContainerOrigin.y
        let seen = lm.glyphRange(forBoundingRect: NSRect(x: 0, y: top, width: 10, height: bounds.height), in: tc)
        var at = lm.characterIndexForGlyph(at: seen.location)
        at = ns.length == 0 ? 0 : ns.lineRange(for: NSRange(location: min(at, ns.length), length: 0)).location
        var n = ns.substring(to: at).reduce(0) { $0 + ($1 == "\n" ? 1 : 0) } + 1
        func label(_ y: CGFloat, _ h: CGFloat) {
            let wrong = c.problems[n] != nil
            let s = NSAttributedString(string: c.label(n), attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: wrong ? .bold : .regular),
                .foregroundColor: wrong ? ORANGEC : n == c.caretLine ? INK : GREYC])
            s.draw(at: NSPoint(x: bounds.width - 8 - s.size().width, y: y - top + (h - s.size().height) / 2))
        }
        while at < ns.length {
            let lr = ns.lineRange(for: NSRange(location: at, length: 0))
            let r = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: at), effectiveRange: nil)
            if r.minY > top + bounds.height { return }
            label(r.minY, r.height)
            at = NSMaxRange(lr); n += 1
        }
        if ns.length == 0 || ns.hasSuffix("\n") {                    // the empty last line
            let r = lm.extraLineFragmentRect
            label(r.minY, r.height > 0 ? r.height : 17)
        }
    }
}

final class CodeText: NSObject, ObservableObject, NSTextViewDelegate {
    let view: CodeTextView
    let scroll = NSScrollView()
    let gutter = CodeGutter()
    private let storage = NSTextStorage()
    private let undo = UndoManager()
    @Published private(set) var rows: [ActionRow] = []               // the lines that say something; id = line index from 0
    @Published private(set) var problems: [Int: String] = [:]        // line from 1 -> why it cannot run
    @Published private(set) var caretLine = 1
    @Published var locked = false { didSet { view.isEditable = !locked } }
    var changed: (() -> Void)?                                       // the text was changed by hand (typing, paste, undo, Tab, Replace)
    var caretMoved: (() -> Void)?
    var doubleClicked: ((Int) -> Void)?
    var refused: (() -> Void)?
    private var loading = false
    private var pending: DispatchWorkItem?

    override init() {
        let lm = NSLayoutManager(), tc = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        tc.widthTracksTextView = true
        storage.addLayoutManager(lm); lm.addTextContainer(tc)
        view = CodeTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 100), textContainer: tc)
        super.init()
        view.code = self; gutter.code = self; view.delegate = self
        view.minSize = .zero; view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.isVerticallyResizable = true; view.isHorizontallyResizable = false; view.autoresizingMask = [.width]
        view.isRichText = false; view.importsGraphics = false; view.allowsUndo = true; view.usesFindBar = true
        view.font = MONO; view.textColor = INK; view.backgroundColor = GROUND; view.insertionPointColor = AMBER
        view.isAutomaticQuoteSubstitutionEnabled = false; view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false; view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false; view.isContinuousSpellCheckingEnabled = false; view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        view.textContainerInset = NSSize(width: 6, height: 6)
        view.setAccessibilityIdentifier("macro-text"); view.setAccessibilityLabel("the macro")
        scroll.documentView = view; scroll.hasVerticalScroller = true; scroll.drawsBackground = true; scroll.backgroundColor = GROUND
        scroll.contentView.postsBoundsChangedNotifications = true; view.postsFrameChangedNotifications = true
        for (name, o) in [(NSView.boundsDidChangeNotification, scroll.contentView as NSView), (NSView.frameDidChangeNotification, view)] {
            NotificationCenter.default.addObserver(forName: name, object: o, queue: .main) { [weak self] _ in self?.gutter.needsDisplay = true }
        }
    }
    func undoManager(for v: NSTextView) -> UndoManager? { undo }

    var text: String { view.string }
    var lines: [String] { text.components(separatedBy: "\n") }
    func label(_ n: Int) -> String { (problems[n] != nil ? "!" : "") + String(n) }
    var gutterWidth: CGFloat { CGFloat(max(2, String(lines.count).count) + 1) * 8 + 20 }

    /// another macro comes into the editor (not an edit: the lock does not stop it, undo starts new)
    func load(_ t: String) {
        guard t != text else { return }
        let line = caretLine
        loading = true
        view.string = t
        undo.removeAllActions()
        loading = false
        refresh()
        setCaret(line: line, scroll: false)
    }

    /// every change that is not typed goes through here: one undo step, refused by the lock
    @discardableResult func write(_ range: NSRange, _ s: String) -> Bool {
        guard !locked else { refused?(); return false }
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        guard view.shouldChangeText(in: range, replacementString: s) else { return false }
        storage.replaceCharacters(in: range, with: s)
        view.didChangeText()
        return true
    }
    /// the whole text becomes t; only what differs is replaced, so the view does not jump
    @discardableResult func writeAll(_ t: String) -> Bool {
        let a = text as NSString, b = t as NSString
        var i = 0, j = 0
        let m = min(a.length, b.length)
        while i < m, a.character(at: i) == b.character(at: i) { i += 1 }
        while j < m - i, a.character(at: a.length - 1 - j) == b.character(at: b.length - 1 - j) { j += 1 }
        return write(NSRange(location: i, length: a.length - i - j), b.substring(with: NSRange(location: i, length: b.length - i - j)))
    }
    /// line n (from 1) without its line break
    func range(line n: Int) -> NSRange {
        let ls = lines, k = min(max(n, 1), ls.count)
        let start = ls[..<(k - 1)].reduce(0) { $0 + ($1 as NSString).length + 1 }
        return NSRange(location: start, length: (ls[k - 1] as NSString).length)
    }
    func setCaret(line n: Int, col: Int? = nil, scroll: Bool = true) {
        let r = range(line: n)
        view.setSelectedRange(NSRange(location: r.location + min(col ?? 0, r.length), length: 0))
        if scroll { view.scrollRangeToVisible(r) }
    }

    /// Tab: true when the line of the caret was wrong (then the Tab is used up, corrected or not)
    func fixLine() -> Bool {
        guard !locked, !view.selectedRange().touchesLines(in: text) else { return false }
        check()
        let n = caretLine
        guard let why = problems[n] else { return false }
        guard let f = Script.fix(text, line: n) else {
            Engine.shared.say("line \(n): \(why). No correction is known for it", ORANGEC, 4)
            return true
        }
        var ls = lines
        ls[n - 1] = f.line
        if let t = f.tail { if ls.last == "" { ls.insert(t, at: ls.count - 1) } else { ls.append(t) } }
        writeAll(ls.joined(separator: "\n"))
        setCaret(line: n, col: (f.line as NSString).length)
        check()
        return true
    }

    func moveLine(_ step: Int) {
        var ls = lines
        let a = caretLine - 1, b = a + step
        guard b >= 0, b < ls.count else { return }
        ls.swapAt(a, b)
        if writeAll(ls.joined(separator: "\n")) { setCaret(line: b + 1) }
    }
    /// what is selected, or the line of the caret when nothing is
    func deleteSelection() {
        let sel = view.selectedRange()
        if sel.length > 0 { write(sel, ""); return }
        var r = range(line: caretLine)
        let n = (text as NSString).length
        if NSMaxRange(r) < n { r.length += 1 } else if r.location > 0 { r.location -= 1; r.length += 1 }
        write(r, "")
    }
    /// the first place after the caret where the words stand, all of them lit
    func find(_ q: String, next: Bool) {
        let ns = text as NSString, all = NSRange(location: 0, length: ns.length)
        view.layoutManager?.removeTemporaryAttribute(.backgroundColor, forCharacterRange: all)
        guard !q.isEmpty else { return }
        var hits: [NSRange] = [], from = 0
        while from < ns.length {
            let r = ns.range(of: q, options: .caseInsensitive, range: NSRange(location: from, length: ns.length - from))
            if r.location == NSNotFound { break }
            hits.append(r); from = NSMaxRange(r)
        }
        for r in hits { view.layoutManager?.addTemporaryAttribute(.backgroundColor, value: AMBER.withAlphaComponent(0.35), forCharacterRange: r) }
        let sel = view.selectedRange(), at = next ? NSMaxRange(sel) : sel.location
        guard let h = hits.first(where: { $0.location >= at }) ?? hits.first else { return }
        if next { view.setSelectedRange(h) }
        view.scrollRangeToVisible(h)
    }

    // MARK: after every change

    func textDidChange(_ n: Notification) {
        guard !loading else { return }
        refresh()
        changed?()
    }
    func textViewDidChangeSelection(_ n: Notification) {
        let ns = text as NSString
        let line = ns.substring(to: min(view.selectedRange().location, ns.length)).reduce(0) { $0 + ($1 == "\n" ? 1 : 0) } + 1
        guard line != caretLine else { return }
        caretLine = line
        gutter.needsDisplay = true
        if !loading { caretMoved?() }
    }
    private func refresh() {
        rows = RecorderRows.parse(text)
        colour()
        gutter.needsDisplay = true
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.check() }    // the marks wait for a pause in the typing
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }
    func check() {
        pending?.cancel()
        let p = Script.problems(text)
        if p != problems { problems = p; gutter.needsDisplay = true }
    }

    /// the colours of ScriptView.swift, on the text as it is written
    private func colour() {
        let ns = text as NSString
        storage.beginEditing()
        storage.setAttributes([.font: MONO, .foregroundColor: INK], range: NSRange(location: 0, length: ns.length))
        var start = 0
        for raw in lines {
            let len = (raw as NSString).length
            if let row = RecorderRows.parse(raw).first {
                var at = start
                let end = start + len
                for k in CodeColor.tokens(row) {
                    let t = k.text.trimmingCharacters(in: .whitespaces)
                    let r = t.isEmpty ? NSRange(location: NSNotFound, length: 0) : ns.range(of: t, range: NSRange(location: at, length: end - at))
                    if r.location == NSNotFound { continue }
                    storage.addAttribute(.foregroundColor, value: NSColor(CodeColor.colour(k.kind)), range: r)
                    if k.kind == .command || k.kind == .keyword { storage.addAttribute(.font, value: MONO_BOLD, range: r) }
                    at = NSMaxRange(r)
                }
            }
            start += len + 1
        }
        storage.endEditing()
        view.typingAttributes = [.font: MONO, .foregroundColor: INK]
    }
}
private let MONO_BOLD = NSFont.monospacedSystemFont(ofSize: 13, weight: .bold)
private extension NSRange {
    func touchesLines(in s: String) -> Bool { length > 0 && (s as NSString).substring(with: self).contains("\n") }
}

/// gutter and text side by side
struct CodeEditorView: NSViewRepresentable {
    @ObservedObject var code: CodeText
    final class Box: NSView {
        var width: NSLayoutConstraint!
    }
    func makeNSView(context: Context) -> Box {
        let b = Box()
        for v in [code.gutter, code.scroll] as [NSView] { v.removeFromSuperview(); v.translatesAutoresizingMaskIntoConstraints = false; b.addSubview(v) }
        code.gutter.clipsToBounds = true
        b.width = code.gutter.widthAnchor.constraint(equalToConstant: code.gutterWidth)
        NSLayoutConstraint.activate([
            b.width, code.gutter.leadingAnchor.constraint(equalTo: b.leadingAnchor), code.gutter.topAnchor.constraint(equalTo: b.topAnchor),
            code.gutter.bottomAnchor.constraint(equalTo: b.bottomAnchor), code.scroll.leadingAnchor.constraint(equalTo: code.gutter.trailingAnchor),
            code.scroll.trailingAnchor.constraint(equalTo: b.trailingAnchor), code.scroll.topAnchor.constraint(equalTo: b.topAnchor),
            code.scroll.bottomAnchor.constraint(equalTo: b.bottomAnchor),
        ])
        return b
    }
    func updateNSView(_ b: Box, context: Context) {
        if b.width.constant != code.gutterWidth { b.width.constant = code.gutterWidth }
        code.gutter.needsDisplay = true
    }
}
