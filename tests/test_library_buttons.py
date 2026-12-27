#!/usr/bin/env python3
"""v68, the installed app: the four buttons of a LIBRARY row over the door /ui/library, and real key presses (ctrl alt F19) while Hotkey waits.
Three macros of the test, taken away again with their rows and trash; his player, keys and files are compared. About 15 s.
  python3 tests/test_library_buttons.py [picture.png]      (lease macro-recorder)"""
import ctypes, glob, hashlib, json, os, subprocess, sys, time, urllib.error, urllib.request, uuid
import Quartz as Q, hands
D = os.path.expanduser("~/.mantra_macro"); tag = uuid.uuid4().hex[:6]; A, B, C = (f"zz {x} {tag}" for x in ("one", "two", "three with a longer name"))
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
def settings(k): return json.load(open(D + "/settings.json")).get(k)
def row(n): return next((r for r in call("/ui/library")["rows"] if r["name"] == n), None)
def do(what, n, **k): return call("/ui/library/" + what, {"name": n, **k})
def until(f, s=4):
    end = time.time() + s
    while time.time() < end:
        if f(): return True
        time.sleep(0.1)
    return bool(f())
def press(code, flags=0):          # a real key as far as the app can tell; it is only pressed while the app takes it
    for down in (True, False):
        e = Q.CGEventCreateKeyboardEvent(None, code, down); Q.CGEventSetFlags(e, flags); Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(0.03)
    time.sleep(0.4)
F19, F18, ESC, CA = 80, 79, 53, Q.kCGEventFlagMaskControl | Q.kCGEventFlagMaskAlternate | Q.kCGEventFlagMaskSecondaryFn
def waiting(n): return until(lambda: call("/keyremap").get("learning") and row(n)["waiting"], 2)
ui = call("/ui")
if "rows" not in call("/ui/library"): print("FAIL the app has no Library buttons"); sys.exit(1)
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
hands.hold("library buttons")          # no other session's guard between two keys
if ctypes.CDLL("/System/Library/Frameworks/Carbon.framework/Carbon").IsSecureEventInputEnabled(): sys.exit("STOPPED: a password field is open")
hrow, locked, before = settings("historyRow"), call("/ui/text")["locked"], files()
keep = {k: settings(k) for k in ("triggers", "slots", "autorun", "keys")}
if not ui["visible"]: call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.8)
try:
    for n, t in ((A, "Sleep 6000\n"), (B, "Sleep 2\n"), (C, "Sleep 3\n")): open(path(n), "w").write(t)
    call("/ui/lock", {"on": False}); call("/ui/tab", {"tab": "library"}); time.sleep(0.5)
    ok({A, B, C} <= {r["name"] for r in call("/ui/library")["rows"]} and call("/ui")["tab"] == "library", "the three are in the Library")
    names = [r["name"] for r in call("/ui/library")["rows"]]; R = call("/ui")["row"]
    drawn = [n for n in names if f"library-open:{n}" in R]
    cols = {tuple((R[f"library-{k}:{n}"]["x"], R[f"library-{k}:{n}"]["w"]) for k in ("open", "run", "hotkey", "delete")) for n in drawn}
    mids = all(len({R[f"library-{k}:{n}"]["mid"] for k in ("open", "run", "hotkey", "delete")}) == 1 for n in drawn)
    ok(len(drawn) >= 5 and len(cols) == 1 and mids, f"{len(drawn)} rows on the screen, the buttons in the same place in each: {cols}")
    # Hotkey
    do("hotkey", A); w = waiting(A)
    if w: press(F19, CA)
    r = row(A); ok(w and (r["key"], sorted(r["mods"]), r["key_on"], r["waiting"]) == ("f19", ["alt", "ctrl"], True, False), f"Hotkey waits, the key pressed is taken: {r['label']}")
    ok((settings("triggers").get(A) or {}).get("key") == "f19", "in the one store, settings.json")
    do("hotkey", B); w = waiting(B)
    if w: press(F19, CA)
    note = call("/ui/library")["note"]; ok(w and row(B)["key"] == "" and A in note, f"taken by another macro: refused with its name: {note}")
    do("hotkey", A); w = waiting(A)
    if w: press(ESC)
    ok(w and row(A)["key"] == "f19" and not row(A)["waiting"], "Esc keeps the old key")
    do("hotkey", B); w = waiting(B)
    if w: press(F18, Q.kCGEventFlagMaskSecondaryFn)
    ok(w and row(B)["key"] == "f18" and row(B)["mods"] == [], f"a key alone: {row(B)['label']}")
    if row(A)["key"] == "f19": press(F19, CA); ok(until(lambda: row(A)["running"], 2), "the key runs its macro"); do("run", A); ok(until(lambda: not row(A)["running"]), "Stop stops it")
    do("hotkey", B); w = waiting(B); do("hotkey", B); ok(w and row(B)["key"] == "" and not row(B)["waiting"], "a second click clears it")
    # Run, Stop
    r = do("run", A); ok(r.get("running") and call("/ui")["tab"] == "library", "Run: it runs, the Library stays")
    if len(sys.argv) > 1: time.sleep(0.4); subprocess.run(["screencapture", "-x", "-o", "-l", str(call("/ui")["window_number"]), sys.argv[1]])
    do("run", A); ok(until(lambda: not row(A)["running"]), "Stop")
    # Open
    do("open", B); u = call("/ui"); ok(u["tab"] == "macro" and u["shown_macro"] == B and call("/ui/text")["text"] == "Sleep 2\n", "Open: in the editor")
    # Delete
    r = do("delete", C); ok(not r["ok"] and os.path.exists(path(C)), "Delete asks first")
    ok(do("delete", C, confirm=True)["ok"] and not os.path.exists(path(C)) and os.path.exists(f"{D}/trash/{C}.ahk"), "Delete: its file is in the trash folder")
    h = next((r for r in call("/history")["rows"] if r["name"] == C), None)
    ok(bool(h) and call("/history/save", {"id": h["id"]})["ok"] and open(path(C)).read() == "Sleep 3\n", "it stands in the recorded list and Save to Library brings it back")
finally:
    if row(A) and row(A)["waiting"]: press(ESC)
    for n in (A, B, C):
        if row(n): do("delete", n, confirm=True)
    for r in call("/history")["rows"]:
        if r["name"] in (A, B, C): call("/history/delete", {"id": r["id"]})
    for f in glob.glob(f"{D}/trash/zz * {tag}*") + glob.glob(f"{D}/trash/zz three*{tag}*"):
        if os.path.isfile(f): os.remove(f)
    call("/ui/reset", {})
    if ui["shown_macro"]: call("/ui/load", {"macro": ui["shown_macro"]})
    elif hrow: call("/history/open", {"id": hrow})
    call("/ui/lock", {"on": locked}); call("/ui/tab", {"tab": ui["tab"]})
    if not ui["visible"]: call("/ui/close", {})
ok(files() == before, f"his {len(before)} macros, recordings and rows are byte for byte the same")
now = {k: settings(k) for k in keep}; ok(now == keep, "his keys, slots and AUTO-RUN are the same" + ("" if now == keep else ": " + ", ".join(k for k in keep if now[k] != keep[k])))
ok(call("/ui")["shown_macro"] == ui["shown_macro"], "his macro is in the player")
print("ALL OK" if not bad else f"{bad} FAILED"); sys.exit(bool(bad))
