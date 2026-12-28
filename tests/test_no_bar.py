#!/usr/bin/env python3
"""v77: a lock asked for with {"bar": false} draws no bar, every way to stop it still works, and the target of a click is known without the dark.
Without the option the bar and its HOLD 3 s TO STOP are as before.   ~/.pyenv/versions/3.10.14/bin/python3 tests/test_no_bar.py
Builds and starts its own lock (tests/lockhost.py); the installed app is not touched. His keys and clicks are held for about 10 s in all, each
time at most 5 s, never while he works or another holds the lease keyboard. No app is brought to the front, nothing is clicked."""
import os, subprocess, sys, time, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import Quartz as Q
import lockhost
H = None
ME = "test_no_bar"


def until(check, limit):
    t = time.time() + limit
    while time.time() < t:
        r = check()
        if r:
            return r
        time.sleep(0.03)
    return check()


def still():
    return Q.CGEventSourceSecondsSinceLastEventType(Q.kCGEventSourceStateHIDSystemState, Q.kCGAnyInputEventType)


class NoBar(unittest.TestCase):
    def setUp(self):
        if not until(lambda: still() > 3, 90):
            self.fail("NOT RUN: he is working")

    def tearDown(self):
        H.call("POST", "/release-all", {})
        until(lambda: H.call("GET", "/status")["lock"] == "off", 3)

    def lock(self, hold=4, **more):
        r = until(lambda: (lambda a: a if not a.get("busy") else None)(
            H.call("POST", "/lock", dict(owner=ME, pid=os.getpid(), text="a test of the lock", max_hold=hold, idle=30, dim=False, restore=False, **more))), 5)
        self.assertTrue(r and r["ok"], r)
        time.sleep(0.3)

    def bars(self):
        return [w for w in H.windows() if "bar" in w[0] or w[4] == 42]

    def state(self):
        s = H.call("GET", "/status")
        return s["lock"], s["ended"]

    def chord(self):
        for down in (True, False):
            e = Q.CGEventCreateKeyboardEvent(None, 53, down)
            Q.CGEventSetFlags(e, Q.kCGEventFlagMaskControl | Q.kCGEventFlagMaskAlternate | Q.kCGEventFlagMaskCommand if down else 0)
            Q.CGEventPost(Q.kCGHIDEventTap, e)

    def test_no_bar_when_asked(self):
        self.lock(bar=False)
        self.assertEqual(H.windows(), [])
        time.sleep(1.3)                                  # the look every second whether the bars are seen brings none back
        self.assertEqual((H.windows(), self.state()[0]), ([], "on"))

    def test_the_bar_as_before(self):
        n = len(Q.CGGetActiveDisplayList(16, None, None)[1])
        self.lock(bar=False)
        H.call("POST", "/unlock", {"owner": ME})
        self.lock()                                      # the option belonged to the lock before
        self.assertEqual(len(self.bars()), n)

    def test_chord_with_and_without_bar(self):
        for more in ({}, {"bar": False}):
            with self.subTest(more):
                self.lock(**more)
                self.chord()
                self.assertTrue(until(lambda: self.state() == ("off", "chord"), 1), self.state())
                self.assertTrue(until(lambda: not H.windows(), 1), H.windows())

    def test_release_all_and_watchdog_with_and_without_bar(self):
        for more in ({}, {"bar": False}):
            with self.subTest(more):
                self.lock(**more)
                H.call("POST", "/release-all", {"why": "release-all"})
                self.assertTrue(until(lambda: self.state() == ("off", "release-all"), 1), self.state())
                self.lock(hold=1, **more)
                self.assertTrue(until(lambda: self.state()[0] == "off", 2), self.state())
                self.assertIn(self.state()[1], ("time", "cap"))

    def test_stop_held_3_s_on_the_bar(self):
        self.lock(hold=5)
        x, y, w, h = min(self.bars(), key=lambda b: b[1] == 0)[1:]
        at = Q.CGPointMake(x + w / 2 + (700 + 16 + 260) / 2 - 130, y + h / 2)      # the middle of the button, as makeBar places it
        was = Q.CGEventGetLocation(Q.CGEventCreate(None))
        def mouse(kind, p):
            Q.CGEventPost(Q.kCGHIDEventTap, Q.CGEventCreateMouseEvent(None, kind, p, Q.kCGMouseButtonLeft))
        try:
            mouse(Q.kCGEventMouseMoved, at)
            mouse(Q.kCGEventLeftMouseDown, at)
            time.sleep(1)
            self.assertEqual(self.state()[0], "on", "a short press stops nothing")
            self.assertTrue(until(lambda: self.state() == ("overridden", "takeover"), 3), self.state())
        finally:
            mouse(Q.kCGEventLeftMouseUp, at)
            Q.CGWarpMouseCursorPosition(was)

    def test_the_target_is_known_without_the_dark(self):
        d = Q.CGDisplayBounds(next((i for i in Q.CGGetActiveDisplayList(16, None, None)[1] if Q.CGDisplayIsBuiltin(i)), Q.CGMainDisplayID()))
        x, y = d.origin.x + d.size.width / 2, d.origin.y + d.size.height / 2
        self.lock(bar=False)
        self.assertNotIn("hole", H.call("GET", "/spotlight"))
        self.assertEqual(H.shows(x, y), "shown")
        s = H.call("GET", "/spotlight")
        r = s.get("hole") or {"x": 0, "y": 0, "w": 0, "h": 0}
        self.assertTrue(r["x"] <= x <= r["x"] + r["w"] and r["y"] <= y <= r["y"] + r["h"], s)
        # a step that names its target itself does not bring the dark either
        H.call("POST", "/spotlight", {"rect": {"x": x, "y": y, "w": 100, "h": 50}})
        s = H.call("GET", "/spotlight")
        self.assertEqual((s["active"], s.get("hole")), (False, {"x": x - 8, "y": y - 8, "w": 116, "h": 66}))
        self.assertEqual(H.windows(), [])
        H.call("POST", "/unlock", {"owner": ME})
        self.assertNotIn("hole", H.call("GET", "/spotlight"))
        self.lock()                                      # as before: with a bar and without the dark no target is kept
        H.shows(x, y)
        self.assertNotIn("hole", H.call("GET", "/spotlight"))


if __name__ == "__main__":
    lockhost.build()
    print("shell: " + sys.executable, flush=True)
    sys.path.insert(0, os.path.expanduser("~/.local/lib/mantra"))
    import dispatchclient as dc
    g = dc.acquire("keyboard", who="tk9", what="test_no_bar: the lock's own test", ttl=300, wait=300, app="none", pid=os.getpid(), quiet=True, restore=False)
    H = lockhost.Host()
    try:
        ok = unittest.main(exit=False, verbosity=2).result.wasSuccessful()
    finally:
        H.close()
        if not g.get("reentrant"):
            dc.release(g["token"], "test over", quiet=True)
    sys.exit(not ok)
