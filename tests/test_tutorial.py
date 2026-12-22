#!/usr/bin/env python3
"""test_tutorial.py: the guard's TUTORIAL look (v55, 22.12.2026). Marko: "There should be a circle around the mouse, red circle
and that's it. So I know it's tutorial and I'm blocked from touching the screen, but it's not blacked out."

Safe while chats are open: the only foreign key posted is ⌃D (deletes forward in TextEdit; the guard never replays it), so
nothing can be typed into another window. Target: a NEW untitled TextEdit document, closed unsaved.
  1 under `guard run --tutorial` a macro moves and clicks in TextEdit; frames of that window's rectangle only: as bright as
    before, the red ring round the pointer; the ring's window is centred on the pointer; one pulse per click
  2 ⌃D from a second process during the hold does not reach TextEdit (control: the macro's own ⌃D does)
  3 without --tutorial: the dark spotlight as before, no ring
"""
import json, math, os, subprocess, sys, tempfile, time, urllib.request

TOOLS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'tools')
GUARD = os.path.join(TOOLS, 'guard.py')
URL = 'http://127.0.0.1:8829'
TEXT = '\n'.join(['the quick brown fox jumps over the lazy dog 0123456789'] * 40)      # fills the window: every click lands in text, so a ⌃D has something to delete
BOUNDS = (200, 150, 900, 650)


def call(path, body=None):
    req = urllib.request.Request(URL + path, data=json.dumps(body).encode() if body is not None else None,
                                 method='POST' if body is not None else 'GET', headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.loads(r.read())


def osa(s):
    r = subprocess.run(['osascript', '-e', s], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr.strip())
    return r.stdout.rstrip('\n')


def text():
    return osa('tell application "TextEdit" to get text of document "%s"' % os.environ['TT_DOC'])


def pointer():
    import Quartz
    p = Quartz.CGEventGetLocation(Quartz.CGEventCreate(None))
    return p.x, p.y


def ring_window():
    """centre of the ring's window as the window server has it, or None"""
    import Quartz
    for w in Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionOnScreenOnly, Quartz.kCGNullWindowID):
        b = w['kCGWindowBounds']
        if w.get('kCGWindowOwnerName', '').startswith('Macro') and b['Width'] == b['Height'] == 80:
            return b['X'] + 40, b['Y'] + 40
    return None


def shot(name):
    from PIL import Image
    x1, y1, x2, y2 = BOUNDS
    f = os.path.join(os.environ['TT_DIR'], name + '.png')
    subprocess.run(['screencapture', '-x', '-R%d,%d,%d,%d' % (x1, y1, x2 - x1, y2 - y1), f], check=True)
    return Image.open(f).convert('RGB')


def mean(im):
    from PIL import ImageStat
    return sum(ImageStat.Stat(im).mean) / 3


def red_on_ring(im, p):
    """how many of 16 points on the ring's line are red"""
    s = im.width / (BOUNDS[2] - BOUNDS[0])
    n = 0
    for i in range(16):
        a = math.pi * i / 8
        x, y = (p[0] + 26 * math.cos(a) - BOUNDS[0]) * s, (p[1] + 26 * math.sin(a) - BOUNDS[1]) * s
        if 0 <= x < im.width and 0 <= y < im.height:
            r, g, b = im.getpixel((int(x), int(y)))
            n += r > 170 and g < 110 and b < 110
    return n


def macro(script):
    return subprocess.Popen(['macro', 'do', script], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)


def foreign_ctrl_d():
    subprocess.run([sys.executable, '-c', '''
import Quartz, time
for down, flags in ((True, Quartz.kCGEventFlagMaskControl), (False, 0)):
    e = Quartz.CGEventCreateKeyboardEvent(None, 2, down); Quartz.CGEventSetFlags(e, flags)
    Quartz.CGEventPost(Quartz.kCGHIDEventTap, e); time.sleep(0.03)
'''], check=True)


def report(checks):
    for k, v in checks.items():
        print(('PASS ' if v else 'FAIL ') + k, flush=True)
    return 0 if all(checks.values()) else 1


