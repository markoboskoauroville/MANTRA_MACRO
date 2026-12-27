#!/usr/bin/env python3
"""v67, the installed app: an edit is in its file 2 seconds after the last key, and at once when another macro opens; the lock stands in the
lower right, Delete and Search & replace are gone; the menu-bar item has one width, idle and while a macro runs. Two macros of the test, taken
away again; his player, his LOCK and every file of his are as before. No real key, no click, no focus. About 10 s.
  python3 tests/test_autosave.py [picture.png]      (lease macro-recorder)"""
import glob, hashlib, json, os, subprocess, sys, time, urllib.error, urllib.request, uuid
import Quartz, hands
D = os.path.expanduser("~/.mantra_macro"); tag = uuid.uuid4().hex[:6]; A, B = f"zz autosave {tag}", f"zz other {tag}"; bad = 0
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8829" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"})
    try: out = json.load(urllib.request.urlopen(r, timeout=8))
    except urllib.error.HTTPError as e: out = json.loads(e.read() or b"{}")
    if body is not None: time.sleep(0.3)
    return out
def ok(c, what):
    global bad
    bad += not c; print(("ok   " if c else "FAIL ") + what, flush=True)
def path(n): return f"{D}/macros/{n}.ahk"
def read(n): return open(path(n)).read()
def files(): return {f: hashlib.sha256(open(f, "rb").read()).hexdigest() for d in ("macros", "history", "recordings") for f in glob.glob(f"{D}/{d}/*") if os.path.isfile(f) and not hands.theirs(f)}
def bar():
    """the menu-bar items of the app, one a display: (y of the display, x, width)"""
    return sorted((int(b["Y"]), int(b["X"]), int(b["Width"])) for w in Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionOnScreenOnly, 0)
                  if w.get("kCGWindowLayer") == 25 and w.get("kCGWindowOwnerName", "").startswith("Macro Recorder") for b in [w["kCGWindowBounds"]])
ui = call("/ui")
if "save_state" not in ui: print("FAIL the app has no autosave"); sys.exit(1)
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
row = json.load(open(D + "/settings.json")).get("historyRow"); locked = call("/ui/text")["locked"]; before = files()
if not ui["visible"]: call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.8)
try:
    open(path(A), "w").write("Sleep 1500\n"); open(path(B), "w").write("Sleep 2\n")
    call("/ui/load", {"macro": A}); call("/ui/lock", {"on": False}); call("/ui/select", {"line": 2}); call("/ui/key", {"chars": "Sleep 20"})
    ok(read(A) == "Sleep 1500\n" and call("/ui")["save_state"] == "unsaved", "typed: unsaved")
    t = time.time()
    while read(A) != "Sleep 1500\nSleep 20" and time.time() - t < 5: time.sleep(0.05)
    ok(1.2 < time.time() - t < 2.6 and call("/ui")["save_state"] == "saved", f"in its file {time.time() - t + 0.3:.1f} s after the last key: saved")
    call("/ui/key", {"chars": "\rSleep 21"}); r = call("/ui/library-open", {"macro": B})
    ok(r.get("ok") and read(A).endswith("Sleep 21") and read(B) == "Sleep 2\n", "another macro opened at once: the edit is in its own file")
    r = call("/ui")["row"]; low = [r.get(k) for k in ("find", "replace-with", "replace-all", "lock")]
    ok(all(low) and len({c["mid"] for c in low}) == 1 and "delete" not in r and "replace" not in r, "the lock beside Find and Replace on one middle line, Delete and Search & replace gone")
    if len(sys.argv) > 1: subprocess.run(["screencapture", "-x", "-o", "-l", str(call("/ui")["window_number"]), sys.argv[1]])
    idle = bar(); call("/ui/library-open", {"macro": A}); call("/ui/play", {}); seen = set()
    for _ in range(12): seen.add(tuple(bar())); time.sleep(0.1)
    ok(call("/status")["text"] != "" or len(seen) == 1, "a macro ran"); ok(seen == {tuple(idle)} and len({w for _, _, w in idle}) == 1, f"the menu-bar item stands still: idle {idle}, running {sorted(seen)}")
    time.sleep(0.8)
finally:
    call("/ui/reset", {})
    if ui["shown_macro"]: call("/ui/load", {"macro": ui["shown_macro"]})
    elif row: call("/history/open", {"id": row})
    call("/ui/lock", {"on": locked})
    for n in (A, B):
        if os.path.exists(path(n)): os.remove(path(n))
    if not ui["visible"]: call("/ui/close", {})
s = json.load(open(D + "/settings.json")).get("slots", {})
if any(v in (A, B) for v in s.values()): print("NOTE  a slot holds a test macro:", s)
ok(files() == before, f"his {len(before)} files are byte for byte the same"); ok(call("/ui")["shown_macro"] == ui["shown_macro"], "his macro is in the player")
print("ALL OK" if not bad else f"{bad} FAILED"); sys.exit(bool(bad))
