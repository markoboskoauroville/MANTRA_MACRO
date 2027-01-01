#!/usr/bin/env python3
"""test_guard.py: what the input guard gives back, in the installed app (v27, 14.11.2026; rewritten for v79, 1.1.2027).

  python3 tests/test_guard.py          only when nobody has touched the Mac for 60 s; about 45 s, three takes

Two scratch TextEdit documents and nothing else: HIS stands in front, TakeOver takes the screen (its guard is the one under test), made-up
keys are posted as his hands would while `macro do` types into the OTHER document, TakeOver gives back. Before EVERY key: the lock is on and
the place the guard will give back is TextEdit, else nothing is posted. His clipboard, his app in front and TextEdit are put back.
Cases: Return ends the replay · ctrl J too · no Return = every key back and the clipboard untouched.
"""
import json, os, subprocess, sys, tempfile, threading, time
import AppKit, Quartz

sys.path.insert(0, os.path.expanduser('~/Developer/MANTRA_MACRO/tools'))
import guard  # noqa: E402

CTRL = Quartz.kCGEventFlagMaskControl
D4, D2, D1, D7, D8 = (21, '4', 0), (19, '2', 0), (18, '1', 0), (26, '7', 0), (28, '8', 0)      # digits: no capital, no autocorrect panel
BACK, RET, CTRL_J = (51, '', 0), (36, '\r', 0), (38, '\n', CTRL)
CASES = {       # the keys · what his document holds · the clipboard (None = as it was) · keys pressed again
    'return': ([D4, D2, D1, D7, BACK, RET, D8, D8], '421', '\n88', 5),
    'ctrl-j': ([D4, D2, CTRL_J, D8], '42', '\n8', 2),
    'no return': ([D4, D2, D1, D7, BACK, D8], '4218', None, 6)}
AUTO = '1 automation'
MARK = 'guard test: the clipboard before'


def osa(s):
    return subprocess.run(['osascript', '-e', s], capture_output=True, text=True, timeout=15).stdout.rstrip('\n')


def until(f, limit):
    end = time.time() + limit
    while time.time() < end:
        if f(): return True
        time.sleep(0.1)
    return False


def text(name): return osa(f'tell application "TextEdit" to get text of document "{name}"')
def front_doc(): return osa('tell application "TextEdit" to get name of front document') if guard.status().get('front_now') == 'TextEdit' else ''


def step(case, other):
    """inside TakeOver: the automation types into the other document, his keys come meanwhile"""
    def his():
        for code, ch, flags in CASES[case][0]:
            s = guard.status()
            if s.get('lock') != 'on' or s.get('his_app') != 'TextEdit':
                print('NOT POSTED: lock', s.get('lock'), 'his app', s.get('his_app')); os._exit(5)
            for down in (True, False):
                e = Quartz.CGEventCreateKeyboardEvent(None, code, down)
                if ch: Quartz.CGEventKeyboardSetUnicodeString(e, len(ch), ch)
                Quartz.CGEventSetFlags(e, flags)
                Quartz.CGEventPost(Quartz.kCGHIDEventTap, e)
                time.sleep(0.02)
    t = threading.Thread(target=his); t.start()
    subprocess.run(['open', '-a', 'TextEdit', other])               # by its path: WinActivate would front the app with HIS document
    if not until(lambda: front_doc() == os.path.basename(other), 5): print('the other document did not come in front'); t.join(); return 6
    r = subprocess.run(['macro', 'do', f'SendText "{AUTO}"'], capture_output=True, text=True, timeout=30)
    t.join()
    print('macro do:', r.returncode, (r.stdout + r.stderr).strip()[-300:])
    return r.returncode


