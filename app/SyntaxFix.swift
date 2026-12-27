// SyntaxFix.swift: v61 (27.12.2026). Which lines of a macro cannot run, and what the right line is.
// Marko, 27.12.2026: "If I'm doing some kind of syntax errors, I can press Tab and then the syntax error is replaced with
// what you think is the right thing." and "just put exclamation mark before its line number".
//
// THERE IS NO SECOND PARSER HERE. Script.parse says what is wrong, Script.parseSend and Click's own option reader judge the
// arguments, the interpreter's own tables say which commands exist. `fix` only proposes lines; a proposal counts when those
// same judges find nothing wrong with it any more and nothing new is wrong anywhere else in the macro.
import Foundation

extension Script {
    struct Fix: Equatable { var line: String; var tail: String? = nil }     // tail: a line to add at the end (a } that was missing)

    // MARK: what is wrong, by line (from 1)

    static func problems(_ text: String) -> [Int: String] {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var out: [Int: String] = [:], prog: Program?
        // the parser stops at its first error: that line is noted, made neutral (its braces stay), and it reads again
        loop: for _ in 0..<(2 * min(lines.count, 60) + 2) {
            switch parse(lines.joined(separator: "\n")) {
            case .success(let p): prog = p; break loop
            case .failure(let e):
                guard var l = e.line, l >= 1, l <= lines.count, lines[l - 1] != "#nop" else { break loop }
                // an open ( or [ swallows the line below it, and the parser stops there: the mark belongs to the line that opened it
                var msg = e.msg
                if let up = (0..<(l - 1)).last(where: { !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty }), openBrackets(lines[up]) > 0 {
                    l = up + 1; msg = "a bracket that never closes"
                }
                if out[l] == nil {
                    out[l] = msg
                    let code = RecorderRows.splitComment(lines[l - 1]).code.trimmingCharacters(in: .whitespaces)
                    let d = RecorderRows.braceDelta(code)
                    lines[l - 1] = d > 0 ? "{" : d < 0 ? "}" : (code.hasPrefix("}") && code.hasSuffix("{")) ? "} {" : "#nop"
                } else { lines[l - 1] = "#nop" }
            }
        }
        if let p = prog { check(p, &out) }
        return out
    }

    /// ( and [ opened minus closed in a line, outside strings and comments
    static func openBrackets(_ line: String) -> Int {
        var d = 0
        _ = outside(RecorderRows.splitComment(line).code) { for c in $0 { if "([".contains(c) { d += 1 } else if ")]".contains(c) { d -= 1 } }; return "" }
        return d
    }

    static func isKnown(_ name: String, _ funcs: Set<String> = []) -> Bool {
        let l = name.lowercased()
        return funcs.contains(l) || Interp.PURE[l] != nil || Interp.HOSTFN[l] != nil
    }
    static let SENDS: Set<String> = ["send", "sendinput", "sendevent", "sendplay"]
    static let FIRST_NEEDED: Set<String> = ["sleep", "click", "mousemove", "mouseclick", "sendtext", "run", "winactivate", "msgbox",
                                            "tooltip", "clickimage", "waitimage", "clicktext", "waittext"]

    private static func children(_ n: Node) -> [Node] {
        var out = n.args + n.items + n.pairs.map { $0.1 } + n.body + Array(n.inits.values) + n.params.compactMap { $0.def }
        for c in [n.l, n.r, n.e, n.c, n.a, n.b, n.obj, n.idx, n.cond, n.thenb, n.elseb, n.count, n.until, n.iter, n.expr, n.target, n.bodyBlock] {
            if let c { out.append(c) }
        }
        return out
    }

