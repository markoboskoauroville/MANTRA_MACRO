import Foundation

// Inbox (v5, Marko 31.10.2026: "We are not using Hammerspoon because Macro Recorder is now your ally"): Claude Code (or
// any script) drops <id>.ahk into ~/.mantra_macro/inbox; the app runs it like a macro and writes <id>.result.json next
// to it: {"ok": true|false, "message": "...", "line": n}. A file holding only "run: <name>" plays that stored macro.
// The `macro` command (tools/macro) writes the file and waits for the result.
// v23 (13.11.2026): "login-dialog: <password>" fills and allows every password dialog (Dialog.swift).
// v9 (2.11.2026): "ax-read: <app>", "ax-press: <app> | <label>", "ax-quit: <app>" for the common Star API (AX.swift).
// v8 (1.11.2026): "recalibrate: <name>" runs RECALIBRATE, "view: <name> [| app]" stores the view; the report comes back as the message.
let INBOX = DIR + "/inbox"

final class Inbox {
    static let shared = Inbox()
    private var timer: Timer?
    private var busy = false

    func start() {
        mkdirs(INBOX)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in self?.look() }
    }
    func stop() { timer?.invalidate(); timer = nil }

    // v29: these are answered at once, also while a macro runs (busy) and while paused
    static let CONTROL = ["pause:", "resume:", "pause-status:"]
    private func isControl(_ t: String) -> Bool { Inbox.CONTROL.contains { t == $0 || t.hasPrefix($0 + " ") } }

    private func look() {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: INBOX) else { return }
        let files = names.filter({ $0.hasSuffix(".ahk") }).sorted()
        guard !files.isEmpty else { return }
        // v29: PAUSE / RESUME / pause-status first, whatever else is happening (Pause.swift)
        for f in files {
            let path = INBOX + "/" + f
            guard ((try? fm.attributesOfItem(atPath: path))?[.size] as? Int ?? 0) < 200 else { continue }      // a control file is one short line
            let t = ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard isControl(t) else { continue }
            try? fm.removeItem(atPath: path)
            let id = String(f.dropLast(4))
            let arg = String(t.drop(while: { $0 != ":" }).dropFirst()).trimmingCharacters(in: .whitespaces)
            let o: [String: Any]
            if t.hasPrefix("pause:") { o = PauseGate.shared.pause(by: arg.isEmpty ? "macro pause" : arg) }
            else if t.hasPrefix("resume:") { o = PauseGate.shared.resume(by: arg.isEmpty ? "macro resume" : arg) }
            else { o = PauseGate.shared.status() }
            answer(id, true, (o["paused"] as? Bool ?? false) ? "paused" : "running", nil)
        }
        guard !busy else { return }
        // v29: while paused, nothing new is taken (the files wait in the queue, in order); only the lock's status is answered
        var pick: String?
        for f in files where has(INBOX + "/" + f) {
            if !PauseGate.shared.paused { pick = f; break }
            let t = ((try? String(contentsOfFile: INBOX + "/" + f, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t == "lock-status:" { pick = f; break }
        }
        guard let f = pick else { return }
        let path = INBOX + "/" + f, id = String(f.dropLast(4))
        let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // while it records, only "stop:" is taken; everything else waits for the recording to end
        if Engine.shared.recording && trimmed != "stop:" { return }
        try? fm.removeItem(atPath: path)
        busy = true
        // v8: "record: <name>" records a new macro under that name (it stores the view of the windows clicked in);
        // "stop:" ends it and saves it
        if trimmed.hasPrefix("record:") {
            let n = trimmed.dropFirst(7).trimmingCharacters(in: .whitespaces)
            if Macros.exists(Macros.clean(n)) { return finish(id, false, "there is already a macro called " + n, nil) }
            Engine.shared.newMacroNamed(n)
            return finish(id, Engine.shared.recording, Engine.shared.recording ? "recording " + n : "could not start recording (Input Monitoring?)", nil)
        }
        if trimmed == "stop:" {
            let was = Engine.shared.recording, n = Engine.shared.pending
            let count = was ? Engine.shared.stopRecording() : 0
            return finish(id, was, was ? "saved \(n ?? "last recording"), \(count) events" : "nothing was recording", nil)
        }
        // v8: "recalibrate: <name>" and "view: <name> [| app]" answer with the report, nothing is played
        for (cmd, isRecal) in [("recalibrate:", true), ("view:", false)] where trimmed.hasPrefix(cmd) {
            let arg = trimmed.dropFirst(cmd.count).trimmingCharacters(in: .whitespaces)
            let parts = arg.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            DispatchQueue.global(qos: .userInitiated).async {
                let r = isRecal ? Recal.recalibrate(parts[0]) : Recal.reference(parts[0], app: parts.count > 1 ? parts[1] : nil)
                DispatchQueue.main.async {
                    if Engine.shared.current == parts[0] { _ = Engine.shared.loadMacro(parts[0], quiet: true) }
                    Engine.shared.changed()
                    self.finish(id, r.ok, r.report.isEmpty ? r.summary : r.report, nil)
                }
            }
            return
        }
        // v13: capture-window / capture-screen / capture-rect (Capture.swift)
        for cmd in ["capture-window:", "capture-screen:", "capture-rect:"] where trimmed.hasPrefix(cmd) {
            let arg = String(trimmed.dropFirst(cmd.count)).trimmingCharacters(in: .whitespaces)
            DispatchQueue.global(qos: .userInitiated).async {
                let r = Capture.fromInbox(cmd, arg)
                DispatchQueue.main.async { self.finish(id, r.ok, r.message, nil) }
            }
            return
        }
        // v20: windows move and arrange (WinMgr.swift, ported from Rectangle)
        for cmd in ["win-list:", "win-move:", "win-snap:", "win-minimize:", "win-maximize:", "win-restore:", "win-top:", "win-bottom:"] where trimmed.hasPrefix(cmd) {
            let arg = String(trimmed.dropFirst(cmd.count))
            DispatchQueue.global(qos: .userInitiated).async {
                let r = WinMgr.fromInbox(cmd, arg)
                DispatchQueue.main.async { self.finish(id, r.0, r.1, nil) }
            }
            return
        }
        // v21: layouts (Layouts.swift)
        for cmd in ["layout-save:", "layout-new:", "layout-run:", "layout-list:", "layout-delete:"] where trimmed.hasPrefix(cmd) {
            let arg = String(trimmed.dropFirst(cmd.count))
            DispatchQueue.global(qos: .userInitiated).async {
                let r = Layouts.fromInbox(cmd, arg)
                DispatchQueue.main.async { self.finish(id, r.0, r.1, nil) }
            }
            return
        }
        // v19: OCR through Apple Vision (Ocr.swift)
        for cmd in ["ocr:", "find-text:", "click-text:", "wait-text:"] where trimmed.hasPrefix(cmd) {
            let arg = String(trimmed.dropFirst(cmd.count))
            DispatchQueue.global(qos: .userInitiated).async {
                let r = Ocr.fromInbox(cmd, arg)
                DispatchQueue.main.async { self.finish(id, r.ok, r.message, nil) }
            }
            return
        }
        // v31: a verified, same-folder file rename for downloads whose site-generated name is generic.
        if trimmed.hasPrefix("file-rename:") {
            let payload = String(trimmed.dropFirst("file-rename:".count)).trimmingCharacters(in: .whitespaces)
            guard let data = payload.data(using: .utf8),
                  let value = try? JSONSerialization.jsonObject(with: data),
                  let paths = value as? [String], paths.count == 2 else {
                return finish(id, false, "file-rename: expected a JSON array with source path and new filename", nil)
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let r = FileRename.run(paths[0], paths[1])
                DispatchQueue.main.async { self.finish(id, r.0, r.1, nil) }
            }
            return
        }
        // v11: "capture-page: x, y, w, h | down | /path/file.png" the whole page as one picture (PageCapture.swift)
        if trimmed.hasPrefix("capture-page:") {
            let arg = String(trimmed.dropFirst("capture-page:".count))
            DispatchQueue.global(qos: .userInitiated).async {
                let r = PageCapture.fromInbox(arg)
                DispatchQueue.main.async { self.finish(id, r.ok, r.message, nil) }
            }
            return
        }
        // v23: "login-dialog: <password>" answers every password dialog on the Mac (Dialog.swift); the password is
        // never in the answer, and the file is already gone (removed above, before anything runs)
        if trimmed.hasPrefix("login-dialog:") {
            var pw = String(text.drop(while: { $0 != ":" }).dropFirst())
            if pw.hasPrefix(" ") { pw.removeFirst() }                    // one space after the colon, a password may hold more
            while pw.hasSuffix("\n") || pw.hasSuffix("\r") { pw.removeLast() }
            DispatchQueue.global(qos: .userInitiated).async {
                let r = PwDialog.run(pw)
                DispatchQueue.main.async { self.finish(id, r.0, r.1, nil) }
            }
            return
        }
        // v9: the common Star API (STAR_API) reads windows and presses controls by name, and quits apps
        for cmd in ["ax-read:", "ax-press:", "ax-quit:", "ax-focus-end:"] where trimmed.hasPrefix(cmd) {
            let arg = trimmed.dropFirst(cmd.count).trimmingCharacters(in: .whitespaces)
            let parts = arg.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            let r: (Bool, String)
            switch cmd {
            case "ax-read:": r = AX.read(parts[0])
            case "ax-focus-end:": r = AX.focusEnd(parts[0], parts.count > 1 ? parts[1] : "textarea", parts.count > 2 ? Int(parts[2]) ?? 1 : 1)
            case "ax-press:": r = parts.count > 1 ? AX.press(parts[0], parts[1...].joined(separator: "|")) : (false, "ax-press: <app> | <label>")
            default: r = AX.quit(parts[0])
            }
            return finish(id, r.0, r.1, nil)
        }
        // v45: the top row of keys. "fn: <function>" does it now; "fn-list:" lists the functions and keys; "autorun: <name> | on|off"
        // (no state = report); "fn-key: <key> | <function> | on|off" makes a key-replacement macro (on = AUTO-RUN on);
        // "keyremap:" what the tap has armed
        if trimmed.hasPrefix("fn:") || trimmed == "fn-list:" || trimmed.hasPrefix("autorun:") || trimmed.hasPrefix("fn-key:") || trimmed == "keyremap:" {
            let arg = String(trimmed.drop(while: { $0 != ":" }).dropFirst()).trimmingCharacters(in: .whitespaces)
            let parts = arg.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            var r: (Bool, String) = (false, "")
            do {                                    // the inbox is read on the main thread (its timer)
                let e = Engine.shared
                if trimmed.hasPrefix("fn:") {
                    r = FnRow.function(arg) == nil ? (false, "no function " + arg + " (" + FnRow.idList + ")") : (true, FnRow.perform(arg))
                } else if trimmed == "fn-list:" {
                    r = (true, "functions: " + FnRow.idList + "\nkeys: f1 … f12 (with ctrl/alt/shift/cmd too), " + FnRow.KEYS.map { $0.name + " = " + FnRow.keyFormLabel($0) }.joined(separator: ", "))
                } else if trimmed.hasPrefix("autorun:") {
                    let st = parts.count > 1 ? parts[1].lowercased() : ""
                    r = st == "on" || st == "off" ? e.setAutoRun(parts[0], st == "on") : (Macros.exists(parts[0]) ? (true, parts[0] + ": " + e.autoRunLine(parts[0])) : (false, "no macro called " + parts[0]))
                } else if trimmed.hasPrefix("fn-key:") {
                    let k = (parts.first ?? "").lowercased().split(separator: "+").map(String.init)
                    if parts.count >= 2, let key = k.last {
                        r = e.makeKeyReplacement(key: key, mods: cleanMods(Array(k.dropLast())), function: parts[1], autoRun: parts.count > 2 && parts[2].lowercased() == "on")
                    } else { r = (false, "fn-key: <key> | <function> | on|off") }
                } else {
                    let st = KeyRemap.shared.status()
                    let d = (try? JSONSerialization.data(withJSONObject: st, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                    r = (true, d)
                }
            }
            return finish(id, r.0, r.1, nil)
        }
        // v59: "quick: <JSON list>": list | assign <key> <macro> [--overwrite] | run <key> | press <key> [row]
        if trimmed.hasPrefix("quick:") {
            let a = (try? JSONSerialization.jsonObject(with: Data(trimmed.dropFirst("quick:".count).utf8))) as? [String] ?? []
            return Engine.shared.quickCommand(a) { ok, msg, line in self.finish(id, ok, msg, line) }
        }
        // v14: "trigger: <name> | <key> | on|off" (key and state optional), answered at once, nothing played
        if trimmed.hasPrefix("trigger:") {
            let parts = trimmed.dropFirst("trigger:".count).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            let n = parts.first ?? ""
            let key = parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil
            let st = parts.count > 2 ? parts[2].lowercased() : ""
            let r = Engine.shared.setTrigger(n, key: key, on: st == "on" ? true : st == "off" ? false : nil)
            return finish(id, r.0, r.1, nil)
        }
        // v24: the input lock (Lock.swift), the phone's API: "lock: <seconds> | <text>", "unlock:", "lock-status:", "request: <text>"
        if trimmed.hasPrefix("lock:") || trimmed == "unlock:" || trimmed == "lock-status:" || trimmed.hasPrefix("request:") || trimmed.hasPrefix("through:") {
            let L = InputLock.shared
            let arg = String(trimmed.drop(while: { $0 != ":" }).dropFirst()).trimmingCharacters(in: .whitespaces)
            var msg = ""
            if trimmed.hasPrefix("lock:") {
                let parts = arg.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                let secs = parts.count > 1 ? Int(parts[0]) ?? 0 : 0
                let text = parts.count > 1 ? parts[1...].joined(separator: " | ") : arg
                if PauseGate.shared.paused { return finish(id, false, "paused: Macro Recorder is paused, nothing new starts until RESUME", nil) }
                if L.state == .overridden { return finish(id, false, "overridden by Marko: the Mac is his until he gives it back (blob GIVE THE MAC BACK TO CLAUDE)", nil) }
                if L.state == .on && !L.owner.isEmpty { return finish(id, false, "busy: the guard is held by " + L.owner + " (use `guard begin`, it waits its turn)", nil) }
                L.on(text.isEmpty ? "Working on the Mac. It will be yours again when this disappears." : text, seconds: secs)
                msg = "lock " + L.state.rawValue
                if L.state != .on, let p = L.problem { return finish(id, false, p, nil) }
            } else if trimmed == "unlock:" {
                if L.state == .on && !L.owner.isEmpty { return finish(id, false, "held by " + L.owner + ": `guard end` lifts it", nil) }
                L.off(); msg = "lock off"
            } else if trimmed.hasPrefix("request:") { L.request(arg.isEmpty ? "Claude needs the Mac for a moment." : arg); msg = "lock " + L.state.rawValue
            } else if trimmed.hasPrefix("through:") { L.through(Int(arg) ?? 800); msg = "lock " + L.state.rawValue
            } else {
                let d = (try? JSONSerialization.data(withJSONObject: L.status())) ?? Data()
                msg = String(decoding: d, as: UTF8.self)
            }
            return finish(id, true, msg, nil)
        }
        if trimmed.hasPrefix("run:") {
            let n = trimmed.dropFirst(4).trimmingCharacters(in: .whitespaces)
            guard has(MAC_DIR + "/" + n + ".ahk") else { return finish(id, false, "no macro called " + n, nil) }
            // a stored macro plays the way the slots play it: recalibrated first when its window moved (v8)
            return Engine.shared.runMacro(n, by: .claude, source: "inbox") { ok, msg, line in self.finish(id, ok, msg, line) }
        }
        Engine.shared.runScript(text, "macro do", by: .claude, source: "inbox") { ok, msg, line in self.finish(id, ok, msg, line) }
    }
    private func finish(_ id: String, _ ok: Bool, _ msg: String?, _ line: Int?) {
        answer(id, ok, msg, line)
        busy = false
    }
    private func answer(_ id: String, _ ok: Bool, _ msg: String?, _ line: Int?) {
        var o: [String: Any] = ["ok": ok, "at": Date().timeIntervalSince1970]
        if let m = msg { o["message"] = m }
        if let l = line { o["line"] = l }
        if let d = try? JSONSerialization.data(withJSONObject: o) {
            let tmp = INBOX + "/" + id + ".result.tmp"
            try? d.write(to: URL(fileURLWithPath: tmp))
            try? FileManager.default.moveItem(atPath: tmp, toPath: INBOX + "/" + id + ".result.json")
        }
    }
}
