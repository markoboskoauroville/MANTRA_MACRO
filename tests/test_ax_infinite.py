#!/usr/bin/env python3
"""test_ax_infinite.py: an element with an infinite frame must not take Macro Recorder down (v57, 23.12.2026).

v56 aborted on `macro ax-tree` of a filled Mac Cleaner list: "Invalid number value (infinite) in JSON write", an Objective-C
exception that `try?` cannot catch. This test opens its own small window (behind the others, never activated) with one element
whose accessibility frame is infinite, and reads it 3 times: each answer is ok and Macro Recorder keeps its pid.

  python3 tests/test_ax_infinite.py                              the test's own window
  python3 tests/test_ax_infinite.py --app "Mac Cleaner (Mantra)" a real app (read only)
Hold the macro-recorder lease: on a broken version this kills Macro Recorder.
"""
import json, subprocess, sys, time, urllib.error, urllib.request

URL = 'http://127.0.0.1:8829'


def fixture():
    import AppKit, Foundation
    inf = float('inf')

    class InfView(AppKit.NSView):
        def isAccessibilityElement(self): return True
        def accessibilityRole(self): return 'AXGroup'
        def accessibilityLabel(self): return 'infinite one'
        def accessibilityFrame(self): return Foundation.NSMakeRect(inf, inf, inf, inf)

    app = AppKit.NSApplication.sharedApplication()
    app.setActivationPolicy_(AppKit.NSApplicationActivationPolicyAccessory)
    w = AppKit.NSWindow.alloc().initWithContentRect_styleMask_backing_defer_(((60, 60), (220, 90)), 1, 2, False)
    w.setTitle_('ax infinite test')
    w.contentView().addSubview_(InfView.alloc().initWithFrame_(((10, 10), (100, 40))))
    w.orderBack_(None)
    print('ready', flush=True)
    AppKit.NSTimer.scheduledTimerWithTimeInterval_repeats_block_(60, False, lambda t: app.terminate_(None))
    app.run()


def pid():
    return subprocess.run(['pgrep', '-x', 'MacroRecorder'], capture_output=True, text=True).stdout.strip()


def ax(verb, body):
    req = urllib.request.Request(URL + '/ax/' + verb, data=json.dumps(body).encode(), headers={'Content-Type': 'application/json'})
    def no(c): raise ValueError('not JSON: ' + c)
    try:
        with urllib.request.urlopen(req, timeout=75) as r:
            return json.loads(r.read(), parse_constant=no)
    except urllib.error.HTTPError as e:
        return json.loads(e.read())


def count(nodes):
    return sum(1 + count(n.get('children') or []) for n in nodes)


def main():
    child = None
    if '--app' in sys.argv:
        app = sys.argv[sys.argv.index('--app') + 1]
    else:
        child = subprocess.Popen([sys.executable, __file__, '--fixture'], stdout=subprocess.PIPE, text=True)
        assert child.stdout.readline().strip() == 'ready', 'the test window did not open'
        app = 'pid:%d' % child.pid
        time.sleep(1)
    bad = 0
    try:
        before = pid()
        assert before, 'Macro Recorder is not running'
        for i in range(1, 4):
            try:
                r = ax('tree', {'app': app, 'depth': 40, 'max': 3000})
                n, why = count(r.get('tree') or []), r.get('error', '')
                text = json.dumps(r)
            except Exception as e:
                r, n, why, text = {}, 0, repr(e), ''
            time.sleep(1)
            now = pid()
            ok = bool(r.get('ok')) and n > 0 and now == before and (child is None or 'infinite one' in text)
            print('%s read %d: %d elements, Macro Recorder pid %s -> %s %s' % ('ok   ' if ok else 'FAIL ', i, n, before, now or 'GONE', why))
            if not ok:
                bad += 1
                break
    finally:
        if child:
            child.terminate()
    print('FAILED' if bad else 'ALL OK')
    return 1 if bad else 0


if __name__ == '__main__':
    if '--fixture' in sys.argv:
        fixture()
    else:
        sys.exit(main())
