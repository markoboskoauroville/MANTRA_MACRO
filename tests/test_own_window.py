#!/usr/bin/env python3
"""v73, the installed app: accessibility on the recorder's OWN window (macro ax-window "Macro Recorder (Mantra)" move ...) ended the app up to v72.
The window is opened by the test on the built-in display, never his; closed again. No focus change; one script takes the input lock for about a
second. His settings, saved place, macro and KEYPAD are compared; when the app ends it is started again.
  python3 tests/test_own_window.py      (lease macro-recorder; about 15 s)"""
import json, os, subprocess, sys, threading, time
import hands
import test_v60 as T
from test_v60 import call, check, until, D
ME, DOM, KEY = "Macro Recorder (Mantra)", "community.auroville.macrorecorder", "NSWindow Frame MacroRecorderWindow"
def pid(): return subprocess.run(["pgrep", "-x", "MacroRecorder"], capture_output=True, text=True).stdout.split()
def saved(): return subprocess.run(["defaults", "read", DOM, KEY], capture_output=True, text=True).stdout.strip()
def settings(): return json.load(open(D + "/settings.json"))
def up():
    try: return bool(call("/ui").get("ok"))
    except Exception: return False
def win(op, **k):
    try: return call("/ax/window", {"app": ME, "op": op, **k})
    except Exception as e: return {"ok": False, "error": f"connection closed: {e}"}
def alive(what):
    time.sleep(0.3)
    if pid() == old and up(): return
    check(False, f"the app ended at: {what}"); raise SystemExit(1)
ui = call("/ui")
if ui["unsaved"] or ui["recording"] or call("/runs")["count"] or call("/status")["lock"] != "off": sys.exit("STOPPED: unsaved changes, a recording, a macro or the input lock: his")
if ui["visible"]: sys.exit("STOPPED: his window is open; it keeps its place")
old, his, place = pid(), settings(), saved(); was = hands.keep()
try:
    call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.8); u = call("/ui")
    check(u["visible"] and u["display"] == "built-in", f"the test's window is on the built-in display {u['frame']}")
    x, y, w, h = u["frame"]; frame = lambda: call("/ui")["frame"]
    r = win("move", x=x + 30, y=y + 20); alive("move"); check(r["ok"] and frame()[:2] == [x + 30, y + 20], f"moved: {frame()}")
    r = win("resize", w=w, h=h - 40); alive("resize"); check(r["ok"] and frame()[3] == h - 40, f"resized: {frame()}")
    r = win("frame", x=x, y=y, w=w, h=h); alive("frame"); check(r["ok"] and frame() == [x, y, w, h], f"frame: {frame()}")
    stop, n = threading.Event(), [0, 0]
    def reads():
        while not stop.is_set():
            for v in ("tree", "windows", "find"):
                try: n[not call("/ax/" + v, {"app": ME, "max": 300, "role": "button"} if v == "find" else {"app": ME, "max": 300}).get("ok")] += 1
                except Exception: n[1] += 1
    t = threading.Thread(target=reads); t.start()
    good = 0
    for i in range(20): good += bool(win("move", x=x + i, y=y + i).get("ok"))
    stop.set(); t.join(); alive("20 moves while it is read"); check(good == 20 and n[0] > 0 and not n[1], f"{good} of 20 moves while its tree was read {n[0]} times, {n[1]} reads failed")
    r = win("raise"); alive("raise"); check(r["ok"], "raised")
    win("minimize"); alive("minimize"); check(until(lambda: win("list")["windows"][0].get("minimized")), "minimized")
    win("unminimize"); alive("unminimize"); check(until(lambda: call("/ui")["visible"]), "and back")
    p = subprocess.run(["macro", "do", f'AXWindow "{ME}", "move", "", {x + 50}, {y + 10}\nSleep 200\nAXWindow "{ME}", "move", "{ME}", {x + 60}, {y + 15}'], capture_output=True, text=True, timeout=120)
    alive("a script"); check(p.returncode == 0 and frame()[:2] == [x + 60, y + 15], f"a script moves it, not its own lock bar, with and without the title: {frame()} {(p.stdout + p.stderr).strip()[-120:]}")
    r = win("close"); alive("close"); check(r["ok"] and until(lambda: not call("/ui")["visible"]), "closed by its close button")
    r = call("/ax/window", {"app": "Finder", "op": "list"}); check(r.get("ok"), "another app still answers")
finally:
    if not until(up, 3):
        subprocess.run(["open", "-g", "-a", T.APP, "--args", "--login"]); until(up, 20); print("      started again, pid", pid())
    call("/ui/close", {})
    left = hands.put_back(was); check(not left, f"his player and KEYPAD are as before, an empty player too {left or was}")
    call("/ui/tab", {"tab": ui["tab"]}); time.sleep(0.5); u, s = call("/ui"), settings()
    check(s == his and saved() == place, "his settings and the saved place of his window are the same")
    check(all(u[k] == ui[k] for k in ("shown_macro", "keypad_alone", "keypad_keys", "speed", "visible")), f"his macro {u['shown_macro']!r}, KEYPAD and speed too")
check(pid() == old, "the same process from start to end")
print("ALL OK" if not T.bad else f"{T.bad} FAILED"); sys.exit(1 if T.bad else 0)
