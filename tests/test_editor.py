#!/usr/bin/env python3
"""v61, on the INSTALLED app, over 127.0.0.1:8829/ui: a wrong line gets '!', Tab corrects it, the macro runs; locked, a key
changes nothing; the Sleep dialog with and without 'Change all sleeps'. No real key, no click, no focus taken. It works on its
own macro file (removed after) and refuses to start while the window holds unsaved changes. About 5 s."""
import json, os, sys, time, urllib.request
NAME = "zz editor test"
FILE = os.path.expanduser(f"~/.mantra_macro/macros/{NAME}.ahk")
OUT = f"/tmp/macro_editor_test_{os.getpid()}.txt"
bad = 0
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8829" + path, None if body is None else json.dumps(body).encode(),
                               {"Content-Type": "application/json"}, method="GET" if body is None else "POST")
    out = json.load(urllib.request.urlopen(r, timeout=5))
    if body is not None: time.sleep(0.25)
    return out
def ok(c, what):
    global bad
    bad += not c
    print(("ok   " if c else "FAIL ") + what)
def text(): return call("/ui/text")
was = call("/ui")["visible"]
if not was: call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.6)
t0 = text()
if t0["dirty"]: sys.exit("STOPPED: the window holds unsaved changes, they are his")
assert not os.path.exists(FILE), FILE + " exists"
M = f'Sleep 40 ; one\nSlep 50\nFileAppend "ran", "{OUT}"\nSleep 60\n'
try:
    open(FILE, "w").write(M)
    call("/ui/lock", {"on": False}); call("/ui/preview", {"macro": NAME})
    t = text(); ok(t["text"] == M and t["numbers"][:4] == ["1", "!2", "3", "4"], f"'!' stands at line 2: {t['numbers']}")
    call("/ui/select", {"line": 2}); call("/ui/key", {"chars": "\t"})
    t = text(); good = M.replace("Slep", "Sleep")
    ok(t["text"] == good and not t["problems"], "Tab wrote: " + t["text"].split("\n")[1])
    call("/ui/play", {})
    for _ in range(30):
        if os.path.exists(OUT): break
        time.sleep(0.1)
    ok(os.path.exists(OUT) and open(OUT).read().strip() == "ran", "the corrected macro ran")
    call("/ui/lock", {"on": True}); call("/ui/key", {"chars": "x\t\r"})
    t = text(); ok(t["locked"] and t["text"] == good, "locked: typed keys change nothing")
    call("/ui/lock", {"on": False}); call("/ui/key", {"chars": "x"})
    ok(text()["text"] != good, "unlocked: a typed key writes"); call("/ui/undo", {})
    call("/ui/preview", {"macro": NAME}); call("/ui/select", {"line": 2}); call("/ui/key", {"chars": "\t"})
    call("/ui/double-click", {"line": 1}); ok(text()["dialog"], "a double click on a sleep opens its dialog")
    call("/ui/sleep", {"ms": "77"}); ok(text()["text"] == good.replace("Sleep 40", "Sleep 77"), "without the tick one sleep changed")
    call("/ui/undo", {}); call("/ui/double-click", {"line": 1}); call("/ui/sleep", {"ms": "77", "all": True})
    want = good.replace("Sleep 40", "Sleep 77").replace("Sleep 50", "Sleep 77").replace("Sleep 60", "Sleep 77")
    ok(text()["text"] == want, "with the tick all three sleeps changed, no other line")
    call("/ui/undo", {}); ok(text()["text"] == good, "one undo step brings them back")
finally:
    call("/ui/lock", {"on": t0["locked"]}); call("/ui/reset", {})
    if not was: call("/ui/close", {})
    for f in (FILE, OUT):
        if os.path.exists(f): os.remove(f)
print("ALL OK" if not bad else f"{bad} FAILED"); sys.exit(bool(bad))