    /// what parses but cannot run: a command that does not exist, a text without quotes, a key that does not exist
    private static func check(_ prog: Program, _ out: inout [Int: String]) {
        var funcs = Set<String>(), names = Set<String>(), all: [Node] = [], stack = [prog]
        while let n = stack.popLast() {
            all.append(n); stack += children(n)
            switch n.type {
            case "func": funcs.insert(n.name.lowercased()); n.params.forEach { names.insert($0.name.lowercased()) }
            case "assign": if let t = n.target, t.type == "var" { names.insert(t.name.lowercased()) }
            case "for": names.insert(n.k.lowercased()); if let v = n.v { names.insert(v.lowercased()) }
            case "ref", "preinc", "postinc": names.insert(n.name.lowercased())
            case "decl": n.names.forEach { names.insert($0.lowercased()) }
            default: break
            }
        }
        func note(_ l: Int, _ m: String) { if out[l] == nil { out[l] = m } }
        func leaves(_ n: Node) -> [Node] {
            if n.type == "bin", n.op == ".", let l = n.l, let r = n.r { return leaves(l) + leaves(r) }
            return [n]
        }
        func words(_ a: Node) {
            let ls = leaves(a)
            for (i, leaf) in ls.enumerated() {
                var x = leaf
                while x.type == "member", let o = x.obj { x = o }          // button.png without quotes reads as a member of button
                if x.type == "var", !names.contains(x.name.lowercased()), !x.name.lowercased().hasPrefix("a_") {
                    note(x.line, "'\(x.name)' has no value: a text needs quotes")
                } else if i > 0, x.type == "num", ls[i - 1].type == "num" { note(x.line, "a comma is missing between two numbers") }
            }
        }
        for n in all {
            if n.type == "loop", let c = n.count { words(c) }
            guard n.type == "call" else { continue }
            let l = n.name.lowercased()
            guard isKnown(l, funcs) else { note(n.line, "no command or function called " + n.name); continue }
            guard !funcs.contains(l), Interp.HOSTFN[l] != nil else { continue }
            n.args.forEach(words)
            if FIRST_NEEDED.contains(l), n.args.first?.type == "empty" { note(n.line, n.name + ": the first value is missing") }
            if l == "sleep" {
                if n.args.isEmpty { note(n.line, "Sleep needs the milliseconds") }
                else if case .str(let s)? = n.args[0].value, number(s) == nil { note(n.line, "Sleep needs a number, not \"\(s)\"") }
            }
            if SENDS.contains(l), n.args.count == 1, case .str(let s)? = n.args[0].value {
                do {
                    for a in try parseSend(s) where ["key", "down", "up"].contains(a.kind) && !isKey(a.key) {
                        note(n.line, "Send: no key called {\(a.key)}")
                    }
                } catch let e as ScriptError { note(n.line, e.msg) } catch {}
            }
            if l == "click", n.args.allSatisfy({ $0.type == "num" || $0.type == "str" }) {
                do { _ = try Interp.clickOptions(n.args.map { $0.value }, n.line) }
                catch let e as ScriptError { note(n.line, e.msg) } catch {}
            }
        }
    }
    static func isKey(_ k: String) -> Bool { k.count == 1 || KeyMap.SPECIAL[k] != nil || AHK_KEYS[k] != nil || AHK_KEYS.values.contains(k) }

    // MARK: the right line

