#!/usr/bin/env python3
"""v65, the installed app: where its window opens. No saved place: the built-in display. Moved, then the app started again: the same place.
A test's opening (the door, the launch argument --test): always the built-in display, and his saved place is not written over.
The app is really quit and started; no key, no click, no focus. His saved place and the window (open or closed) are put back.
  python3 tests/test_window_place.py [--read]     (lease macro-recorder; --read: only what the app says now; about 40 s)"""
import json, subprocess, sys, time, urllib.error, urllib.request
APP, DOM, KEY = "/Applications/Macro Recorder (Mantra).app", "community.auroville.macrorecorder", "NSWindow Frame MacroRecorderWindow"
bad = 0
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8829" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"})
    try: return json.load(urllib.request.urlopen(r, timeout=8))
    except urllib.error.HTTPError as e: return json.loads(e.read() or b"{}")
def ok(c, what):
    global bad
    bad += not c; print(("ok   " if c else "FAIL ") + what, flush=True)
def saved():
    r = subprocess.run(["defaults", "read", DOM, KEY], capture_output=True, text=True)
    return r.stdout.rstrip("\n") if r.returncode == 0 else None
def running(): return subprocess.run(["pgrep", "-x", "MacroRecorder"], capture_output=True).returncode == 0
def stop():
    subprocess.run(["macro", "ax-quit", "Macro Recorder (Mantra)"], capture_output=True, timeout=30)
    end = time.time() + 6
    while running() and time.time() < end: time.sleep(0.2)
    if running(): subprocess.run(["osascript", "-e", f'quit app id "{DOM}"'], capture_output=True, timeout=30)
    end = time.time() + 10
    while running() and time.time() < end: time.sleep(0.2)
    if running(): sys.exit("STOPPED: the app does not quit")
def start(*args):
    subprocess.run(["open", "-g", "-a", APP, "--args", "--login", *args], check=True)
    for _ in range(60):
        time.sleep(0.3)
        try:
            if call("/ui").get("ok"): time.sleep(0.5); return
        except OSError: pass
    sys.exit("STOPPED: the app does not answer after the start")
def opened(display=None):
    call("/ui/open", {"focus": False, **({"display": display} if display else {})}); time.sleep(0.5); return call("/ui")
def move(f):          # from outside, through System Events: `macro ax-window` on the app's own window ended it up to v72 (tests/test_own_window.py)
    r = subprocess.run(["osascript", "-e", f'tell application "System Events" to tell process "MacroRecorder" to tell window 1\nset position to {{{f[0]}, {f[1]}}}\nset size to {{{f[2]}, {f[3]}}}\nend tell'], capture_output=True, text=True, timeout=30)
    if r.returncode: print("     move:", r.stderr.strip())
def place(f):
    stop()
    subprocess.run(["defaults", "delete", DOM, KEY], capture_output=True) if f is None else subprocess.run(["defaults", "write", DOM, KEY, f], check=True)

ui = call("/ui")
if "frame" not in ui: print(f"FAIL v{ui.get('version')} does not say where its window is (GET /ui: frame, display)"); sys.exit(1)
print("now:", {k: ui[k] for k in ("version", "visible", "frame", "display", "place")}, "saved:", saved())
if "--read" in sys.argv: sys.exit(0)
if ui["unsaved"] or ui["recording"] or call("/runs")["count"] or call("/status")["lock"] != "off": sys.exit("STOPPED: unsaved changes, a recording, a macro or the input lock")
his = saved()
try:
    place(None); start()
    u = opened("saved"); ok(u["visible"] and u["display"] == "built-in", f"no saved place: it opens on the built-in display {u['frame']}")
    x, y, w, h = u["frame"]; want = [x + 40, y + 50, w, h - 60]
    move(want); time.sleep(0.5); ok(call("/ui")["frame"] == want, f"moved by the test to {want}")
    stop(); start()
    u = opened("saved"); ok(u["frame"] == want, f"started again: the same place {u['frame']}")
    call("/ui/close", {}); u = opened("saved"); ok(u["frame"] == want, "closed and opened: the same place")
    call("/ui/close", {}); s = saved(); u = opened()
    ok(u["display"] == "built-in" and u["place"] == "test" and u["frame"] != want, f"a test's opening: the middle of the built-in display {u['frame']}")
    ok(saved() == s, "his saved place is not written over by it")
    call("/ui/close", {}); u = opened("saved"); ok(u["frame"] == want, "his next opening: his place again")
    stop(); start("--test"); u = opened("saved")
    ok(u["display"] == "built-in" and u["place"] == "test" and u["frame"] != want and saved() == s, f"started with --test: the built-in display, nothing saved {u['frame']}")
finally:
    place(his); start()
    if ui["visible"]: opened("saved")
u = call("/ui"); ok(saved() == his or his is None, f"his saved place is back: {his}")
ok(u["visible"] == ui["visible"], "the window is " + ("open" if ui["visible"] else "closed") + " as it was found")
print("ALL OK" if not bad else f"{bad} FAILED"); sys.exit(bool(bad))
