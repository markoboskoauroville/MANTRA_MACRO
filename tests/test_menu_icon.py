#!/usr/bin/env python3
"""v70, the installed app: the menu-bar icon is the dots of a keypad in every state and the item is as wide as the icon with a small padding.
Off, KEYPAD on (both sets of keys), a macro runs, recording, paused: one shape, one width; only the colour tells the state, the words
stand in the card and in the menu. His KEYPAD, keys, macro and history are put back. No key, no click, no focus. About 12 s.
  python3 tests/test_menu_icon.py [folder for the pictures of the item]      (lease macro-recorder)"""
import json, os, subprocess, sys, time
import Quartz
import test_v60 as T
from test_v60 import call, check, until, D
DOTS, ON, OFF, REC = "circle.grid.3x3.fill", "#e9853b", "#a5998a", "red"
def bar():
    """the app's items, one a display: (y, x, width), and the window numbers"""
    w = [w for w in Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionOnScreenOnly, 0)
         if w.get("kCGWindowLayer") == 25 and w.get("kCGWindowOwnerName", "").startswith("Macro Recorder")]
    return sorted((int(b["Y"]), int(b["X"]), int(b["Width"])) for x in w for b in [x["kCGWindowBounds"]]), [x["kCGWindowNumber"] for x in w]
seen = {}
def look(state, colour, words):
    # the icon and the menu follow the state twice a second: both are waited for (the icon may have had this colour already)
    until(lambda: (lambda u: u.get("menu_colour") == colour and words in u.get("menu_status", ""))(call("/ui")), 2.5); time.sleep(0.2)
    u = call("/ui"); b, ids = bar(); seen[state] = (u.get("menu_icon"), tuple(sorted({x[2] for x in b})))
    check(u.get("menu_icon") == DOTS, f"{state}: the dots ({u.get('menu_icon')})")
    check(u.get("menu_colour") == colour, f"{state}: {colour} ({u.get('menu_colour')})")
    wide = u.get("menu_icon_width", 17)
    check(b and all(wide <= x[2] <= wide + 12 for x in b), f"{state}: the item is at most the icon ({wide}) + 12 px: {[x[2] for x in b]}")
    check(u.get("menu_title", "?") == "", f"{state}: no words beside the icon")
    check(words in u.get("menu_status", ""), f"{state}: the menu says {words}: {u.get('menu_status')}")
    if len(sys.argv) > 1:
        for i, n in enumerate(ids): subprocess.run(["screencapture", "-x", "-o", "-l", str(n), f"{sys.argv[1]}/{state.replace(' ', '-')}-{i}.png"])
ui = call("/ui")
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
if call("/status").get("state") == "on" or call("/pause").get("paused"): sys.exit("STOPPED: the input lock is held, or he paused the macros")
keep = {f: open(f, "rb").read() if os.path.exists(f) else None for f in (D + "/last.ahk", D + "/last.json")}
his = json.load(open(D + "/settings.json")).get("historyRow")
rows = {r["id"] for r in call("/history")["rows"]}; row = made = None
try:
    call("/ui/keypad-alone", {"on": False}); look("off", OFF, "KEYPAD off")
    call("/ui/keypad-alone", {"on": True})
    call("/ui/keypad-keys", {"keys": "numpad"}); look("numpad", ON, "NUMPAD")
    call("/ui/keypad-keys", {"keys": "row"}); look("number row", ON, "NUMBER ROW")
    call("/ui/keypad-alone", {"on": False})
    call("/run", {"name": "zz icon", "script": "Sleep 3000\n"}); look("running", ON, "running")
    until(lambda: not call("/runs")["count"], 6)
    call("/pause", {"by": "test_menu_icon"}); look("paused", OFF, "PAUSED"); call("/resume", {"by": "test_menu_icon"})
    call("/ui/record", {"on": True}); look("recording", REC, "recording")
    r = call("/ui/record", {"on": False}); row, made = r.get("history_row"), r.get("macro")          # v72: a stray mouse move is a macro at once
    check(len(set(seen.values())) == 1, f"one shape, one width in all {len(seen)} states: {set(seen.values())}")
finally:
    if call("/pause").get("paused"): call("/resume", {"by": "test_menu_icon"})
    if call("/ui")["recording"]: r = call("/ui/record", {"on": False}); row, made = r.get("history_row"), r.get("macro")
    if row and row not in rows:
        if made and made.startswith("Untitled Macro "):
            call("/ui/library/delete", {"name": made, "confirm": True}); t = f"{D}/trash/{made}.ahk"
            if os.path.exists(t): os.remove(t)
        call("/history/delete", {"id": row})
    if ui["shown_macro"]: call("/ui/load", {"macro": ui["shown_macro"]})
    elif his: call("/history/open", {"id": his})
    for f, b in keep.items():
        if b is not None: open(f, "wb").write(b)
        elif os.path.exists(f): os.remove(f)
    call("/ui/keypad-keys", {"keys": ui["keypad_keys"]}); call("/ui/keypad-alone", {"on": ui["keypad_alone"]})
u = call("/ui")
check(all(u[k] == ui[k] for k in ("keypad_alone", "keypad_keys", "shown_macro")), "his KEYPAD, keys and macro are as before")
check({r["id"] for r in call("/history")["rows"]} == rows, "his recorded list is as before")
print("ALL OK" if not T.bad else f"{T.bad} FAILED"); sys.exit(1 if T.bad else 0)
