#!/usr/bin/env python3
"""v76, the installed app: a macro's hotkey starts it at EVERY press, with no extra key-up. The input lock comes on between the down and the up
of the key that started the run; until v75 it swallowed that up, macOS held the key for pressed and gave the next press to nobody.
Posted keys (ctrl alt F19); the macro only asks for the lock (BlockInput On, Sleep): no click, no letter, no window. His player is put back.
  python3 tests/test_hotkey_twice.py [presses, 6]      (lease macro-recorder; takes the lease keyboard itself; about 6 s a press, no sound)"""
import json, os, sys, time, uuid
import Quartz as Q, hands
from test_v60 import call, check, until, D
import test_v60 as T
N = f"zz twice {uuid.uuid4().hex[:6]}"; F = f"{D}/macros/{N}.ahk"; presses = int(sys.argv[1]) if len(sys.argv) > 1 else 6
CTRL, ALT, FN = Q.kCGEventFlagMaskControl, Q.kCGEventFlagMaskAlternate, Q.kCGEventFlagMaskSecondaryFn
def post(code, down, flags, kind=None):
    e = Q.CGEventCreateKeyboardEvent(None, code, down)
    if kind: Q.CGEventSetType(e, kind)
    Q.CGEventSetFlags(e, flags); Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(0.03)
def stuck(): return Q.CGEventSourceKeyState(Q.kCGEventSourceStateCombinedSessionState, 80)
def mods(): return Q.CGEventSourceFlagsState(Q.kCGEventSourceStateCombinedSessionState) & (CTRL | ALT)
def press(hand, held=0.15):
    """hand: the modifiers go down and up as events of their own, as from a keyboard. Returns the lock as it stood when the key came up."""
    ch = Q.kCGEventFlagsChanged
    if hand: post(59, True, CTRL, ch); post(58, True, CTRL | ALT, ch)
    post(80, True, CTRL | ALT | FN); time.sleep(held); lock = call("/status").get("lock"); post(80, False, CTRL | ALT | FN)
    if hand: post(58, False, CTRL, ch); post(59, False, 0, ch)
    return lock
def rows(event): return [r for r in map(json.loads, open(D + "/run_log.jsonl", encoding="utf-8")) if r.get("event") == event and r.get("name") == N]
def triggers(): return json.load(open(D + "/settings.json", encoding="utf-8")).get("triggers")
ui = call("/ui")
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
idle = Q.CGEventSourceSecondsSinceLastEventType(Q.kCGEventSourceStateHIDSystemState, Q.kCGAnyInputEventType)
print(f"version {ui['version']}, idle {idle:.0f} s")
if idle < 60 and "--force" not in sys.argv: sys.exit("STOPPED: he is at the Mac")
hands.hold("hotkey twice"); was, keys = hands.player(), triggers(); print("his player:", was)
try:
    open(F, "w").write(f"BlockInput On\nSleep {int(800 * (ui['speed'] or 1))}\n")          # the playback speed divides a Sleep
    call("/ui/library/hotkey", {"name": N}); time.sleep(0.5); press(False); time.sleep(0.8)
    if (triggers().get(N) or {}).get("key") != "f19": check(False, "ctrl alt F19 was not taken as the hotkey"); raise SystemExit(1)
    good = 0
    for i in range(presses):
        hand = i % 2 == 1; n, m = len(rows("run_start")), len(rows("run_end")); lock = press(hand)
        ran = until(lambda: len(rows("run_start")) > n, 2); after = stuck()
        if ran: until(lambda: len(rows("run_end")) > m, 12)
        until(lambda: call("/status").get("lock") == "off", 5); time.sleep(0.6); good += ran
        end = rows("run_end")[-1] if ran and rows("run_end") else {}
        check(ran and lock == "on" and end.get("result") == "done" and not after and not (hand and mods()), f"press {i + 1}{' as a hand' if hand else ''}: {'ran, ' + str(end.get('result')) if ran else 'NOTHING RAN'} | lock at the key-up {lock}, macOS says the key is {'DOWN' if after else 'up'} after it{', modifiers ' + ('STUCK' if mods() else 'up') if hand else ''}")
    check(good == presses, f"{good} of {presses} presses started the macro")
finally:
    if stuck(): post(80, False, CTRL | ALT | FN)                                            # never leave a key down for him
    if mods(): post(59, False, 0, Q.kCGEventFlagsChanged)                                   # a press without modifier events leaves its flags behind
    until(lambda: not call("/runs")["count"], 6)
    if os.path.exists(F): call("/ui/library/delete", {"name": N, "confirm": True}); time.sleep(0.5)
    for f in (F, f"{D}/trash/{N}.ahk"):
        if os.path.exists(f): os.remove(f)
    for f in os.listdir(D + "/history"):
        p = f"{D}/history/{f}"
        if os.path.isfile(p) and N in open(p, errors="ignore").read(): os.remove(p)
    left = hands.put_back(was); check(not left, f"his player and KEYPAD are as before {left or was}")
    check(triggers() == keys, "his hotkeys are as before")
print("ALL OK" if not T.bad else f"{T.bad} FAILED"); sys.exit(bool(T.bad))
