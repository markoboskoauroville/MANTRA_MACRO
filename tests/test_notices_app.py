"""The watcher of the notification pop-ups in the INSTALLED app (v78): the door, `macro notices`, the menu item, and a real pop-up with the
switch on and off.   python3 tests/test_notices_app.py          under the lease macro-recorder; about 30 s; his switch is put back.
`open` = the opened Notification Center, he must be away 60 s:
  takeover run --who npw --what 'Notification test, 3 seconds' --deadline 10 -- python3 tests/test_notices_app.py open
Needs build/t/NPW Notice Test.app (python3 tests/test_notices.py buttons makes it; that app must be allowed to notify)."""
import json, os, subprocess, sys, time, urllib.request
OPEN = sys.argv[1:] == ["open"]
sys.argv = [sys.argv[0], "none"]
HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(HERE + "/test_notices.py").read().split("\nif WHAT ==")[0].split('"""', 2)[2])          # its reader, its pop-ups
LOG = os.path.expanduser("~/.mantra_macro/notices.jsonl")
APP = T + "/NPW Notice Test.app"


def door(body=None):
    r = urllib.request.Request("http://127.0.0.1:8829/notices", data=json.dumps(body).encode() if body else None)
    return json.loads(urllib.request.urlopen(r, timeout=5).read())


def macro(*a):
    return subprocess.run([ROOT + "/tools/macro", "notices", *a], capture_output=True, text=True).stdout


def lines(title):
    return [l for l in map(json.loads, open(LOG)) if title in l["text"]] if os.path.exists(LOG) else []


def item():
    """the line in Macro Recorder's menu, read and pressed without opening the menu"""
    a = NSRunningApplication.runningApplicationsWithBundleIdentifier_("community.auroville.macrorecorder")[0]

    def find(e, d=0):
        if attr(e, "AXTitle") == "Close notifications after 3 seconds":
            return e
        for c in (attr(e, "AXChildren") or []) if d < 4 else []:
            if (f := find(c, d + 1)) is not None:
                return f
    return find(attr(AXUIElementCreateApplication(a.processIdentifier()), "AXExtrasMenuBar"))


was = door()["on"]
try:
    if OPEN:
        door({"on": True})
        title = f"{MARK} opened {os.getpid()}"
        a = NSRunningApplication.runningApplicationsWithBundleIdentifier_("com.apple.controlcenter")[0]
        c = [c for c in attr(attr(AXUIElementCreateApplication(a.processIdentifier()), "AXExtrasMenuBar"), "AXChildren") if "clock" in (attr(c, "AXIdentifier") or "").lower()][0]
        raise_(APP, "--post", title)
        for _ in range(40):
            if standing():
                break
            time.sleep(0.05)
        time.sleep(1.1)
        AXUIElementPerformAction(c, "AXPress"); time.sleep(3.2)
        there = any(title in t for t, _ in standing())
        AXUIElementPerformAction(c, "AXPress")
        check(there, "opened: the notice still stands in the Notification Center after 3.2 s")
        check(not lines(title), "opened: no line in the log")
    else:
        s = door({"on": True})
        check(s["on"] and s["trusted"], f"door: on, Accessibility there ({s})")
        t1 = f"{MARK} app on {os.getpid()}"
        raise_(APP, "--post", t1); x = stood(t1, 9); time.sleep(0.5)
        check(x and 3 <= x <= 5, f"on: gone after {x and round(x, 1)} s (3 to 5)")
        check([l["did"] for l in lines(t1)] == ["close"], f"on: one line in his log")
        check(t1 in macro("log"), "macro notices log shows it")
        check(macro("off").startswith("off") and not door()["on"], "macro notices off")
        check(attr(item(), "AXMenuItemMarkChar") is None, "menu: no mark while off")
        t2 = f"{MARK} app off {os.getpid()}"
        raise_(APP, "--post", t2); time.sleep(4.6)          # a banner goes by itself after about 5 s
        check(any(t2 in t for t, _ in standing()), "off: still there after 4.6 s"); check(not lines(t2), "off: no line in the log")
        AXUIElementPerformAction(item(), "AXPress"); time.sleep(0.7)
        check(door()["on"] and bool(attr(item(), "AXMenuItemMarkChar")), "menu: a press switches it on, with its mark")
        check(json.load(open(os.path.expanduser("~/.mantra_macro/settings.json")))["noticeWatch"] is True, "the switch is saved")
        check(macro().startswith("on"), "macro notices says on")
finally:
    door({"on": was})
    subprocess.run(["pkill", "-x", "NoticeHelper"])
    for _, e in standing():
        close_mine(e) if not OPEN else None
    shutil.rmtree(tmp, ignore_errors=True)
print("FAILED: " + str(len(bad)) if bad else "all green")
sys.exit(bool(bad))
