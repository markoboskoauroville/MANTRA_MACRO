// Tests of the kit, run by the workflow of an app that carries it (never on Marko's Mac):
//   swiftc -O -swift-version 5 -parse-as-library app/TapGuard.swift tests/TapGuardTests.swift -o build/tap_tests && build/tap_tests
import CoreGraphics
import Foundation

@main enum TapGuardTests {
    static var bad = 0
    static func check(_ ok: Bool, _ what: String) { print((ok ? "ok    " : "FAIL  ") + what); if !ok { bad += 1 } }
    static func main() {
        check(!TapJudge.slow(events: 0, sumMs: 0, maxMs: 0), "no events: nothing is judged")
        check(!TapJudge.slow(events: 0, sumMs: 9000, maxMs: 9000), "no events, whatever the figures say: not slow")
        check(!TapJudge.slow(events: 500, sumMs: 30, maxMs: 2), "0.06 ms each: fine")
        check(!TapJudge.slow(events: 1, sumMs: 40, maxMs: 40), "one event held up by a busy Mac is no evidence")
        check(TapJudge.slow(events: 3, sumMs: 18, maxMs: 7), "6 ms on average over 3 events: slow")
        check(TapJudge.slow(events: 1, sumMs: 300, maxMs: 300), "one callback of 300 ms: slow")
        check(TapJudge.slow(events: 1000, sumMs: 400, maxMs: 250), "a single 250 ms among fast ones: slow")
        var j = TapJudge()
        check(j.judge(events: 10, sumMs: 1, maxMs: 0.2, now: 0) == .ok, "fast: ok")
        check(j.judge(events: 10, sumMs: 100, maxMs: 20, now: 10) == .rest(30), "first time: 30 s aside")
        check(j.judge(events: 10, sumMs: 100, maxMs: 20, now: 60) == .rest(30), "second time: 30 s aside")
        check(j.judge(events: 10, sumMs: 100, maxMs: 20, now: 120) == .off, "third within 10 minutes: off")
        var k = TapJudge()
        _ = k.judge(events: 9, sumMs: 90, maxMs: 20, now: 0); _ = k.judge(events: 9, sumMs: 90, maxMs: 20, now: 300)
        check(k.judge(events: 9, sumMs: 90, maxMs: 20, now: 700) == .rest(30), "the first one is over 10 minutes old: aside again, not off")

        // the real tap, where the runner allows one: the main thread is blocked and the events still pass
        let seen = NSLock(); var count = 0, onMain = 0
        let g = TapGuard("test", types: [.keyDown, .keyUp], log: { print("      " + $0) }) { _, e in
            guard e.getIntegerValueField(.eventSourceUserData) == 0x7E57 else { return false }
            seen.lock(); count += 1; if Thread.isMainThread { onMain += 1 }; seen.unlock()
            return true
        }
        guard g.start() else { print("skip  no event tap on this machine (no Accessibility)"); exit(bad == 0 ? 0 : 1) }
        func post(_ times: Int) {
            for _ in 0..<times { for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: 80, keyDown: down)
                e?.setIntegerValueField(.eventSourceUserData, value: 0x7E57); e?.post(tap: .cgSessionEventTap)
            } }
        }
        post(20); Thread.sleep(forTimeInterval: 0.6)            // the main thread sleeps: a tap on it would see nothing
        seen.lock(); let a = count, m = onMain; seen.unlock()
        if a == 0 { print("skip  this machine delivers no posted events to a tap") } else {
            check(a == 40, "40 events handled while the main thread was blocked (got \(a))")
            check(m == 0, "never on the main thread")
            let s = g.status()
            check((s["events"] as? Int) == 40 && (s["avg_ms"] as? Double ?? 9) < 1, "own time measured: \(s)")
            g.enable(false); post(5); Thread.sleep(forTimeInterval: 0.4)
            seen.lock(); let b = count; seen.unlock()
            check(b == a, "switched off: the events pass by")
            g.enable(true); post(5); Thread.sleep(forTimeInterval: 0.4)
            seen.lock(); let c = count; seen.unlock()
            check(c == a + 10, "on again")
        }
        g.stop(); check(!g.made, "stopped")
        _ = g.start(); check(g.made, "started again"); g.stop()
        print(bad == 0 ? "ALL OK" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
    }
}
