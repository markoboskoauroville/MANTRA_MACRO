#!/usr/bin/env python3
"""v66, the installed app: LIBRARY, the name box, New macro, over the door /ui (no key, no click, no focus). Two macros of the test, taken
away again; his player is put back; every macro and recording he has is compared byte for byte. About 8 s.
  python3 tests/test_library.py [picture prefix]      (lease macro-recorder)"""
import glob, hashlib, json, os, subprocess, sys, time, urllib.error, urllib.request, uuid
import hands
D = os.path.expanduser("~/.mantra_macro"); tag = uuid.uuid4().hex[:6]; A, B = f"zz library {tag}", f"zz renamed {tag}"
bad = 0
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8829" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"})
    try: out = json.load(urllib.request.urlopen(r, timeout=8))
    except urllib.error.HTTPError as e: out = json.loads(e.read() or b"{}")
    if body is not None: time.sleep(0.4)
    return out
def ok(c, what):
    global bad
    bad += not c; print(("ok   " if c else "FAIL ") + what, flush=True)
def files(): return {f: hashlib.sha256(open(f, "rb").read()).hexdigest() for d in ("macros", "history", "recordings") for f in glob.glob(f"{D}/{d}/*") if os.path.isfile(f) and not hands.theirs(f)}
def path(n): return f"{D}/macros/{n}.ahk"
def shot(end):
    if len(sys.argv) > 1: subprocess.run(["screencapture", "-x", "-o", "-l", str(call("/ui")["window_number"]), sys.argv[1] + end])
ui = call("/ui")
if "name_box" not in ui: print("FAIL the app has no name box"); sys.exit(1)
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
row = json.load(open(D + "/settings.json")).get("historyRow"); locked = call("/ui/text")["locked"]; before = files()
slots = json.load(open(D + "/settings.json")).get("slots")
if not ui["visible"]: call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.8)
try:
    call("/ui/lock", {"on": False})
    r = call("/ui/new", {}); u = call("/ui")
    ok(r.get("ok") and u["name_box"] == "" and u["name"].startswith("Untitled Macro ") and not u["unsaved"], f"New macro: an empty box, {u['name']}")
    call("/ui/key", {"chars": "Sleep 11"}); call("/ui/name", {"name": A})
    ok(os.path.exists(path(A)) and open(path(A)).read() == "Sleep 11" and not call("/ui")["unsaved"], "its name puts it into the Library, on disk")
    call("/ui/name", {"name": B}); ok(os.path.exists(path(B)) and not os.path.exists(path(A)) and call("/ui")["shown_macro"] == B, "another name renames it")
    other = next(iter(sorted(n[:-4] for n in os.listdir(D + "/macros") if n.endswith(".ahk") and not n.startswith("zz "))), None)
    if other: call("/ui/name", {"name": other}); ok(call("/ui")["shown_macro"] == B and files().get(path(other)) == before[path(other)], "the name of one of his macros is refused")
    call("/ui/tab", {"tab": "library"}); time.sleep(0.4); ok(call("/ui")["tab"] == "library", "the tab LIBRARY"); shot(".library.png")
    call("/ui/new", {}); call("/ui/tab", {"tab": "library"}); call("/ui/library-open", {"macro": B}); u = call("/ui")
    ok(u["tab"] == "macro" and u["name_box"] == B and call("/ui/text")["text"] == "Sleep 11", "a click there opens it in MACRO")
    top = [u["row"][k] for k in ("name", "play", "speed", "record", "stop", "new")]
    ok(len({c["mid"] for c in top}) == 1 and all(abs(b["x"] - a["x"] - a["w"] - 8) < 0.6 for a, b in zip(top, top[1:])), "name, Play, Record, Stop, New macro: one middle line, gaps of 8"); shot(".macro.png")
finally:
    call("/ui/reset", {})
    if ui["shown_macro"]: call("/ui/load", {"macro": ui["shown_macro"]})
    elif row: call("/history/open", {"id": row})
    call("/ui/lock", {"on": locked})
    for n in (A, B):
        if os.path.exists(path(n)): os.remove(path(n))
    if not ui["visible"]: call("/ui/close", {})
s = json.load(open(D + "/settings.json")).get("slots", {})
if s != slots: print("NOTE  slots changed:", {k: v for k, v in s.items() if v.startswith("zz ")})
ok(files() == before, f"his {len(before)} macros, recordings and rows are byte for byte the same"); ok(call("/ui")["shown_macro"] == ui["shown_macro"], "his macro is in the player")
print("ALL OK" if not bad else f"{bad} FAILED"); sys.exit(bool(bad))
