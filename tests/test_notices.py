"""Notification pop-ups are closed after 3 seconds (app/NoticeWatch.swift), by Close only.   python3 tests/test_notices.py [plain ask buttons off]

Real pop-ups of its own, beside the installed app: the watcher runs in a host of its own (tests/NoticeHost.swift) that touches only
pop-ups with this run's mark or the helper's name. No key, no click. plain = a banner; ask = the permission question of macOS, raised by
"NPW Notice Ask"; buttons = a persistent one with two buttons, raised by "NPW Notice Test" (that app must be allowed once to
notify: System Settings > Notifications); off = with the switch off nothing is closed by the watcher.
open = the Notification Center opened for 3 seconds: what stands in it is left alone. He must be away (60 s without a hand), so it runs alone:
  takeover run --who npw --what 'Notification test, 3 seconds' --deadline 10 -- python3 tests/test_notices.py open      (build first: plain)
An own accessibility reader times every pop-up. He may be working: a mouse that moved must have been moved by a hand."""
import json, os, shutil, subprocess, sys, tempfile, time
import Quartz
from AppKit import NSRunningApplication
from ApplicationServices import (AXUIElementCopyActionNames, AXUIElementCopyAttributeValue, AXUIElementCreateApplication, AXUIElementPerformAction)

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
T = ROOT + "/build/t"
WHAT = sys.argv[1:] or ["plain", "ask", "buttons", "off"]
MARK = "NPW"
tmp = tempfile.mkdtemp()
bad = []


def check(ok, what):
    print(("ok    " if ok else "FAIL  ") + what, flush=True)
    if not ok:
        bad.append(what)


def swift(out, *src):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    r = subprocess.run(["swiftc", "-swift-version", "5", "-parse-as-library", *src, "-o", out], cwd=ROOT, capture_output=True, text=True)
    if r.returncode:
        raise SystemExit("does not build: " + r.stderr[-1500:])


def helper(name, ident):
    app = f"{T}/{name}.app"
    shutil.rmtree(app, ignore_errors=True)
    swift(app + "/Contents/MacOS/NoticeHelper", "tests/NoticeHelper.swift")
    import plistlib
    with open(app + "/Contents/Info.plist", "wb") as f:
        plistlib.dump({"CFBundleName": name, "CFBundleDisplayName": name, "CFBundleIdentifier": ident, "CFBundleExecutable": "NoticeHelper",
                       "CFBundlePackageType": "APPL", "CFBundleVersion": "1", "LSUIElement": True, "NSUserNotificationAlertStyle": "alert"}, f)
    subprocess.run(["codesign", "--force", "-s", "Mantra Apps", app], check=True, capture_output=True)
    return app


def attr(e, a):
    r, v = AXUIElementCopyAttributeValue(e, a, None)
    return v if r == 0 else None


def standing():
    """every pop-up of this test on the screen: [(text, element)]"""
    out = []

    def walk(e, d):
        if (attr(e, "AXSubrole") or "").startswith("AXNotificationCenter"):
            t = attr(e, "AXAttributedDescription")
            out.append((t.string() if hasattr(t, "string") else str(t or ""), e))
        elif d < 8 and not (attr(e, "AXIdentifier") or "").startswith("widget"):
            for c in attr(e, "AXChildren") or []:
                walk(c, d + 1)
    for a in NSRunningApplication.runningApplicationsWithBundleIdentifier_("com.apple.notificationcenterui"):
        for w in attr(AXUIElementCreateApplication(a.processIdentifier()), "AXWindows") or []:
            walk(w, 0)
    return [(t, e) for t, e in out if MARK in t]


def close_mine(e):
    for a in AXUIElementCopyActionNames(e, None)[1] or []:
        if a.split("\n")[0] == "Name:Close":
            AXUIElementPerformAction(e, a)


def front():
    return subprocess.run(["lsappinfo", "front"], capture_output=True, text=True).stdout.strip()


def mouse():
    p = Quartz.CGEventGetLocation(Quartz.CGEventCreate(None))
    return round(p.x), round(p.y)


def hand():
    """seconds since a hand moved the mouse (hardware only, never a posted event)"""
    return Quartz.CGEventSourceSecondsSinceLastEventType(Quartz.kCGEventSourceStateHIDSystemState, Quartz.kCGEventMouseMoved)