def main():
    s, idle = guard.status(), guard.idle_seconds()
    if s.get('version', 0) < 79 or s.get('lock') != 'off' or s.get('runs'): sys.exit(f"STOPPED: version {s.get('version')}, lock {s.get('lock')}, runs {s.get('runs')}")
    if idle < 60 or idle == 99.0: sys.exit(f'STOPPED: the Mac was touched {idle} s ago (99.0 = cannot be read)')
    bad = 0

    def check(ok, what, got=''):
        nonlocal bad
        bad += not ok
        print(('PASS ' if ok else 'FAIL ') + what + ('' if ok else f'  got {got!r}'), flush=True)
    pb = AppKit.NSPasteboard.generalPasteboard()
    saved = [[(t, i.dataForType_(t)) for t in i.types()] for i in pb.pasteboardItems() or []]
    was = AppKit.NSWorkspace.sharedWorkspace().frontmostApplication()
    ran = subprocess.run(['pgrep', '-x', 'TextEdit'], capture_output=True).returncode == 0
    tmp, made = tempfile.mkdtemp(prefix='guardtest-'), []
    print('Macro Recorder', s['version'], '· untouched for', round(idle), 's ·', tmp)
    try:
        for n, (case, (keys, want, clip, count)) in enumerate(CASES.items()):
            his, other = f'his-{os.getpid()}-{n}.txt', f'other-{os.getpid()}-{n}.txt'
            for f in (other, his):
                open(f'{tmp}/{f}', 'w').close(); made.append(f)
                subprocess.run(['open', '-a', 'TextEdit', f'{tmp}/{f}'])
                if not until(lambda: front_doc() == f, 6): sys.exit(f'STOPPED: {f} did not come in front')
            time.sleep(0.5)
            pb.clearContents(); pb.setString_forType_(MARK, AppKit.NSPasteboardTypeString)
            r = subprocess.run(['takeover', 'run', '--who', 'guardtest', '--what', f'Guard test {n + 1} of {len(CASES)}', '--deadline', '20', '--',
                                sys.executable, os.path.abspath(__file__), 'step', case, f'{tmp}/{other}'], capture_output=True, text=True, timeout=150)
            check(r.returncode == 0, f'{case}: the take ran', (r.returncode, (r.stdout + r.stderr)[-600:]))
            if r.returncode: break
            until(lambda: guard.status().get('lock') == 'off' and not guard.status().get('giving_back'), 5); time.sleep(0.5)
            last, got = guard.last(), pb.stringForType_(AppKit.NSPasteboardTypeString)
            check(text(his) == want, f'{case}: his document holds {want!r}', text(his))
            check(text(other) == AUTO, f'{case}: the other document holds the automation text only', text(other))
            check(got == (MARK if clip is None else clip), f'{case}: clipboard ' + ('untouched' if clip is None else repr(clip)), got)
            check(last.get('replayed') == count and last.get('keys') == len(keys), f'{case}: {count} of {len(keys)} keys pressed again', last.get('notice'))
            held = last.get('not_replayed', [])
            check(len(held) == len(keys) - count and all(x.startswith('(after Return) ') for x in held), f'{case}: the log names the rest (after Return)', held)
            check(front_doc() == his, f'{case}: his document is in front again', front_doc())
            print('     ' + last.get('notice', ''))
    finally:
        for f in made: osa(f'tell application "TextEdit" to if exists document "{f}" then close document "{f}" saving no')
        if not ran and not osa('tell application "TextEdit" to get name of every document'): osa('tell application "TextEdit" to quit')
        items = []
        for it in saved:
            p = AppKit.NSPasteboardItem.alloc().init()
            for t, d in it:
                if d is not None: p.setData_forType_(d, t)
            items.append(p)
        pb.clearContents()
        if items: pb.writeObjects_(items)
        if was and was.localizedName() != 'TextEdit': subprocess.run(['open', '-b', was.bundleIdentifier()] if was.bundleIdentifier() else ['true'])
        for f in made: os.remove(f'{tmp}/{f}')
        os.rmdir(tmp)
    print('ALL PASS' if not bad else f'{bad} FAILED')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(step(sys.argv[2], sys.argv[3]) if sys.argv[1:2] == ['step'] else main())
