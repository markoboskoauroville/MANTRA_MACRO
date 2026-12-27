#!/usr/bin/env python3
"""v69, the installed app: which keys KEYPAD takes over: NUMPAD (the numeric block) or NUMBER ROW (the digits above the letters).
  python3 tests/test_keypad_keys.py keys      both modes: made-up key events through the door /ui/keypad-event, then marked real ones
  python3 tests/test_keypad_keys.py restart   the choice is kept when the app is quit and started again
Lease macro-recorder. Two macros of the test (Bench of test_v60); quick.json, the switch, the choice and the shown macro are put back."""
import ctypes, json, subprocess, sys, time
import hands, test_v60 as T
from test_v60 import call, check, until, macro, Bench, Tail, D
PAD7, PAD5, ROW7, ROW5 = 89, 87, 26, 23
def event(code, mods=()): return call('/ui/keypad-event', {'code': code, 'mods': list(mods)}).get('taken')
def icon(want): return until(lambda: call('/ui').get('menu_icon') == want, 3)
def stored(): return json.load(open(D + '/settings.json')).get('keypadKeys')
def ready():
    ui = call('/ui')
    check('keypad_keys' in ui, 'the door gives keypad_keys')
    if 'keypad_keys' not in ui: sys.exit(1)
    if ui['unsaved'] or ui['recording'] or call('/runs')['count']: sys.exit('STOPPED: unsaved changes, a recording or a running macro: his')
    hands.hold('keypad keys')            # no other session's guard between two keys
    if ctypes.CDLL('/System/Library/Frameworks/Carbon.framework/Carbon').IsSecureEventInputEnabled(): sys.exit('STOPPED: a password field is open')
    return ui
def keys():
    ui = ready(); tail = Tail()
    with Bench() as t:
        def ran(n): return until(lambda: t.lines() == n, 3) and (time.sleep(0.6) or t.lines() == n)
        try:
            macro('quick', 'assign', '7', t.a)
            call('/ui/keypad-alone', {'on': True})
            r = call('/ui/keypad-keys', {'keys': 'numpad'}); check(r.get('ok') and stored() == 'numpad', 'NUMPAD chosen and stored')
            check(event(PAD7) is True and ran(1), f'NUMPAD: keypad 7 runs its macro ({t.lines()})')
            check(event(ROW7) is False and event(PAD5) is False and ran(1), 'NUMPAD: the digit 7 types, the empty keypad 5 types')
            check(icon('circle.grid.3x3.fill'), 'NUMPAD: the menu-bar icon is the keypad')
            r = call('/ui/keypad-keys', {'keys': 'row'}); check(r.get('ok') and stored() == 'row', 'NUMBER ROW chosen and stored')
            check(event(ROW7) is True and ran(2), f'NUMBER ROW: the digit 7 runs its macro ({t.lines()})')
            check(event(PAD7) is False and ran(2), 'NUMBER ROW: the keypad types')
            check(event(ROW5) is True and ran(2), 'NUMBER ROW: an empty digit does not type either, and runs nothing')
            check(event(ROW7, ['shift']) is False and event(ROW7, ['cmd']) is False and ran(2), 'NUMBER ROW: the signs over the digits and the shortcuts stay')
            check(event(0) is False, 'NUMBER ROW: a letter types')
            check(icon('circle.grid.3x3.fill'), f"NUMBER ROW: the same menu-bar icon, the dots (v70) ({call('/ui').get('menu_icon')})")
            typed = tail.press(ROW7, False); check(not typed and ran(3), f'NUMBER ROW, a real key event: digit 7 ran ({t.lines()}), typed {typed}')
            typed = tail.press(PAD7, True); check(typed and ran(3), f'NUMBER ROW, a real key event: keypad 7 typed {typed}')
            macro('quick', 'press', '7', 'row'); check(ran(4), f'the chord still runs it ({t.lines()})')
            check(call('/ui/keypad-keys', {'keys': 'nonsense'}).get('ok') is False and stored() == 'row', 'a wrong word changes nothing')
            call('/ui/keypad-alone', {'on': False})
            check(event(ROW7) is False and event(PAD7) is False and ran(4), 'KEYPAD off: both type')
            check(icon('circle.grid.3x3.fill') and stored() == 'row', 'KEYPAD off: the same icon, the choice is remembered')
        finally:
            call('/ui/keypad-keys', {'keys': ui['keypad_keys']}); call('/ui/keypad-alone', {'on': ui['keypad_alone']})
def restart():
    ui = ready(); app = 'community.auroville.macrorecorder'
    def again():
        old = subprocess.run(['pgrep', '-x', 'MacroRecorder'], capture_output=True, text=True).stdout.split()
        subprocess.run(['osascript', '-e', f'quit app id "{app}"'], capture_output=True)
        until(lambda: subprocess.run(['pgrep', '-x', 'MacroRecorder'], capture_output=True).returncode != 0, 10)
        # just after a quit macOS may refuse to open it (error -600, 27.12.2026): asked again until it runs
        until(lambda: subprocess.run(['open', '-g', '-a', T.APP, '--args', '--login'], capture_output=True).returncode == 0 or time.sleep(0.5), 15)
        def up():
            try: return call('/ui').get('ok')
            except Exception: return False
        until(up, 20)
        return subprocess.run(['pgrep', '-x', 'MacroRecorder'], capture_output=True, text=True).stdout.split() not in (old, [])
    try:
        call('/ui/keypad-alone', {'on': True}); call('/ui/keypad-keys', {'keys': 'row'})
        check(again(), 'the app was quit and started'); n = call('/ui')
        check(n.get('keypad_keys') == 'row' and n.get('keypad_alone') is True, f"after the restart: {n.get('keypad_keys')}, on {n.get('keypad_alone')}")
        check(event(ROW5) is True and event(PAD5) is False, 'and the keys follow it at once')
    finally:
        call('/ui/keypad-keys', {'keys': ui['keypad_keys']}); call('/ui/keypad-alone', {'on': ui['keypad_alone']})
{'keys': keys, 'restart': restart}[sys.argv[1]]()
print('ALL OK' if not T.bad else f'{T.bad} FAILED'); sys.exit(1 if T.bad else 0)
