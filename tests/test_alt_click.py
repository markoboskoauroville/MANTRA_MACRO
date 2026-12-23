#!/usr/bin/env python3
"""test_alt_click.py: a modifier on a macro's click reaches Blender (v58, 23.12.2026, MR-ALT).

Blender takes its modifiers from real modifier key events, not from the flags on the mouse event. This test opens its own
factory Blender window that writes every left press with event.alt, runs three scripts through Macro Recorder and reads the file.

  guard run --what "Alt+click test" --estimate 30 -- python3 tests/test_alt_click.py
It takes the mouse: hold the macro-recorder lease.
"""
import json, os, subprocess, sys, tempfile, time, urllib.request

URL = 'http://127.0.0.1:8829'
BLENDER = '/Applications/Blender.app/Contents/MacOS/Blender'
LOGGER = r'''
import bpy, sys
OUT = sys.argv[sys.argv.index('--') + 1]
bpy.context.preferences.view.show_splash = False

class Log(bpy.types.Operator):
    bl_idname = 'wm.alt_click_log'
    bl_label = 'log'
    def modal(self, context, e):
        if e.type == 'LEFTMOUSE' and e.value == 'PRESS':
            with open(OUT, 'a') as f:
                f.write('alt=%d\n' % e.alt)
        return {'PASS_THROUGH'}
    def invoke(self, context, e):
        context.window_manager.modal_handler_add(self)
        with open(OUT, 'a') as f:
            f.write('ready %d %d\n' % (context.window.width, context.window.height))
        return {'RUNNING_MODAL'}

bpy.utils.register_class(Log)

def start():
    w = bpy.context.window_manager.windows[0]
    with bpy.context.temp_override(window=w):
        bpy.ops.wm.alt_click_log('INVOKE_DEFAULT')

bpy.app.timers.register(start, first_interval=1.5)
'''

CASES = [  # name, script, what Blender must see
    ('held {Alt down} + Click', 'Send "{Alt down}"\nSleep 200\nClick %d, %d\nSleep 200\nSend "{Alt up}"', 1),
    ('held, no Sleep between', 'Send "{Alt down}"\nClick %d, %d\nSend "{Alt up}"', 1),
    ('Send "!{Click x y}"', 'Send "!{Click %d %d}"', 1),
    ('plain Click after them', 'Click %d, %d', 0),
]


def lines(path):
    return open(path).read().split('\n')[:-1] if os.path.exists(path) else []


def window_frame(pid):
    import Quartz
    for w in Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionOnScreenOnly, 0):
        if w['kCGWindowOwnerPID'] == pid and w['kCGWindowLayer'] == 0:
            return w['kCGWindowBounds']


def main():
    tmp = tempfile.mkdtemp()
    log, py = os.path.join(tmp, 'log.txt'), os.path.join(tmp, 'logger.py')
    open(py, 'w').write(LOGGER)
    blender = subprocess.Popen([BLENDER, '--factory-startup', '-p', '200', '200', '900', '700', '--python', py, '--', log],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    bad = 0
    try:
        for _ in range(100):
            if lines(log):
                break
            time.sleep(0.3)
        assert lines(log), 'the Blender logger did not start'
        time.sleep(1)
        b = window_frame(blender.pid)
        assert b, 'no Blender window on screen'
        x, y = int(b['X'] + b['Width'] * 0.4), int(b['Y'] + b['Height'] * 0.4)
        for name, script, want in CASES:
            before = len(lines(log))
            body = json.dumps({'name': 'alt click test', 'script': script % (x, y)}).encode()
            urllib.request.urlopen(urllib.request.Request(URL + '/run', data=body, headers={'Content-Type': 'application/json'}), timeout=20).read()
            time.sleep(2.5)
            got = lines(log)[before:]
            ok = got == ['alt=%d' % want]
            bad += not ok
            print('%s %-28s Blender saw %s, wanted alt=%d' % ('ok   ' if ok else 'FAIL ', name, got or 'nothing', want))
    finally:
        blender.terminate()
    print('FAILED' if bad else 'ALL OK')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
