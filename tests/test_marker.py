#!/usr/bin/env python3
"""v74, the installed app: ~/.mantra_macro/lock_held stands BEFORE the guard swallows the first key, and /status says "on" to whoever saw it.
  python3 tests/test_marker.py [takes, 6]      (lease macro-recorder; about 6 s a take, the screens go dark for about 3 s of it)
What a careful app does before it types, every 2 ms: look at the marker, then post a key. The key is an F20 key-UP only (never kept, never
replayed by the guard); a tap at the END of the chain counts what came through and takes it out, so no app gets it. Red = a key that was
posted while no marker stood and did not come through."""
import os, sys, threading, time
import Quartz as Q
import test_v60 as T
from test_v60 import call, check
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import guard
MARKER, MARK = os.path.expanduser('~/.mantra_macro/lock_held'), 0x7E74_0000_0000
takes = int(sys.argv[1]) if len(sys.argv) > 1 else 6
arrived, loop = {}, None

def tail(_p, _t, e, _r):
    n = Q.CGEventGetIntegerValueField(e, Q.kCGEventSourceUserData)
    if n & ~0xFFFFFFFF != MARK: return e
    arrived[n & 0xFFFFFFFF] = time.perf_counter()
    return None

def listen(ready):
    global loop
    tap = Q.CGEventTapCreate(Q.kCGSessionEventTap, Q.kCGTailAppendEventTap, Q.kCGEventTapOptionDefault, Q.CGEventMaskBit(Q.kCGEventKeyUp), tail, None)
    if tap is None: ready.fail = True; ready.set(); return
    loop = Q.CFRunLoopGetCurrent()
    Q.CFRunLoopAddSource(loop, Q.CFMachPortCreateRunLoopSource(None, tap, 0), Q.kCFRunLoopCommonModes)
    Q.CGEventTapEnable(tap, True); ready.set(); Q.CFRunLoopRun()

seq = 0
def take(n):
    global seq
    posted, going, seen, late = [], True, [None], []
    def keys():
        global seq
        while going:
            seq += 1
            e = Q.CGEventCreateKeyboardEvent(None, 90, False)
            Q.CGEventSetIntegerValueField(e, Q.kCGEventSourceUserData, MARK | seq)
            held = os.path.exists(MARKER); t = time.perf_counter()
            Q.CGEventPost(Q.kCGHIDEventTap, e); posted.append((seq, held, t))
            time.sleep(0.002)
    def status():                          # asked again and again; an answer to a question put after the marker was seen must be "on"
        while going and seen[0] is None:
            if os.path.exists(MARKER):
                seen[0] = time.perf_counter(); s = call('/status')
                if s['lock'] != 'on': late.append(s['lock'])
            time.sleep(0.0005)
    ths = [threading.Thread(target=f) for f in (keys, status)]
    own = (f'markertest-{os.getpid()}-{n}', os.getpid())
    for t in ths: t.start()
    try:
        time.sleep(0.3); guard.begin('test: the marker of the guard', 10, True, own=own, quiet=True, place='front')
        during = call('/status')['lock']
    finally:
        guard.end(0, own=own); time.sleep(0.8); going = False
        for t in ths: t.join()
    time.sleep(0.2)
    lost = [p for p in posted if p[0] not in arrived]
    gap = [p for p in lost if not p[1]]
    ms = f', the first {(seen[0] - lost[0][2]) * 1000:+.1f} ms before the marker was seen' if lost and seen[0] else ''
    check(during == 'on' and len(lost) > 50 and len(posted) - len(lost) > 50, f'take {n}: the guard held; {len(posted)} keys, {len(lost)} swallowed')
    check(not gap, f'take {n}: {len(gap)} keys swallowed while no marker stood{ms}')
    check(seen[0] is not None and not late, f'take {n}: /status after the marker was seen: {late or "on"}')
    def gone():
        s = call('/status')
        return not os.path.exists(MARKER) or (s['lock'] == 'on' and s['owner'] != own[0])   # or the next holder's
    check(T.until(gone, 3), f'take {n}: the marker is gone after the guard')

def free(): return call('/status')['lock'] == 'off' and not call('/runs')['count'] and not call('/ui')['recording']
print('version', call('/status')['version'])
r = threading.Event(); r.fail = False
threading.Thread(target=listen, args=(r,), daemon=True).start(); r.wait()
if r.fail: sys.exit('STOPPED: no event tap for this terminal')
for i in range(takes):
    if not T.until(free, 90): sys.exit('STOPPED: another holder, a macro or a recording is on for 90 s')
    take(i + 1)
Q.CFRunLoopStop(loop)
print('ALL OK' if not T.bad else f'{T.bad} FAILED'); sys.exit(bool(T.bad))
