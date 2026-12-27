#!/usr/bin/env python3
"""While a live test posts keys nobody else can begin a guard: the lease `keyboard` is the test's own, and another worker's request waits.
  python3 tests/test_hands.py [test file and arguments; without: test_keypad_keys.py keys]     (lease macro-recorder)
Red = the test ran and the keyboard was free or given to the other worker. The rival only asks the Dispatcher: no guard, no dark, no key."""
import os, subprocess, sys, time
sys.path.insert(0, os.path.expanduser('~/.local/lib/mantra'))
import dispatchclient as dc
R = os.path.dirname(os.path.abspath(__file__)); what = sys.argv[1:] or ['test_keypad_keys.py', 'keys']
def holders(): return next(r for r in dc.call('GET', '/status')[1]['resources'] if r['name'] == 'keyboard')['holders']
if holders(): sys.exit('STOPPED: the keyboard is held by ' + holders()[0]['who'])
import re                                                         # each test that compares his files leaves out those of other programs
def leaves_out(f): return all('theirs(' in l for l in open(os.path.join(R, f)) if re.match(r'def (files|births)\(', l))
COMPARE = [f for f in sorted(os.listdir(R)) if f.endswith('.py') and re.search(r'^def files\(', open(os.path.join(R, f)).read(), re.M)]
rival = subprocess.Popen(['sleep', '120'])                       # a live process that is nobody's parent: another session
t = subprocess.Popen([sys.executable, os.path.join(R, what[0]), *what[1:]], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
mine, stolen, looks = 0, 0, 0
try:
    time.sleep(2.5)                                              # past its imports and first checks
    while t.poll() is None:
        h = holders(); looks += 1; mine += any(x.get('pid') == t.pid for x in h)
        if looks == 3:
            try: g = dc.acquire('keyboard', who='rival of test_hands', what='asks only', ttl=5, wait=1, app='nothing', pid=rival.pid, quiet=True, restore=False); stolen = 1; dc.release(g['token'], 'test', quiet=True)
            except dc.DispatchError as e: stolen = 0 if e.kind == 'timeout' else 2
        time.sleep(0.3)
finally: rival.kill()
out = t.stdout.read(); bad = 0
def check(ok, s):
    global bad; print(('ok    ' if ok else 'FAIL  ') + s); bad += not ok
check(t.returncode == 0, f'{what[0]} itself: ' + (out.strip().splitlines() or ['nothing'])[-1])
check(looks > 3 and mine >= looks - 1, f'the keyboard was its own in {mine} of {looks} looks')
check(looks > 3 and stolen == 0, 'another worker who asked for the keyboard meanwhile had to wait')
check(COMPARE and all(map(leaves_out, COMPARE)), 'files another program writes are not compared: ' + ', '.join(f + ('' if leaves_out(f) else ' (STILL COMPARED)') for f in COMPARE))
check(not holders(), 'and it is free again after the test')
print('ALL OK' if not bad else f'{bad} FAILED'); sys.exit(1 if bad else 0)
