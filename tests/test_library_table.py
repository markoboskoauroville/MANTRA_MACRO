#!/usr/bin/env python3
"""v72, the installed app: a recording is in the LIBRARY the moment it stops, with no Save; the Library is a table sorted by a click on NAME,
DATE CREATED or HOTKEY, and the sorting is kept over a restart. Records three F19 presses (a tap of this test takes them out again, no app
gets them). His sorting, macro, keys, KEYPAD, window and files are put back and compared.  (lease macro-recorder; hands off for some seconds)
  python3 tests/test_library_table.py [picture.png]      about 25 s"""
import ctypes, glob, hashlib, json, os, subprocess, sys, threading, time, uuid
import test_v60 as T
from test_v60 import call, check, until, D
import Quartz as Q, hands
MARK, F19 = 0x7E570072, 80; tag = uuid.uuid4().hex[:6]; OLD = f"zz AAA table {tag}"; KEEP = ("shown_macro", "keypad_alone", "keypad_keys", "speed", "frame", "visible")
def files(): return {f: hashlib.sha256(open(f, "rb").read()).hexdigest() for d in ("macros", "history", "recordings") for f in glob.glob(f"{D}/{d}/*") if os.path.isfile(f) and not hands.theirs(f)}
def births(): return {f: os.stat(f).st_birthtime for f in glob.glob(D + "/macros/*") if not hands.theirs(f)}
def saved(): return subprocess.run(["defaults", "read", "community.auroville.macrorecorder", "NSWindow Frame MacroRecorderWindow"], capture_output=True, text=True).stdout.strip()
def settings(): return json.load(open(D + "/settings.json"))
def lib(q=""): return call("/ui/library" + q)
def names(q=""): return [r["name"] for r in lib(q)["rows"]]
def pid(): return subprocess.run(["pgrep", "-x", "MacroRecorder"], capture_output=True, text=True).stdout.split()
def up():
    try: return call("/ui").get("ok")
    except Exception: return False
if "sort" not in lib(): check(False, "the Library is no table with sorting"); sys.exit(1)
ui = call("/ui"); sort = lib()
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
hands.hold("library table")          # no other session's guard between two keys
if ctypes.CDLL("/System/Library/Frameworks/Carbon.framework/Carbon").IsSecureEventInputEnabled(): sys.exit("STOPPED: a password field is open")
ready = threading.Event()
def tail():
    def cb(_, kind, e, __): return None if Q.CGEventGetIntegerValueField(e, Q.kCGEventSourceUserData) == MARK else e
    t = Q.CGEventTapCreate(Q.kCGSessionEventTap, Q.kCGTailAppendEventTap, Q.kCGEventTapOptionDefault, Q.CGEventMaskBit(Q.kCGEventKeyDown) | Q.CGEventMaskBit(Q.kCGEventKeyUp), cb, None)
    if t: Q.CFRunLoopAddSource(Q.CFRunLoopGetCurrent(), Q.CFMachPortCreateRunLoopSource(None, t, 0), Q.kCFRunLoopCommonModes); ready.set(); Q.CFRunLoopRun()
