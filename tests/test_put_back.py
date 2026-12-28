#!/usr/bin/env python3
"""A live test leaves his player and KEYPAD as they were. The player is filled with a row of the recorded list (or left empty), the test
is run, GET /ui is read back; then what stood there before is put back.  (lease macro-recorder)
  python3 tests/test_put_back.py row|empty <name>...      names as in tests/test_<name>.py"""
import os, subprocess, sys, time, uuid
import Quartz, hands
HERE = os.path.dirname(os.path.abspath(__file__)); state, names = sys.argv[1], sys.argv[2:]
def still():
    end = time.time() + 90
    while Quartz.CGEventSourceSecondsSinceLastEventType(0, Quartz.kCGAnyInputEventType) < 15:
        if time.time() > end: sys.exit("STOPPED: somebody is at the keyboard")
        time.sleep(1)
still()
u = hands._door('/ui')
if u['unsaved'] or u['recording'] or hands._door('/runs')['count']: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
his = hands.player(); NAME = f"zz put back {uuid.uuid4().hex[:6]}"; row = None; bad = 0
try:
    if state == 'row':
        open(f"{hands.DIR}/macros/{NAME}.ahk", "w").write("Sleep 1\n"); hands._door('/ui/library/delete', {'name': NAME, 'confirm': True})
        row = next(r['id'] for r in hands._door('/history')['rows'] if r['name'] == NAME)
    for n in names:
        still()
        hands._door('/history/open', {'id': row}) if row else hands._door('/ui/new', {}); time.sleep(0.6)
        was = hands.player(); assert was['row'] == row and not was['macro'], f"the player was not filled: {was}"
        r = subprocess.run([sys.executable, f"{HERE}/test_{n}.py"], capture_output=True, text=True, timeout=300)
        time.sleep(0.6); now = hands.player(); lines = (r.stdout + r.stderr).strip().splitlines()
        left = {k: (was[k], now[k]) for k in was if was[k] != now[k]}; bad += bool(left) or r.returncode != 0
        print(f"{'ok  ' if not left and not r.returncode else 'FAIL'} {state} {n}: player {'the same' if not left else left}; test exit {r.returncode}: {lines[-1] if lines else ''}", flush=True)
        for l in lines[:-1] if r.returncode else []:
            if not l.startswith('ok'): print("       " + l)
finally:
    if row: hands._door('/history/delete', {'id': row})          # first: deleting the last recording empties the player
    hands.put_back(his)
    for f in (f"{hands.DIR}/macros/{NAME}.ahk", f"{hands.DIR}/trash/{NAME}.ahk"):
        if os.path.exists(f): os.remove(f)
    print("his player put back:", hands.player() == his, hands.player())
sys.exit(bool(bad))
