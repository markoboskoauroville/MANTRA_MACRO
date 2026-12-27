#!/usr/bin/env python3
"""v64, the installed app: QUICK ASSIGN EDITOR. A test macro on an empty keypad key (7, else the first empty one): the door opens that key
in the editor, unlocked; one line is changed there and saved; the key runs the changed line (lines counted). Then its file is taken out of
the list: the key's own copy opens, the edit is in quick.json at once and the key runs it. His keys, his player and the LOCK are put back.
  python3 tests/test_quick_editor.py [picture.png]      (lease macro-recorder; no real key, no click, no focus; about 10 s)"""
import json, os, subprocess, sys, time, urllib.error, urllib.request, uuid
D = os.path.expanduser("~/.mantra_macro"); Q = D + "/quick.json"; tag = uuid.uuid4().hex[:6]
NAME = "zz quick editor " + tag; FILE = f"{D}/macros/{NAME}.ahk"; OUT = f"/tmp/mr_quick_{tag}.txt"
bad = 0
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8829" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"})
    try: out = json.load(urllib.request.urlopen(r, timeout=8))
    except urllib.error.HTTPError as e: out = json.loads(e.read() or b"{}")
    if body is not None: time.sleep(0.3)
    return out
def ok(c, what):
    global bad
    bad += not c; print(("ok   " if c else "FAIL ") + what, flush=True)
def macro(*a): return subprocess.run(["macro", "quick", *a], capture_output=True, text=True, timeout=30)
def ran():
    if os.path.exists(OUT): os.remove(OUT)
    r = macro("run", KEY); end = time.time() + 3
    while time.time() < end and not os.path.exists(OUT): time.sleep(0.1)
    time.sleep(0.3)
    return len(open(OUT).read().split()) if os.path.exists(OUT) else f"nothing: {r.stdout}{r.stderr}"
def change(old, new):          # line 1 is "n := <digit>": the digit is taken out and another typed, as with the keys
    call("/ui/select", {"line": 2}); call("/ui/key", {"chars": "\x7f\x7f" + new + "\r"})
    return call("/ui/text")["text"]

s = call("/ui/quick")
if len(s.get("slots", [])) != 16: print(f"FAIL the app has no /ui/quick: {s}"); sys.exit(1)
ui = call("/ui"); t0 = call("/ui/text"); row = json.load(open(D + "/settings.json")).get("historyRow")
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
if call("/status").get("state") == "on": sys.exit("STOPPED: the input lock is held")
empty = [k["key"] for k in s["slots"] if k["empty"]]
if not empty: sys.exit("STOPPED: all 16 keys are his")
KEY = "7" if "7" in empty else empty[0]
none = next((k for k in empty if k != KEY), None)
text = lambda n: f'n := {n}\nLoop n {{\n    FileAppend "x`n", "{OUT}"\n}}\n'
if not ui["visible"]: call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.6)
try:
    open(FILE, "w").write(text(3)); macro("assign", KEY, NAME); call("/ui/lock", {"on": True})
    me = next(k for k in call("/ui/quick")["slots"] if k["key"] == KEY)
    ok(me["name"] == NAME and me["live"], f"the list names the macro on key {KEY}: {me}")
    if none: ok(call("/ui/quick-edit", {"key": none}).get("ok") is False and call("/ui")["shown_macro"] != NAME, f"the empty key {none} opens nothing")
    r = call("/ui/quick-edit", {"key": KEY}); t = call("/ui/text")
    ok(r.get("ok") and t["text"] == text(3) and not t["locked"], f"key {KEY}: its macro stands in the editor, unlocked")
    ok(ran() == 3, "the key runs it: 3 lines")
    ok(change(3, "5") == text(5), "the line changed in the editor")
    ok(call("/ui/quick-edit", {"key": KEY}).get("ok") is False, "with unsaved changes the door opens nothing over them")
    call("/ui/save", {}); ok(open(FILE).read() == text(5) and not call("/ui")["unsaved"], "saved in the macro's file")
    n = ran(); ok(n == 5, f"the key runs the changed line: {n} lines")
    if len(sys.argv) > 1: subprocess.run(["screencapture", "-x", "-o", "-l", str(call("/ui")["window_number"]), sys.argv[1]])
    os.remove(FILE)
    me = next(k for k in call("/ui/quick")["slots"] if k["key"] == KEY); ok(me["name"] == NAME and not me["live"], "gone from the list: the key has its own copy")
    call("/ui/quick-edit", {"key": KEY}); ok(call("/ui/text")["text"] == text(5), "the copy stands in the editor")
    ok(change(5, "2") == text(2) and json.load(open(Q))[KEY]["text"] == text(2), "the edit is in quick.json at once")
    ok(not call("/ui")["unsaved"] and not os.path.exists(FILE), "nothing to save, no macro made in the list")
    n = ran(); ok(n == 2, f"the key runs the changed copy: {n} lines")
finally:
    call("/ui/reset", {})
    if ui["shown_macro"]: call("/ui/load", {"macro": ui["shown_macro"]})
    elif row: call("/history/open", {"id": row})
    call("/ui/lock", {"on": t0.get("locked", False)}); call("/ui/reset", {})
    q = json.load(open(Q)) if os.path.exists(Q) else {}
    if q.get(KEY, {}).get("name") == NAME: del q[KEY]; open(Q + ".t", "w").write(json.dumps(q, indent=2)); os.replace(Q + ".t", Q); macro("list")
    for f in (FILE, OUT):
        if os.path.exists(f): os.remove(f)
    if not ui["visible"]: call("/ui/close", {})
now = {k["key"]: k["name"] for k in call("/ui/quick")["slots"]}
ok(now == {k["key"]: k["name"] for k in s["slots"]} and call("/ui")["shown_macro"] == ui["shown_macro"], "his keys and his player are as they were")
print("ALL OK" if not bad else f"{bad} FAILED"); sys.exit(bool(bad))
