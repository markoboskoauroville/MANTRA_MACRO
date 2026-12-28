#!/usr/bin/env python3
"""test_v60.py: the installed app, v60 (27.12.2026). One part a run:
  python3 tests/test_v60.py version   the door's version = the bundle's = the Latest release; the click finds "newest version"
  python3 tests/test_v60.py signs     the keys of the macro that is shown stand beside Quick assign (GET /ui quick_keys)
  python3 tests/test_v60.py alone     the switch 'keypad alone', with real key events
Nothing reaches the app in front: a second event tap, at the END of the chain, notes what the recorder let through and takes it
out (only the events of this test, by their mark). quick.json, the switch and the shown macro are put back. No window is moved.
"""
import json, os, plistlib, subprocess, sys, threading, time, urllib.request, uuid

URL = 'http://127.0.0.1:8829'
APP = '/Applications/Macro Recorder (Mantra).app'
D = os.path.expanduser('~/.mantra_macro')
MARK = 0x7E57_0060
bad = 0

def check(ok, what):
    global bad
    print(('ok    ' if ok else 'FAIL  ') + what, flush=True)
    bad += not ok

def call(path, body=None):
    r = urllib.request.Request(URL + path, None if body is None else json.dumps(body).encode(), {'Content-Type': 'application/json'})
    try:
        return json.load(urllib.request.urlopen(r, timeout=10))
    except urllib.error.HTTPError as e:
        return json.loads(e.read() or b'{}')

def macro(*a):
    r = subprocess.run(['macro', *a], capture_output=True, text=True, timeout=30)
    return r.returncode, (r.stdout + r.stderr).strip()

def until(f, s=4):
    end = time.time() + s
    while time.time() < end:
        if f(): return True
        time.sleep(0.1)
    return f()

def version():
    plist = plistlib.load(open(APP + '/Contents/Info.plist', 'rb'))['CFBundleShortVersionString']
    ui = call('/ui')
    check(str(ui.get('version')) == plist, f"the door says {ui.get('version')}, the bundle {plist}")
    tag = subprocess.run(['gh', 'release', 'view', '--repo', 'markoboskoauroville/MANTRA_MACRO', '--json', 'tagName', '-q', '.tagName'],
                         capture_output=True, text=True).stdout.strip()
    check(tag == 'v' + plist, f'the Latest release is {tag}')
    r = call('/ui/update', {})
    check(r.get('ok') is True, f'the click on the version: {r}')
    check(until(lambda: call('/ui').get('update_status') == 'newest version', 40), f"and it answers: {call('/ui').get('update_status')!r}")

class Bench:
    """two macros of the test and his quick.json put back at the end"""
    def __enter__(self):
        self.id = uuid.uuid4().hex[:6]
        self.a, self.b = f'ZZ test A {self.id}', f'ZZ test B {self.id}'
        self.out = f'/tmp/mr_v60_{self.id}.txt'
        self.q = D + '/quick.json'
        self.was = open(self.q, 'rb').read() if os.path.exists(self.q) else None
        slots = json.loads(self.was or b'{}')
        self.free = [k for k in ('7', '8', '5') if k not in slots]
        if self.free != ['7', '8', '5']: sys.exit('FAIL  the keys 7, 8, 5 are not free: the test would touch his macros')
        import hands; self.shown = hands.player()               # a macro that ran becomes the player's: his is loaded again after
        self.sh = f'/tmp/mr_v60_{self.id}.sh'                     # Run starts an executable file, it is no shell
        open(self.sh, 'w').write(f'#!/bin/sh\necho line >> {self.out}\n'); os.chmod(self.sh, 0o755)
        for n in (self.a, self.b):
            open(f'{D}/macros/{n}.ahk', 'w').write(f'Run "{self.sh}"\n')
        return self
    def lines(self): return len(open(self.out).readlines()) if os.path.exists(self.out) else 0
    def __exit__(self, *_):
        for n in (self.a, self.b):
            try: os.remove(f'{D}/macros/{n}.ahk')
            except FileNotFoundError: pass
        if self.was is None:
            if os.path.exists(self.q): os.remove(self.q)
        else: open(self.q, 'wb').write(self.was)
        macro('quick', 'list')                                   # the app reads the file again
        for f in (self.out, self.sh):
            if os.path.exists(f): os.remove(f)
        import hands; left = hands.put_back(self.shown); check(not left, f'his player is as before, an empty one too {left or self.shown}')      # v76

