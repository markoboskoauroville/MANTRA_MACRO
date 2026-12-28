#!/usr/bin/env python3
"""v71, the installed app: the playback speed beside Play. Three Sleep 400 take 1.2 s at 1x, 0.6 s at 2x, 2.4 s at 0.5x, by Play, by a quick
key, from the recorded list and through the door; the text of the macro stays as it is. No click, no focus. His speed, macro, keys and window
are put back.  (lease macro-recorder)
  python3 tests/test_speed.py play [picture.png]   about 35 s
  python3 tests/test_speed.py restart              the speed is kept when the app is quit and started again (the window comes back where it was)"""
import json, os, subprocess, sys, time, uuid
import hands
import test_v60 as T
from test_v60 import call, check, until, macro, D
TEXT = "Sleep 400\nSleep 400\nSleep 400\n"; tag = uuid.uuid4().hex[:6]; NAME = f"zz speed {tag}"; FILE = f"{D}/macros/{NAME}.ahk"; ROW = f"zz row {tag}"
def stored(): return json.load(open(D + "/settings.json")).get("speed")
def ends(name): return [r for r in map(json.loads, open(D + "/run_log.jsonl")) if r.get("event") == "run_end" and r.get("name") == name]
def took(start, name):
    n = len(ends(name)); r = start()
    if not until(lambda: len(ends(name)) > n, 15): return f"did not run: {r}"
    return ends(name)[-1]["seconds"]
def near(s, want): return isinstance(s, float | int) and want - 0.06 <= s <= want * 1.25 + 0.15
def ready():
    ui = call("/ui")
    if "speed" not in ui: check(False, "the app has no playback speed in its row"); sys.exit(1)
    if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
    if call("/status").get("state") == "on" or call("/pause").get("paused"): sys.exit("STOPPED: the input lock is held, or he paused the macros")
    return ui
def recorded():
    """a row of the recorded list with TEXT in it: a deleted macro of the test (nothing is recorded, his hands may be on the keys)"""
    open(f"{D}/macros/{ROW}.ahk", "w").write(TEXT); call("/ui/library/delete", {"name": ROW, "confirm": True})
    return next((r["id"] for r in call("/history")["rows"] if r["name"] == ROW), None)
def play():
    ui = ready(); was = hands.player(); print("his player:", was); q = D + "/quick.json"; quick = open(q, "rb").read() if os.path.exists(q) else None
    slots = json.load(open(D + "/settings.json")).get("slots")
    rows = {r["id"] for r in call("/history")["rows"]}; row = None
    key = next((k for k in "7852" if k not in json.loads(quick or b"{}")), None)
    try:
        row = recorded(); check(row, "a row with three Sleep 400 in the recorded list")
        open(FILE, "w").write(TEXT); call("/ui/load", {"macro": NAME}); time.sleep(0.4)
        ways = {"Play": (lambda: call("/ui/play", {}), NAME), "the door": (lambda: call("/run", {"name": NAME}), NAME)}
        if row: ways["the recorded list"] = (lambda: call("/history/run", {"id": row}), ROW)
        if key: macro("quick", "assign", key, NAME); ways["a quick key"] = (lambda: macro("quick", "press", key), NAME)
        else: print("NOTE  no free quick key: not tested")
        for speed, want in ((1, 1.2), (2, 0.6), (0.5, 2.4)):
            check(call("/ui/speed", {"speed": speed}).get("ok") and stored() == speed, f"{speed}x chosen and stored")
            for way, (start, name) in ways.items():
                s = took(start, name); check(near(s, want), f"{speed}x by {way}: {s} s (about {want})")
        # typed into the box, as he types it
        for typed, want in (("3x", 3), ("0,8", 0.8), ("2.5", 2.5), ("fast", 2.5), ("0", 2.5), ("999", 2.5), ("", 2.5), ("1", 1)):
            call("/ui/speed", {"typed": typed}); time.sleep(0.5); u = call("/ui")
            check(stored() == want == u["speed"], f"typed {typed!r}: {u['speed']}x, the box says {u['speed_box']}")
        call("/ui/speed", {"speed": 4}); time.sleep(0.4)
        r = call("/ui")["row"]; line = [r[k] for k in ("name", "play", "speed", "record", "stop", "new")]
        check(len({c["mid"] for c in line}) == 1 and all(abs(b["x"] - a["x"] - a["w"] - 8) < 0.6 for a, b in zip(line, line[1:])), "name, Play, speed, Record, Stop, New macro: one middle line, gaps of 8")
        check(r["new"]["x"] + r["new"]["w"] + 8 <= r["key"]["x"], "the row has room for it")
        if len(sys.argv) > 2: subprocess.run(["screencapture", "-x", "-o", "-l", str(call("/ui")["window_number"]), sys.argv[2]])
        check(open(FILE).read() == TEXT and call("/ui/text")["text"] == TEXT, "the text of the macro is as it was")
    finally:
        until(lambda: not call("/runs")["count"], 6)
        call("/ui/speed", {"speed": ui["speed"]})
        if row and row not in rows: call("/history/delete", {"id": row})
        if quick is None:
            if os.path.exists(q): os.remove(q)
        else: open(q, "wb").write(quick)
        macro("quick", "list")
        for f in (FILE, f"{D}/macros/{ROW}.ahk", f"{D}/trash/{ROW}.ahk"):
            if os.path.exists(f): os.remove(f)
        left = hands.put_back(was); check(not left, f"his player is as before, an empty one too {left or was}")      # v76
    check({r["id"] for r in call("/history")["rows"]} == rows, "his recorded list is as before")
    time.sleep(0.4); u = call("/ui"); s = json.load(open(D + "/settings.json"))
    check(all(u[k] == ui[k] for k in ("speed", "shown_macro", "keypad_alone", "keypad_keys", "frame")) and s.get("slots") == slots, f"his speed ({ui['speed']}x), macro, KEYPAD, slots and window are as before")
def restart():
    ui = ready(); run = lambda *a: subprocess.run(a, capture_output=True, text=True)
    pid = lambda: run("pgrep", "-x", "MacroRecorder").stdout.split()
    try:
        call("/ui/speed", {"speed": 0.7}); old = pid()
        run("osascript", "-e", 'quit app id "community.auroville.macrorecorder"'); until(lambda: not pid(), 10)
        until(lambda: run("open", "-g", "-a", T.APP, "--args", "--login").returncode == 0 or time.sleep(0.5), 15)
        def up():
            try: return call("/ui").get("ok")
            except Exception: return False
        until(up, 20); check(pid() not in (old, []), "the app was quit and started"); check(call("/ui").get("speed") == 0.7, f"after the restart: {call('/ui').get('speed')}x")
    finally:
        call("/ui/speed", {"speed": ui["speed"]})
        if ui["visible"]: call("/ui/open", {"focus": False, "display": "saved"}); time.sleep(0.8)
    u = call("/ui"); check(all(u[k] == ui[k] for k in ("speed", "shown_macro", "keypad_alone", "keypad_keys", "frame", "visible")), f"his speed, macro, KEYPAD and window are as before {u['frame']}")
{"play": play, "restart": restart}[sys.argv[1]]()
print("ALL OK" if not T.bad else f"{T.bad} FAILED"); sys.exit(1 if T.bad else 0)