def inner_tutorial():
    before = float(os.environ['TT_BRIGHT'])
    pts = [(300, 300), (700, 300), (700, 450), (400, 450)]
    p0 = call('/status')['ring']['pulses']
    m = macro('CoordMode "Mouse", "Screen"\nWinActivate "TextEdit"\nSleep 500\n' +
              '\n'.join('Click %d, %d\nSleep 1400' % p for p in pts))
    frames, posted, t0 = [], False, time.time()
    while m.poll() is None and time.time() - t0 < 30:
        a = pointer()
        im = shot('f%02d' % len(frames))
        w, b = ring_window(), pointer()
        if a == b and any(math.dist(a, p) < 2 for p in pts):
            frames.append((a, mean(im), red_on_ring(im, a), w))
        if not posted and len(frames) >= 4:
            foreign_ctrl_d()
            posted = True
    print(m.stdout.read().strip())
    for f in frames:
        print('pointer %s  brightness %.1f (before %.1f)  red %d/16  ring window %s' % (f[0], f[1], before, f[2], f[3]))
    s = call('/status')
    after_foreign = text()
    c = macro('WinActivate "TextEdit"\nSend "^d"\nSleep 300')
    c.wait()
    return report({
        'frames at rest: %d (at least 6)' % len(frames): len(frames) >= 6,
        'full brightness in every frame': all(abs(f[1] - before) < 0.04 * before for f in frames),
        'red ring at the pointer in every frame': all(f[2] >= 14 for f in frames),
        'ring window centred on the pointer': all(f[3] and math.dist(f[0], f[3]) <= 2 for f in frames),
        'one pulse per click': s['ring']['pulses'] - p0 == len(pts),
        'look = tutorial, spotlight off': s.get('look') == 'tutorial' and not call('/spotlight')['active'],
        'bar on every screen': s['bar']['on_screen'] == s['bar']['screens'],
        'foreign key was posted and swallowed': posted and s['buffered_keys'] >= 1 and after_foreign == TEXT,
        "control: the macro's own key arrives": len(text()) == len(TEXT) - 1,
    })


def inner_default():
    s, im = call('/status'), mean(shot('dark'))
    print('brightness under the default guard: %.1f' % im)
    return report({'default look = spotlight, dark': s.get('look') == 'spotlight' and call('/spotlight')['active'] and im < 0.5 * float(os.environ['TT_BRIGHT']),
                   'no ring in the default look': ring_window() is None and not s['ring']['on']})


def main():
    if 'tutorial' not in call('/status').get('looks', []):
        print('FAIL the running Macro Recorder (v%s) has no tutorial look' % call('/status').get('version'))
        return 1
    d = tempfile.mkdtemp(prefix='tutorialtest-')
    print('frames in', d)
    front = osa('tell application "System Events" to get POSIX path of application file of first process whose frontmost is true')
    ours = subprocess.run(['pgrep', '-xq', 'TextEdit']).returncode != 0
    if ours:
        subprocess.run(['open', '-g', '-a', 'TextEdit'], check=True)
        time.sleep(2)
    doc = osa('tell application "TextEdit"\nset d to make new document with properties {text:"%s"}\nset bounds of window 1 to {%d, %d, %d, %d}\nreturn name of d\nend tell'
              % ((TEXT.replace('\n', '\\n'),) + BOUNDS))
    os.environ.update(TT_DIR=d, TT_DOC=doc)
    call('/spotlight', {'capture': True})             # the dark panels are normally left out of captures: here they must be seen
    try:
        # the reference: TextEdit in front under the plain guard (--no-dim), before any tutorial hold
        subprocess.run([sys.executable, GUARD, 'run', '--what', 'reference picture', '--no-dim', '--max-hold', '10', '--', 'sh', '-c',
                        'open -a TextEdit; sleep 0.8; exec "$0" "$1" --reference', sys.executable, __file__], check=True)
        from PIL import Image
        os.environ['TT_BRIGHT'] = str(mean(Image.open(os.path.join(d, 'before.png')).convert('RGB')))
        rc = subprocess.call([sys.executable, GUARD, 'run', '--what', 'tutorial look test', '--tutorial', '--max-hold', '60', '--',
                              sys.executable, __file__, '--tutorial'])
        time.sleep(1.5)
        gone = ring_window() is None
        rc |= report({'the ring goes with the hold': gone})
        rc |= subprocess.call([sys.executable, GUARD, 'run', '--what', 'default look test', '--max-hold', '20', '--',
                               sys.executable, __file__, '--default'])
    finally:
        call('/spotlight', {'capture': False})
        osa('tell application "TextEdit" to close document "%s" saving no' % doc)
        if ours:                                      # opened here: closed again, unless a document with text is in it
            osa('tell application "TextEdit"\nset n to 0\nrepeat with d in documents\nif (text of d as string) is not "" then set n to n + 1\nend repeat\nif n is 0 then quit saving no\nend tell')
    subprocess.run(['open', front])                   # the app that was in front before the test
    print('ALL PASS' if rc == 0 else 'FAILED')
    return 1 if rc else 0


if __name__ == '__main__':
    if '--reference' in sys.argv:
        shot('before')
        sys.exit(0)
    sys.exit(inner_tutorial() if '--tutorial' in sys.argv else inner_default() if '--default' in sys.argv else main())