threading.Thread(target=tail, daemon=True).start()
if not ready.wait(5): sys.exit("STOPPED: no event tap for this test")
if not until(lambda: Q.CGEventSourceSecondsSinceLastEventType(0, Q.kCGAnyInputEventType) > 4, 120): sys.exit("STOPPED: he is at the Mac")
before, born, his, place = files(), births(), settings(), saved(); last = {f: open(f, "rb").read() for f in (D + "/last.ahk", D + "/last.json") if os.path.exists(f)}
new = row = None; was = hands.keep()
if not ui["visible"]: KEEP = tuple(k for k in KEEP if k != "frame")          # a hidden window has no frame of its own after the restart: the saved place is compared
if not ui["visible"]: call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.8)
try:
    had = set(names()); call("/ui/record", {"on": True}); time.sleep(1.1)
    for _ in range(3):
        for down in (True, False):
            e = Q.CGEventCreateKeyboardEvent(None, F19, down); Q.CGEventSetIntegerValueField(e, Q.kCGEventSourceUserData, MARK); Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(0.05)
        time.sleep(0.4)
    r = call("/ui/record", {"on": False}); row = r.get("history_row"); more = set(names()) - had; new = next(iter(more), None)
    check(len(more) == 1 and new.startswith("Untitled Macro ") and "F19" in open(f"{D}/macros/{new}.ahk").read(), f"at Stop it is in the Library, on disk, no Save: {more}")
    check(call("/ui")["shown_macro"] == new, "and it is the open macro")
    open(f"{D}/macros/{OLD}.ahk", "w").write("Sleep 1\n"); subprocess.run(["touch", "-t", "202001020304", f"{D}/macros/{OLD}.ahk"])          # touch to the past moves the birth time too
    call("/ui/tab", {"tab": "library"}); time.sleep(0.6)
    check(next(r for r in lib()["rows"] if r["name"] == OLD)["created"] == "02.01.2020 03:04", "a date as 02.01.2020 03:04")
    asc, desc = names("?sort=created&order=asc"), names("?sort=created&order=desc")
    when = {r["name"]: r["created_at"] for r in lib()["rows"]}
    check(asc[0] == OLD and desc[0] == new and [when[n] for n in asc] == sorted(when.values()) and [when[n] for n in desc] == sorted(when.values(), reverse=True), f"by date both ways: {asc[0]} ... {asc[-1]}")
    a, d = names("?sort=name&order=asc"), names("?sort=name&order=desc"); check(a == d[::-1] and set(a) == set(asc) and a.index("CZ") < a.index("GEM1"), f"by name both ways: {a[0]} ... {a[-1]}")
    check((lib()["sort"], lib()["order"]) == (sort["sort"], sort["order"]), "asking for an order does not change his")
    call("/ui/library/sort", {"by": "name"}); one = lib(); call("/ui/library/sort", {"by": "name"}); two = lib()
    if one["sort"] == two["sort"] == "name": check(one["order"] != two["order"] and [r["name"] for r in one["rows"]] == [r["name"] for r in two["rows"]][::-1], "a second click on the header turns it")
    else: check(False, "a click on NAME sorts by it")
    for by in ("hotkey", "created"): call("/ui/library/sort", {"by": by}); check(lib()["sort"] == by, f"a click on {by}")
    time.sleep(0.4); R = call("/ui")["row"]; shown = [n for n in names() if f"library-created:{n}" in R]
    check(len(shown) > 4 and all({R[f"library-{c}:{n}"]["x"] for n in shown} == {R[f"library-head-{c}"]["x"]} for c in ("name", "created", "hotkey")), f"each header stands on its column, {len(shown)} rows")
    check(all(len({R[f"library-{c}:{n}"]["mid"] for c in ("created", "open", "run", "hotkey", "delete")}) == 1 for n in shown), "one middle line in every row")
    if len(sys.argv) > 1:
        call("/ui/library/delete", {"name": OLD, "confirm": True}); time.sleep(0.5)
        subprocess.run(["screencapture", "-x", "-o", "-l", str(call("/ui")["window_number"]), sys.argv[1]])
    call("/ui/library/sort", {"by": "name"}); want = lib(); old = pid()
    subprocess.run(["osascript", "-e", 'quit app id "community.auroville.macrorecorder"'], capture_output=True); until(lambda: not pid(), 10)
    until(lambda: subprocess.run(["open", "-g", "-a", T.APP, "--args", "--login"], capture_output=True).returncode == 0 or time.sleep(0.5), 15); until(up, 20)
    now = lib(); check(pid() not in (old, []) and (now["sort"], now["order"]) == (want["sort"], want["order"]) and [r["name"] for r in now["rows"]] == [r["name"] for r in want["rows"]], f"kept over a restart: {now['sort']} {now['order']}; nothing doubled")
finally:
    if call("/ui")["recording"]: row = call("/ui/record", {"on": False}).get("history_row") or row
    if ui["visible"]: call("/ui/open", {"focus": False, "display": "saved"}); time.sleep(0.8)
    if lib()["sort"] != sort["sort"]: call("/ui/library/sort", {"by": sort["sort"]})
    if lib()["order"] != sort["order"]: call("/ui/library/sort", {"by": sort["sort"]})
    for n in (new, OLD):
        if n and n in names(): call("/ui/library/delete", {"name": n, "confirm": True})
    call("/ui/reset", {})
    call("/ui/tab", {"tab": ui["tab"]})
    for r in call("/history")["rows"]:
        if r["id"] == row or r["name"] == OLD: call("/history/delete", {"id": r["id"]})
    for f in [f"{D}/trash/{n}.ahk" for n in (new, OLD) if n]:
        if os.path.exists(f): os.remove(f)
    left = hands.put_back(was); check(not left, f"his player and KEYPAD are as before, an empty player too {left or was}")
    for f, b in last.items(): open(f, "wb").write(b)
    if not ui["visible"]: call("/ui/close", {})
time.sleep(0.5); u, s = call("/ui"), settings(); after = files()
check(after == before, f"his {len(before)} macros, rows and recordings are byte for byte the same" + "".join("\n      " + f for f in set(before) ^ set(after)))
check(births() == born, "and their dates")
check(s == his, "his settings (keys, slots, KEYPAD, AUTO-RUN, sorting) are the same: " + ", ".join(k for k in set(s) | set(his) if s.get(k) != his.get(k)))
check(saved() == place, f"the saved place of his window is the same: {saved()}")
check(all(u[k] == ui[k] for k in KEEP), f"his macro {u['shown_macro']!r}, speed and window {u['frame']} are as before" + "".join(f"; {k} {ui[k]!r} -> {u[k]!r}" for k in KEEP if u[k] != ui[k]))
print("ALL OK" if not T.bad else f"{T.bad} FAILED"); sys.exit(1 if T.bad else 0)