    /// the corrected line n (from 1) of the text, or nil when nothing the parser accepts was found
    static func fix(_ text: String, line n: Int) -> Fix? {
        let src = text.replacingOccurrences(of: "\r\n", with: "\n")
        var lines = src.components(separatedBy: "\n")
        let before = problems(src)
        guard n >= 1, n <= lines.count, let why = before[n] else { return nil }
        let raw = lines[n - 1]
        let indent = String(raw.prefix { $0 == " " || $0 == "\t" })
        let parts = RecorderRows.splitComment(raw)
        let code = parts.code.trimmingCharacters(in: .whitespaces)
        let note = parts.notes.map { "  ; " + $0 } ?? ""
        func good(_ line: String, _ tail: String? = nil) -> Bool {
            lines[n - 1] = line
            defer { lines[n - 1] = raw }
            let now = problems((lines + (tail.map { [$0] } ?? [])).joined(separator: "\n"))
            return now[n] == nil && Set(now.keys).isSubset(of: Set(before.keys))
        }
        if why.hasPrefix("a { that never closes"), good(raw, "}") { return Fix(line: raw, tail: "}") }
        if code == "}", good("") { return Fix(line: "") }
        let funcs = Set(all(#"(?m)^\s*([A-Za-z_]\w*)\([^)\n]*\)\s*\{"#, src).map { $0[1].lowercased() })
        var queue = [code], seen: Set<String> = [code], left = 250, depth = 0
        while !queue.isEmpty && depth < 4 {
            var next: [String] = []
            for q in queue {
                for c in proposals(q, funcs) where seen.insert(c).inserted {
                    left -= 1
                    if left < 0 { return nil }
                    let line = c.isEmpty ? "" : indent + c + note
                    if good(line) { return Fix(line: line) }
                    next.append(c)
                }
            }
            queue = next; depth += 1
        }
        return nil
    }

    private static func all(_ p: String, _ s: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        }
    }
    private static func sub(_ p: String, _ s: String, _ with: String) -> String {
        s.replacingOccurrences(of: p, with: with, options: [.regularExpression, .caseInsensitive])
    }
    /// the same change, only in what is not inside "quotes"
    private static func outside(_ s: String, _ f: (String) -> String) -> String {
        var out = "", buf = "", quoted = false, skip = false
        for ch in s {
            if quoted {
                buf.append(ch)
                if skip { skip = false } else if ch == "`" { skip = true } else if ch == "\"" { out += buf; buf = ""; quoted = false }
            } else if ch == "\"" { out += f(buf); buf = "\""; quoted = true } else { buf.append(ch) }
        }
        return out + (quoted ? buf : f(buf))
    }

    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a.lowercased()), y = Array(b.lowercased())
        if x.isEmpty || y.isEmpty { return max(x.count, y.count) }
        var d = [[Int]](repeating: [Int](repeating: 0, count: y.count + 1), count: x.count + 1)
        for i in 0...x.count { d[i][0] = i }
        for j in 0...y.count { d[0][j] = j }
        for i in 1...x.count { for j in 1...y.count {
            d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            if i > 1, j > 1, x[i - 1] == y[j - 2], x[i - 2] == y[j - 1] { d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1) }   // two letters swapped
        } }
        return d[x.count][y.count]
    }
    static func nearest(_ w: String, _ names: [String]) -> [String] {
        let cap = w.count <= 4 ? 1 : w.count <= 7 ? 2 : 3
        return names.enumerated().map { ($0.offset, $0.element, distance(w, $0.element)) }.filter { $0.2 <= cap }
            .sorted { a, b in
                let fa = a.1.lowercased().first == w.lowercased().first ? 0 : 1, fb = b.1.lowercased().first == w.lowercased().first ? 0 : 1
                return (a.2, fa, a.0) < (b.2, fb, b.0)
            }.prefix(3).map { $0.1 }
    }
    static let MEANT: [String: String] = ["wait": "Sleep", "delay": "Sleep", "pause": "Sleep", "press": "Send", "key": "Send", "write": "SendText",
                                          "text": "SendText", "open": "Run", "start": "Run", "launch": "Run", "activate": "WinActivate",
                                          "message": "MsgBox", "alert": "MsgBox", "repeat": "Loop", "move": "MouseMove", "drag": "MouseClickDrag"]
    static let ONE_TEXT: Set<String> = ["send", "sendinput", "sendevent", "sendplay", "sendtext", "msgbox", "tooltip", "run", "winactivate"]

    /// lines that may be what was meant, the likely ones first
    private static func proposals(_ code: String, _ funcs: Set<String>) -> [String] {
        var out: [String] = []
        func add(_ s: String) { let t = s.trimmingCharacters(in: .whitespaces); if t != code { out.append(t) } }
        // characters a word processor or a chat puts in, a // comment, a ; or a comma at the end
        var plain = code
        for (a, b) in [("“", "\""), ("”", "\""), ("„", "\""), ("«", "\""), ("»", "\""), ("‘", "'"), ("’", "'"), ("，", ","), ("\u{a0}", " ")] {
            plain = plain.replacingOccurrences(of: a, with: b)
        }
        add(plain)
        if code.hasPrefix("//") { add("; " + code.drop { $0 == "/" }.trimmingCharacters(in: .whitespaces)); return out }
        let name = all(#"^[A-Za-z_][A-Za-z_]*"#, code).first?[0] ?? ""
        let rest = String(code.dropFirst(name.count))
        let l = name.lowercased()
        // the name of the command
        if !name.isEmpty, !isKnown(l, funcs), !KEYWORDS.contains(l), all(#"^\w*\s*(:?=|\+\+|--|[-+*/.]=|\.\w|\[)"#, code).isEmpty {
            let gap = rest.first.map { $0.isNumber || $0 == "\"" } ?? false ? " " : ""
            if let m = MEANT[l] { add(m + gap + rest) }
            for c in nearest(name, commands.map { $0.name }) { add(c + gap + rest) }
        } else if !name.isEmpty, rest.first?.isNumber == true { add(name + " " + rest) }
        for m in all(#"\b([A-Za-z_]\w*)\("#, code) where !isKnown(m[1], funcs) {
            for c in nearest(m[1], commands.map { $0.name }) { add(outside(code) { sub("\\b\(m[1])\\(", $0, c + "(") }) }
        }
        add(sub(#"^(\w+)\s*,\s*"#, code, "$1 "))
        add(sub(#"^(\w+)\s*=(?!=)\s*"#, code, "$1 := "))
        add(sub(#"\s*(;|,|:=|[-+*/=.:])+$"#, code, ""))
        if l == "loop" { add(sub(#"^(loop\s+\d+)\s*[A-Za-z]+"#, code, "$1")) }
        // numbers
        if l == "sleep" {
            for (unit, k) in [("m?s?ec(?:ond)?s?|s", 1000.0), ("min(?:ute)?s?|m", 60000), ("ms|msecs?|milliseconds?|milis?", 1)] {
                if let m = all("^sleep[\\s,]*\"?([\\d.]+)\\s*(?:\(unit))\"?$", code).first, let v = Double(m[1]) {
                    if unit.hasPrefix("m?s"), code.lowercased().contains("ms") { continue }
                    add("Sleep " + fmtNum(v * k))
                }
            }
            add(sub(#"(\d)\s+(?=\d)"#, code, "$1"))
        } else {
            add(outside(code) { sub(#"(\d)\s*[;.:x]?\s+(?=[-\w])"#, $0, "$1, ") })
            add(outside(code) { sub(#"(\d)\s*[;:x]\s*(?=\d)"#, $0, "$1, ") })
        }
        // a quote that is missing
        let quotes = outside(code) { _ in "" }
        if code.filter({ $0 == "\"" }).count % 2 == 1 {
            if !ONE_TEXT.contains(l), let m = all(#"^(.*"[^",]*)((?:\s*,\s*[\d.]+)+\s*\)?)$"#, code).first { add(m[1] + "\"" + m[2]) }
            if let m = all(#"^(.*"[^"]*?)(\s*[)\]]*\s*\{?)$"#, code).first, !m[2].trimmingCharacters(in: .whitespaces).isEmpty, !ONE_TEXT.contains(l) {
                add(m[1] + "\"" + m[2])
            }
            if quotes.hasPrefix("\"") || !ONE_TEXT.contains(l) || code.hasSuffix("\"") == false { add(code + "\"") }
        }
        // brackets
        for (o, c) in [("(", ")"), ("[", "]")] {
            var bare = ""; _ = outside(code) { bare += $0; return $0 }
            let d = bare.filter { String($0) == o }.count - bare.filter { String($0) == c }.count
            if d > 0 {
                if code.hasSuffix("{") { add(code.dropLast().trimmingCharacters(in: .whitespaces) + String(repeating: c, count: d) + " {") }
                add(code + String(repeating: c, count: d))
            } else if d < 0, let i = code.range(of: c, options: .backwards) { add(code.replacingCharacters(in: i, with: "")) }
        }
        // the keys inside Send
        if SENDS.contains(l) {
            add(sub(#"\{([A-Za-z]+\d*(?: (?:\d+|down|up))?)(?=[^}A-Za-z0-9 ]| (?!\d|down|up))"#, code, "{$1}"))
            for m in all(#"\{([A-Za-z]+\d*)(?= ?[^{}]*\})"#, code) where !isKey(AHK_KEYS[m[1].lowercased()] ?? m[1].lowercased()) {
                for k in nearest(m[1], SEND_KEYS.filter { !$0.contains(" ") }) { add(code.replacingOccurrences(of: "{" + m[1], with: "{" + k)) }
            }
        }
        // a text without quotes
        if isKnown(l, funcs), !rest.isEmpty {
            var body = rest.trimmingCharacters(in: .whitespaces)
            if ONE_TEXT.contains(l) {
                if body.hasPrefix("\"") { body.removeFirst() }
                if body.hasSuffix("\"") { body.removeLast() }
                add(name + " " + ArgList.quote(body))
            } else {
                var s = ArgList.split(rest)
                s.args = s.args.map { a in
                    all(#"^(\d.*|".*|&.*|A_.*|-.*|.*[(\[].*|)$"#, a).isEmpty ? ArgList.quote(a.replacingOccurrences(of: "\"", with: "")) : a
                }
                add(name + (s.paren ? "" : " ") + ArgList.join(s))
            }
        }
        return out
    }

    // MARK: every sleep of the macro (ME2)

    /// the text with the time of every line that is a Sleep changed; comments, indentation and all other lines stay as they are
    static func allSleeps(_ text: String, to ms: String) -> String {
        text.components(separatedBy: "\n").map { raw in
            guard let row = RecorderRows.parse(raw).first, row.action.lowercased() == "sleep" else { return raw }
            let code = RecorderRows.splitComment(raw).code.trimmingCharacters(in: .whitespaces)
            guard let r = raw.range(of: code) else { return raw }
            return raw.replacingCharacters(in: r, with: row.action + " " + ms)
        }.joined(separator: "\n")
    }
}
