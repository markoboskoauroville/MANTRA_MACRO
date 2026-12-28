#!/usr/bin/env python3
"""v63, the installed app: every recording is a row in the HISTORY by itself. Records three F19 key presses (a tap of this test takes
them out again, no app gets them), does NOT save (v72: it is a macro at once), quits and starts the app, then: the row with its lines, an edit in the same row,
rename, run, save as a macro, delete (gone from disk). The macro shown and the last recording are put back. About 20 s.
  python3 tests/test_history.py        (lease macro-recorder; nobody at the keyboard for some seconds)"""
import ctypes, json, os, subprocess, sys, threading, time, urllib.error, urllib.request, uuid
D = os.path.expanduser("~/.mantra_macro"); APP = "/Applications/Macro Recorder (Mantra).app"; MARK = 0x7E570063; F19 = 80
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
def until(f, s=15):
    end = time.time() + s
    while time.time() < end:
        try:
            if f(): return True
        except OSError: pass
        time.sleep(0.2)
    return False
def rows(): return {r["id"]: r for r in call("/history").get("rows", [])}
def pid(): return subprocess.run(["pgrep", "-x", "MacroRecorder"], capture_output=True, text=True).stdout.strip()

if call("/history").get("ok") is not True: print("FAIL  the app has no /history"); sys.exit(1)
ui = call("/ui"); was = ui["visible"]
if ui["unsaved"] or ui.get("recording") or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
import hands; hands.hold("history")          # no other session's guard between two keys
if ctypes.CDLL("/System/Library/Frameworks/Carbon.framework/Carbon").IsSecureEventInputEnabled(): sys.exit("STOPPED: a password field is open")
import Quartz as Q
ready, seen = threading.Event(), []
def tail():
    def cb(_, kind, e, __):
        if Q.CGEventGetIntegerValueField(e, Q.kCGEventSourceUserData) != MARK: return e
        seen.append(kind); return None
    t = Q.CGEventTapCreate(Q.kCGSessionEventTap, Q.kCGTailAppendEventTap, Q.kCGEventTapOptionDefault, Q.CGEventMaskBit(Q.kCGEventKeyDown) | Q.CGEventMaskBit(Q.kCGEventKeyUp), cb, None)
    if t:
        Q.CFRunLoopAddSource(Q.CFRunLoopGetCurrent(), Q.CFMachPortCreateRunLoopSource(None, t, 0), Q.kCFRunLoopCommonModes); ready.set(); Q.CFRunLoopRun()
threading.Thread(target=tail, daemon=True).start()
if not ready.wait(5): sys.exit("STOPPED: no event tap for this test")
if not until(lambda: Q.CGEventSourceSecondsSinceLastEventType(0, Q.kCGAnyInputEventType) > 4, 120): sys.exit("STOPPED: he is at the Mac")

