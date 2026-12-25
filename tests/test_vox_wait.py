#!/usr/bin/env python3
"""test_vox_wait.py (VG3, 25.12.2026): a guard does not begin while Vox records or writes. A fake Vox and a fake Macro Recorder
on free ports: no key, no dark, no sound, his own Vox and lock are never asked. About 15 s.   python3 tests/test_vox_wait.py"""
import json, os, socket, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

os.environ.update(GUARD_DISPATCH='0', MACRO_WHERE='0', GUARD_IDLE='0')
for k in ('GUARD_VOX', 'GUARD_VOX_MAX', 'GUARD_EXPECT', 'GUARD_SPOTLIGHT'):
    os.environ.pop(k, None)
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import guard  # noqa: E402

T0 = 0.0
now = lambda: time.time() - T0
locks, vox, on = [], (lambda t: 'idle'), [False]


def server(answer):
    class H(BaseHTTPRequestHandler):
        def do(self):
            self.rfile.read(int(self.headers.get('Content-Length') or 0))
            b = json.dumps(answer(self.path)).encode()
            try:
                self.send_response(200); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
            except OSError:
                pass
        do_GET = do_POST = do
        def log_message(self, *a): pass
    s = ThreadingHTTPServer(('127.0.0.1', 0), H); s.daemon_threads = True
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return 'http://127.0.0.1:%d' % s.server_port


def recorder(path):
    if path == '/lock':
        locks.append(now()); on[0] = True
        return {'ok': True}
    if path == '/unlock':
        on[0] = False
    return {'ok': True, 'lock': 'on' if on[0] else 'off', 'owner': 'voxtest' if on[0] else ''}


guard.URL = server(recorder)
guard._place = lambda *a, **k: None
VOX = server(lambda p: {'state': vox(now())})
with socket.socket() as s:
    s.bind(('127.0.0.1', 0)); NOBODY = 'http://127.0.0.1:%d' % s.getsockname()[1]
bad = 0


def case(name, state, low, high, url=None, most=None, env=None):
    """the lock is asked for between low and high seconds after begin"""
    global vox, T0, bad
    vox = state; guard.VOX_URL = url or VOX
    guard.VOX_MAX_S = most or 120; locks.clear(); on[0] = False
    os.environ.pop('GUARD_VOX', None); os.environ.update(env or {})
    T0 = time.time()
    guard.begin('test', own=('voxtest', os.getpid()), quiet=True)
    at = locks[0]; ok = low <= at <= high; bad += not ok
    print('%s %-62s lock at %.2f s (wanted %.1f to %.1f)' % ('PASS' if ok else 'FAIL', name, at, low, high), flush=True)


def hung(t):
    time.sleep(5); return 'recording'


case('Vox idle: at once', lambda t: 'idle', 0, .4)
case('Vox not running: at once', None, 0, .4, url=NOBODY)
case('records 1.5 s, writes 1 s: after the text', lambda t: 'recording' if t < 1.5 else 'writing' if t < 2.5 else 'idle', 2.9, 4.5)
case('a new take right after the first: after both', lambda t: 'recording' if t < 1 or 1.3 < t < 2.5 else 'idle', 2.9, 4.5)
case('stuck in recording: the limit ends the wait', lambda t: 'recording', 1.9, 3, most=2)
case('Vox does not answer: not for ever', hung, 0, 3)
case('GUARD_VOX=0: no wait (tests of Vox itself)', lambda t: 'recording', 0, .4, env={'GUARD_VOX': '0'})
os.environ.pop('GUARD_VOX', None)
on[0] = True; T0 = time.time(); locks.clear(); vox = lambda t: 'recording'
guard.begin('nested', own=('voxtest', os.getpid()), quiet=True)
ok = locks[0] < .4; bad += not ok
print('PASS' if ok else 'FAIL', 'a step inside a held guard never waits: %.2f s' % locks[0])
sys.exit(1 if bad else 0)
