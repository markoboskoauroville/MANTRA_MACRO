// Where.swift (v75, 28.12.2026): the one check of where Marko is, for the macros started inside the app: Play, quick keys, KEYPAD, hotkeys,
// the Library, recordings, triggers. The check itself is not here: it is MACRO_SKILLS/tools/where.py, the same code `macro run|do` and
// `guard` use. `where.py attend` gets the text, gives it back with a question around every input line, and answers the questions until
// the pipe ends. No where.py on this Mac (somebody else's): the macro plays as it always did. where.py there and broken: not started.
import Foundation

final class WhereCheck {
    static let TOOL = NSHomeDirectory() + "/Developer/MACRO_SKILLS/tools/where.py"
    static var python: String? {
        [NSHomeDirectory() + "/.pyenv/shims/python3", "/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    /// `macro run|do` was checked by where.py before it came here, and MACRO_WHERE=0 is the caller's own word
    static func wanted(_ text: String, usesInput: Bool, source: String) -> Bool {
        usesInput && !["inbox", "api", "ax-api"].contains(source) && !text.hasPrefix("WHERE_K := 0") && FileManager.default.fileExists(atPath: TOOL)
    }

    enum Start { case go(WhereCheck), plain, refused(String) }
    private(set) var text = ""
    private var lines: [Int] = []
    private let p = Process(), inp = Pipe(), out = Pipe()

    /// blocks (about 0.2 s; at most 15): never on the main thread
    static func begin(_ text: String, _ name: String, tool: String = TOOL) -> Start {
        guard let py = python else { return .plain }
        let w = WhereCheck()
        w.p.executableURL = URL(fileURLWithPath: py)
        w.p.arguments = [tool, "attend", "macro " + name]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = NSHomeDirectory() + "/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["PYTHONUTF8"] = "1"
        w.p.environment = env
        w.p.standardInput = w.inp; w.p.standardOutput = w.out; w.p.standardError = FileHandle.nullDevice
        _ = fcntl(w.inp.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)      // a check that died must not take the app with it
        guard var d = try? JSONSerialization.data(withJSONObject: ["text": text]), (try? w.p.run()) != nil else { return .refused("the place check did not start: " + tool) }
        d.append(10)
        try? w.inp.fileHandleForWriting.write(contentsOf: d)
        let late = DispatchWorkItem { w.p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: late)
        let r = w.line(); late.cancel()
        if let t = r?["text"] as? String { w.text = t; w.lines = r?["lines"] as? [Int] ?? []; return .go(w) }
        _ = w.end()
        if r?["plain"] as? Bool == true { return .plain }
        return .refused(r?["stop"] as? String ?? "the place check gave no answer: python3 " + tool + " where")
    }
    /// the run is over: the words of the stop, or nil when the place was right to the end
    func end() -> String? {
        try? inp.fileHandleForWriting.close()
        guard p.isRunning || !buf.isEmpty || !eof else { return nil }
        let late = DispatchWorkItem { [p] in p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10, execute: late)
        defer { late.cancel() }
        return line()?["stop"] as? String
    }
    /// the line of the macro as Marko wrote it, for a line of the text with the questions in it
    func original(_ n: Int?) -> Int? { n.flatMap { $0 > 0 && $0 <= lines.count ? lines[$0 - 1] : $0 } }
    func original(_ message: String?, _ n: Int?) -> String? {
        guard let m = message, let n, let o = original(n) else { return message }
        return m.replacingOccurrences(of: "line \(n):", with: "line \(o):")
    }

    private var buf = Data(), eof = false
    private func line() -> [String: Any]? {
        while true {
            if let i = buf.firstIndex(of: 10) {
                let l = buf[buf.startIndex..<i]; buf = Data(buf[(i + 1)...])
                return (try? JSONSerialization.jsonObject(with: l)) as? [String: Any]
            }
            let d = out.fileHandleForReading.availableData
            if d.isEmpty { eof = true; return nil }
            buf.append(d)
        }
    }
}