def signs():
    ui = call('/ui')
    check('quick_keys' in ui, 'the door gives quick_keys')
    if 'quick_keys' not in ui: return
    if ui.get('unsaved'): sys.exit('FAIL  he has unsaved changes in the window: not now')
    if not ui['visible']:                                        # the view answers once it has been on the screen: open and shut
        call('/ui/open', {'focus': False, 'display': 'built-in'}); time.sleep(0.4); call('/ui/close', {}); time.sleep(0.3)
    keys = lambda want: until(lambda: call('/ui').get('quick_keys') == want)
    with Bench() as t:
        try:
            macro('quick', 'assign', '7', t.a)
            call('/ui/preview', {'macro': t.a}); check(keys('7'), f"A on 7, shown: {call('/ui').get('quick_keys')!r}")
            call('/ui/preview', {'macro': t.b}); check(keys(''), f"B shown, on no key: {call('/ui').get('quick_keys')!r}")
            call('/ui/preview', {'macro': t.a}); keys('7')
            macro('quick', 'assign', '8', t.a); check(keys('7 8'), f"A also on 8, at once: {call('/ui').get('quick_keys')!r}")
            macro('quick', 'assign', '7', t.b, '--overwrite'); check(keys('8'), f"7 overwritten by B, at once: {call('/ui').get('quick_keys')!r}")
        finally:
            call('/ui/reset', {})

class Tail:
    """the end of the key chain: what came through is noted and goes no further"""
    def __init__(self):
        import Quartz as Q
        self.Q, self.seen, self.ready = Q, [], threading.Event()
        threading.Thread(target=self.run, daemon=True).start()
        if not self.ready.wait(5): sys.exit('FAIL  no event tap for this test (Accessibility of the terminal)')
    def run(self):
        Q = self.Q
        def cb(_, kind, e, __):
            if Q.CGEventGetIntegerValueField(e, Q.kCGEventSourceUserData) != MARK: return e
            if kind == Q.kCGEventKeyDown: self.seen.append(Q.CGEventGetIntegerValueField(e, Q.kCGKeyboardEventKeycode))
            return None
        self.tap = Q.CGEventTapCreate(Q.kCGSessionEventTap, Q.kCGTailAppendEventTap, Q.kCGEventTapOptionDefault,
                                      Q.CGEventMaskBit(Q.kCGEventKeyDown) | Q.CGEventMaskBit(Q.kCGEventKeyUp), cb, None)
        if not self.tap: return
        Q.CFRunLoopAddSource(Q.CFRunLoopGetCurrent(), Q.CFMachPortCreateRunLoopSource(None, self.tap, 0), Q.kCFRunLoopCommonModes)
        self.ready.set(); Q.CFRunLoopRun()
    def press(self, code, pad):
        Q = self.Q; self.seen.clear()
        for down in (True, False):
            e = Q.CGEventCreateKeyboardEvent(None, code, down)
            Q.CGEventSetFlags(e, Q.kCGEventFlagMaskNumericPad if pad else 0)
            Q.CGEventSetIntegerValueField(e, Q.kCGEventSourceUserData, MARK)
            Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(0.03)
        time.sleep(0.5)
        return code in self.seen

def alone():
    ui = call('/ui')
    check('keypad_alone' in ui, 'the door gives keypad_alone')
    if 'keypad_alone' not in ui: return
    import hands; hands.hold('keypad alone')          # no other session's guard between two keys
    # a password prompt hides every key from the taps, and the keys of this test would land in its field (27.12.2026)
    import ctypes
    if ctypes.CDLL('/System/Library/Frameworks/Carbon.framework/Carbon').IsSecureEventInputEnabled():
        sys.exit('STOPPED  Secure Input is on (a password field is open): not now')
    was, tail = ui['keypad_alone'], Tail()
    PAD7, PAD5, ROW7 = 89, 87, 26
    with Bench() as t:
        try:
            macro('quick', 'assign', '7', t.a)
            call('/ui/keypad-keys', {'keys': 'numpad'})          # v69: this test is about the numeric block
            call('/ui/keypad-alone', {'on': True})
            check(call('/ui').get('keypad_alone') is True, 'the switch is on')
            typed = tail.press(PAD7, True); check(until(lambda: t.lines() == 1) and not typed, f'on, keypad 7: ran {t.lines()}, typed {typed}')
            typed = tail.press(PAD5, True); check(typed and t.lines() == 1, f'on, keypad 5 with no macro: typed {typed}')
            typed = tail.press(ROW7, False); check(typed and t.lines() == 1, f'on, number row 7: typed {typed}, ran {t.lines()}')
            macro('quick', 'press', '7'); check(until(lambda: t.lines() == 2), f'on, the chord still runs it: {t.lines()}')
            check(json.load(open(D + '/settings.json')).get('keypadAlone') is True, 'kept in settings.json')
            time.sleep(1)
            call('/ui/keypad-alone', {'on': False})
            typed = tail.press(PAD7, True); check(typed and t.lines() == 2, f'off, keypad 7: typed {typed}, ran {t.lines()}')
            macro('quick', 'press', '7'); check(until(lambda: t.lines() == 3), f'off, the chord runs it: {t.lines()}')
            check(json.load(open(D + '/settings.json')).get('keypadAlone') is False, 'off is kept in settings.json')
        finally:
            call('/ui/keypad-alone', {'on': was})
            if 'keypad_keys' in ui: call('/ui/keypad-keys', {'keys': ui['keypad_keys']})

if __name__ == '__main__':          # v69: test_keypad_keys.py uses its Bench and Tail
    {'version': version, 'signs': signs, 'alone': alone}[sys.argv[1]]()
    print('ALL OK' if not bad else f'{bad} FAILED'); sys.exit(1 if bad else 0)