keep = {f: open(f, "rb").read() if os.path.exists(f) else None for f in (D + "/last.ahk", D + "/last.json")}
his = hands.keep()
before, raws = rows(), set(os.listdir(D + "/recordings")); row = None; now = {}; tag = uuid.uuid4().hex[:6]; NAME = "zz history " + tag; out = f"/tmp/mr_history_{tag}.txt"
try:
    r = call("/ui/record", {"on": True}); ok(r.get("recording") is True, f"recording: {r}")
    time.sleep(1.1)
    for _ in range(3):
        for down in (True, False):
            e = Q.CGEventCreateKeyboardEvent(None, F19, down); Q.CGEventSetIntegerValueField(e, Q.kCGEventSourceUserData, MARK)
            Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(0.05)
        time.sleep(0.7)
    row = call("/ui/record", {"on": False}).get("history_row")
    f = f"{D}/history/{row}.json"
    ok(bool(row) and row not in before and os.path.exists(f), f"at Stop the row is on disk: {row}")
    old = pid(); subprocess.run(["osascript", "-e", 'quit app id "community.auroville.macrorecorder"'], capture_output=True)
    ok(until(lambda: pid() != old, 10), "the app quit without a save")
    until(lambda: not pid(), 5); time.sleep(0.5)
    if not pid(): subprocess.run(["open", "-g", "-a", APP, "--args", "--login"])
    ok(until(lambda: call("/history").get("ok")), f"started again, pid {old} -> {pid()}"); time.sleep(1)
    now = rows(); mine = now.get(row, {})
    ok(set(now) - set(before) == {row}, f"one new row, the other {len(before)} are there")
    ok(next(iter(now)) == row and mine["seconds"] > 2 and mine["lines"] >= 3 and mine["macro"].startswith("Untitled Macro "), f"first in the list, {mine.get('seconds', 0):.1f} s, {mine.get('lines')} lines, {mine.get('macro')}")
    text = call("/history/text", {"id": row})["text"]; ok(text.count("F19") >= 1, "its text has the recorded keys")
    call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.8)
    call("/ui/tab", {"tab": "library"}); ok(call("/ui")["tab"] == "library", "the tab LIBRARY")
    call("/ui/tab", {"tab": "macro"}); call("/history/open", {"id": row}); time.sleep(0.4)
    ok(call("/ui/text")["text"] == text, "Open: its text stands in the editor")
    locked = call("/ui/text")["locked"]; call("/ui/lock", {"on": False})
    call("/ui/select", {"line": 1}); call("/ui/key", {"chars": "; edited\r"}); call("/ui/lock", {"on": locked}); call("/ui/save", {})
    t = call("/history/text", {"id": row})["text"]
    ok("; edited" in t and "; edited" in open(f).read() and len(rows()) == len(now) and not call("/ui")["unsaved"], "an edit is in the same row on disk, no second row, nothing to save")
    call("/ui/name", {"name": NAME}); ok(json.load(open(f))["name"] == NAME and os.path.exists(f"{D}/macros/{NAME}.ahk"), "a name typed: the row and the macro have it")
    # the run is counted by a line the row's own text writes
    call("/ui/select", {"line": 1}); call("/ui/lock", {"on": False}); call("/ui/key", {"chars": f'FileAppend "ran", "{out}"\rExitApp\r'}); call("/ui/lock", {"on": locked})
    r = call("/history/run", {"id": row}); ok(r.get("ok") and until(lambda: os.path.exists(out) and open(out).read().split() == ["ran"], 5), f"run from the History, once: {r}")
    ok(rows()[row]["macro"] == NAME, "one macro of the Library")
    call("/history/delete", {"id": row})
    ok(row not in rows() and not os.path.exists(f) and set(os.listdir(D + "/recordings")) == raws, "deleted: the row and its raw events are gone from disk")
    ok(os.path.exists(f"{D}/macros/{NAME}.ahk"), "the saved macro stays")
    ok(call("/history/delete-all", {}).get("ok") is False and set(rows()) == set(before), "delete-all without confirm deletes nothing; his rows are all there")
finally:
    if call("/ui")["recording"]: row = call("/ui/record", {"on": False}).get("history_row") or row
    if row and row in rows(): call("/history/delete", {"id": row})
    left = hands.put_back(his); ok(not left, f"his player and KEYPAD are as before, an empty player too {left or his}")
    if row and row in now and now[row]["macro"].startswith("Untitled Macro ") and os.path.exists(f"{D}/macros/{now[row]['macro']}.ahk"): os.remove(f"{D}/macros/{now[row]['macro']}.ahk")
    m = f"{D}/macros/{NAME}.ahk"
    s = json.load(open(D + "/settings.json")); 
    if NAME in s.get("slots", {}).values(): print("NOTE  slot of the test macro: " + str([k for k, v in s["slots"].items() if v == NAME]))
    for x in (m, out):
        if os.path.exists(x): os.remove(x)
    for x, b in keep.items():
        if b is not None: open(x, "wb").write(b)
    call("/ui/reset", {})
    if not was: call("/ui/close", {})
print("ALL OK" if not bad else f"{bad} FAILED"); sys.exit(bool(bad))