class Host:
    def __init__(self):
        self.log = tmp + "/notices.jsonl"
        self.p = subprocess.Popen([T + "/NoticeHost", self.log, MARK], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        up = self.p.stdout.readline().strip()
        if up != "up true":
            raise SystemExit("NoticeHost: " + up + " (false = this terminal has no Accessibility)")

    def say(self, w):
        self.p.stdin.write(w + "\n"); self.p.stdin.flush()
        return json.loads(self.p.stdout.readline())

    def lines(self):
        return [json.loads(l) for l in open(self.log)] if os.path.exists(self.log) else []


def raise_(app, *args):
    log = f"{tmp}/{time.time()}.log"
    subprocess.run(["open", "-g", "-n", app, "--args", "--log", log, *args], check=True)
    return log


def stood(text, limit):
    """seconds the pop-up with this text stood (None = never came, limit = still there)"""
    t0 = time.time(); came = None
    while time.time() - t0 < 12:
        there = any(text in t for t, _ in standing())
        now = time.time()
        if there and came is None:
            came = now
        if came and not there:
            return now - came
        if came and now - came > limit:
            return limit
        time.sleep(0.1)
    return None


def told(log):
    return open(log).read().splitlines() if os.path.exists(log) else []


def clock():
    """the clock in the menu bar: its press opens and closes the Notification Center"""
    a = NSRunningApplication.runningApplicationsWithBundleIdentifier_("com.apple.controlcenter")[0]
    for c in attr(attr(AXUIElementCreateApplication(a.processIdentifier()), "AXExtrasMenuBar"), "AXChildren") or []:
        if "clock" in (attr(c, "AXIdentifier") or "").lower():
            return c


if WHAT == ["open"]:
    h, c, title = Host(), clock(), f"{MARK} open {os.getpid()}"
    try:
        h.say("on")
        raise_(T + "/NPW Notice Test.app", "--post", title)
        for _ in range(40):
            if standing():
                break
            time.sleep(0.05)
        time.sleep(1.1)                                  # the watcher has seen it
        AXUIElementPerformAction(c, "AXPress")
        t0 = time.time()
        time.sleep(3.2)
        there = [t for t, _ in standing()]
        AXUIElementPerformAction(c, "AXPress")
        check(any(title in t for t in there), f"open: still in the Notification Center after {time.time() - t0:.1f} s ({len(there)} of this test there)")
        check(not h.lines(), f"open: no line in the log ({h.lines()})")
    finally:
        h.p.kill()
        subprocess.run(["pkill", "-x", "NoticeHelper"])
        shutil.rmtree(tmp, ignore_errors=True)
    print("FAILED" if bad else "all green")
    sys.exit(bool(bad))

swift(T + "/NoticeHost", "app/NoticeWatch.swift", "app/AXOwn.swift", "tests/NoticeHost.swift")
IDENT = f"community.auroville.npwnoticeask.{int(time.time())}"          # macOS asks once for each app: a new one each run
ask = helper("NPW Notice Ask", IDENT) if {"ask", "off"} & set(WHAT) else None
btn = helper("NPW Notice Test", "community.auroville.npwnoticetest") if "buttons" in WHAT else None
h = Host()
n = 0


def app_switch(on=None):
    """the watcher of the installed app: off while this test runs, then as it was (None = app without it, or not running)"""
    r = subprocess.run(["curl", "-s", "-m", "3", "http://127.0.0.1:8829/notices"] + ([] if on is None else ["-d", json.dumps({"on": on})]), capture_output=True, text=True).stdout
    return json.loads(r or "{}").get("on")


his = app_switch()
if his:
    app_switch(False)
try:
    h.say("on")
    for k in [w for w in WHAT if w != "off"]:
        title = f"{MARK} {k} {os.getpid()}"
        f0, m0, t0 = front(), mouse(), time.time()
        if k == "plain":
            log = None
            subprocess.run(["osascript", "-e", f'display notification "a test, it goes by itself" with title "{title}"'], check=True)
            text = title
        elif k == "ask":
            log, text = raise_(ask, "--ask"), "NPW Notice Ask"
        else:
            log, text = raise_(btn, "--post", title), title
        s = stood(text, 9)
        f1, m1 = front(), mouse()
        check(s is not None and 3 <= s <= 5, f"{k}: gone after {s if s is None else round(s, 1)} s (3 to 5)")
        check(f0 == f1, f"{k}: the front app is the same ({f0} {f1})")
        check(m0 == m1 or hand() < time.time() - t0, f"{k}: the mouse was not moved, or by a hand ({m0} {m1})")
        time.sleep(0.5)
        mine = [l for l in h.lines() if text in l["text"]]
        n += 1
        check(len(h.lines()) == n and len(mine) == 1 and mine[0]["did"] == "close", f"{k}: one line in the log: {json.dumps(mine)}")
        if k == "ask":
            check(told(log)[1:] == ["answer false"], f"ask: Allow was not pressed ({told(log)})")          # macOS takes Close for a no
        if k == "buttons":
            got = [l for l in told(log) if l.startswith("action")]
            check(got == ["action com.apple.UNNotificationDismissActionIdentifier"], f"buttons: the helper received Close and nothing else ({told(log)})")
    if "off" in WHAT:
        h.say("off")
        ask = helper("NPW Notice Ask", IDENT + ".off")
        raise_(ask, "--ask")
        s = stood("NPW Notice Ask", 8)
        check(s == 8, f"off: still there after {s} s")
        check(len(h.lines()) == n, "off: no line in the log")
    check(oct(os.stat(h.log).st_mode)[-3:] == "600", "the log can be read by him only") if n else None
finally:
    h.p.kill()
    if his:
        app_switch(True)
    for _, e in standing():
        close_mine(e)
    subprocess.run(["pkill", "-x", "NoticeHelper"])
    if ask:
        subprocess.run(["/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", "-u", ask])
    shutil.rmtree(tmp, ignore_errors=True)
print("FAILED: " + str(len(bad)) if bad else "all green")
sys.exit(bool(bad))
