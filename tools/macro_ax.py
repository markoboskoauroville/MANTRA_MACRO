#!/usr/bin/env python3
"""macro_ax: the accessibility-first client of Macro Recorder (Mantra) v51 (13.12.2026). docs/AX_API.md has every verb.

Marko, 13.12.2026: "Instead of clicking on the windows and doing it in a primitive way, it uses accessibility to do its tasks.
Especially through API calls, you should be able to control any app through macro recorder accessibility feature."

The app answers on http://127.0.0.1:8829/ax/<verb> (JSON). This module is the Python client and the `macro ax-*` verbs:

    macro ax-apps [--all]                                   running apps
    macro ax-windows "<app>"                                its windows (ref wN, title, frame, main, minimized, fullscreen)
    macro ax-tree "<app>" [query] [--window W] [--depth N] [--max N] [--menus] [--flat]
    macro ax-find "<app>" [query] [--role R] [--title T] [--label L] [--id I] [--value V] [--exact] [--index N] [--window W] [--menus] [--limit N]
    macro ax-get "<app>" [query] [--attr NAME]              every attribute (or one), settable ones, actions
    macro ax-do "<app>" <action> [query] [--no-fallback] [--fallback click|ocr]      AXPress, AXShowMenu, AXIncrement, ...
    macro ax-click "<app>" [query]                          = ax-do AXPress (AX first, frame click, OCR last)
    macro ax-set "<app>" <value> [query] [--attr AXValue]   a text, slider, check box, AXFocused, AXSelected, ...
    macro ax-focus "<app>" [query]                          its app in front, the element focused (takes the guard)
    macro ax-type "<app>" "<text>" [query] [--mode insert|replace|append] [--no-keys]
    macro ax-menu "<app>" ["File > Export > PNG"] [--extras|--no-extras] [--list]
    macro ax-window "<app>" <raise|focus|move|resize|frame|minimize|unminimize|fullscreen|exit-fullscreen|toggle-fullscreen|close|zoom|list>
                    [--window W] [--x X] [--y Y] [--w W] [--h H]
    macro ax-wait "<app>" [query] [--until appears|disappears|value|enabled|focused] [--equals V] [--timeout S]
    macro ax-observe "<app>" [query] [--seconds S] [--notes AXValueChanged,AXWindowCreated] [--first]
    macro ax-focused                                        the focused app, window and element
    macro ax-at <x> <y>                                     the element under a screen point
    macro spotlight <x,y,w,h | App | "App|window=1" | "App|query" | off> [--caption C] [--estimate N] [--step S]

A query is a plain label ("Save"), "role=button&title=Save&index=2", "#identifier" or "ref:w0/3/1" (refs come back from
find/tree; give the query too and a stale ref is found again). Add --json for the raw answer.

THE GUARD. Pure AX reads and AX actions run without it (no pointer moves, no focus change). These take it (the Dispatcher
keyboard lease, Marko first, his idle moment, the spotlight with its 2 s notice): ax-focus, ax-menu, ax-window raise/focus/
fullscreen/close/minimize/unminimize/zoom, ax-set of AXFocused/AXMain/AXFrontmost, and every fallback (a frame click, OCR,
keys). A fallback is tried only after the pure AX answer said needs_input. AX_GUARD=0 skips the guard (tests only).
--estimate N gives the spotlight's corner clock its countdown.
Exit codes: 0 ok, 1 failed, 2 usage, 3 Macro Recorder not running, 4 wait timed out, 5 refused (WhatsApp app, password
field, permission dialog), 130 Marko took over.

Python:
    sys.path.insert(0, os.path.expanduser('~/Developer/MANTRA_MACRO/tools')); import macro_ax as ax
    ax.find('TextEdit', role='button', title='Save'); ax.click('Calculator', '#Seven'); ax.menu('TextEdit', 'File > New')
"""
import json, os, sys, urllib.error, urllib.request

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
URL = os.environ.get('MACRO_URL', 'http://127.0.0.1:8829')
FOCUS_OPS = {'raise', 'focus', 'activate', 'fullscreen', 'exit-fullscreen', 'toggle-fullscreen', 'close', 'minimize',
             'unminimize', 'restore', 'zoom'}
FOCUS_ATTRS = {'AXFocused', 'AXMain', 'AXFrontmost', 'focused', 'main', 'frontmost'}


class NotRunning(Exception):
    pass


def call(verb, _http=30, **body):
    """POST /ax/<verb> with the body; returns the answer dict (ok false on errors, never raises for HTTP codes)."""
    body = {k: v for k, v in body.items() if v is not None}
    data = json.dumps(body).encode()
    path = '/spotlight' if verb == 'spotlight' else '/ax/' + verb
    req = urllib.request.Request(URL + path, data=data, method='POST', headers={'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=_http) as r:
            out = json.loads(r.read() or b'{}')
            out.setdefault('_status', r.status)
            return out
    except urllib.error.HTTPError as e:
        try:
            out = json.loads(e.read() or b'{}')
        except Exception:
            out = {'ok': False, 'error': 'HTTP %s' % e.code}
        out['_status'] = e.code
        return out
    except (urllib.error.URLError, ConnectionError) as e:
        raise NotRunning('Macro Recorder (Mantra) is not answering on %s (%s); v51 or later is needed for /ax' % (URL, e))


def _guarded(what, fn, restore=True, spot=None):
    """run fn() under the one guard (the spotlight, the Dispatcher keyboard lease); AX_GUARD=0 runs it bare.
    spot: where the spotlight's hole sits during the 2 s notice ("App|query", "App|window=..."), before the action moves it."""
    if os.environ.get('AX_GUARD', '1') == '0' or os.environ.get('GUARD') == '0':
        return fn()
    import guard
    old = os.environ.get('GUARD_SPOTLIGHT')
    if spot and not old:
        os.environ['GUARD_SPOTLIGHT'] = spot
    try:
        with guard.held(what, seconds=int(os.environ.get('GUARD_ESTIMATE') or 30), restore=restore):
            return fn()
    finally:
        if spot and not old:
            os.environ.pop('GUARD_SPOTLIGHT', None)


def _spot(app, query=None, ref=None, window=None):
    if ref:
        return '%s|ref:%s' % (app, ref)
    if query:
        return '%s|%s' % (app, query)
    if window is not None:
        return '%s|window=%s' % (app, window)
    return app


def _q(query=None, **kw):
    b = dict(kw)
    if query:
        b['q'] = query
    return b


# MARK: reads (no guard)

def apps(all=False):
    return call('apps', all=all)


def windows(app):
    return call('windows', app=app)


def tree(app, query=None, **kw):
    return call('tree', _http=70, app=app, **_q(query, **kw))


def find(app, query=None, **kw):
    return call('find', app=app, **_q(query, **kw))


def attr(app, query=None, name=None, **kw):
    return call('attr', app=app, name=name, **_q(query, **kw))


def focused():
    return call('focused')


def at(x, y):
    return call('at', x=x, y=y)


def wait(app, query=None, until='appears', timeout=10, **kw):
    return call('wait', _http=float(timeout) + 15, app=app, until=until, **_q(query, timeout=timeout, **kw))


def observe(app, query=None, seconds=5, notifications=None, first=False, **kw):
    return call('observe', _http=float(seconds) + 15, app=app, seconds=seconds, notifications=notifications, first=first, **_q(query, **kw))


# MARK: actions: AX first; a fallback only after the AX answer says needs_input, and then under the guard

def act(app, action='AXPress', query=None, fallback='ocr', **kw):
    """fallback: 'none' (AX only), 'click' (+ a click at the element's own frame centre), 'ocr' (+ its words on screen)"""
    body = _q(query, app=app, action=action, **kw)
    r = call('act', fallback='none', **body)
    if r.get('ok') or not r.get('needs_input') or fallback == 'none':
        return r
    if r.get('next') == 'ocr' and fallback != 'ocr':
        return r
    ref = (r.get('element') or {}).get('ref')
    return _guarded('AX %s in %s (fallback)' % (action, app), lambda: call('act', fallback=fallback, **body),
                    spot=_spot(app, ref=ref) if ref else None)


def click(app, query=None, fallback='ocr', **kw):
    return act(app, 'AXPress', query, fallback, **kw)


def set_value(app, value, query=None, attribute='AXValue', **kw):
    body = _q(query, app=app, value=value, attribute=attribute, **kw)
    if attribute in FOCUS_ATTRS:
        return _guarded('AX set %s in %s' % (attribute, app), lambda: call('set', **body), restore=False, spot=_spot(app, query))
    return call('set', **body)


def focus(app, query=None, **kw):
    body = _q(query, app=app, **kw)
    return _guarded('AX focus in %s' % app, lambda: call('focus', **body), restore=False, spot=_spot(app, query))


def type_text(app, text, query=None, mode='insert', keys=True, **kw):
    body = _q(query, app=app, text=text, mode=mode, **kw)
    r = call('type', fallback='none', **body)
    if r.get('ok') or not r.get('needs_input') or not keys:
        return r
    ref = (r.get('element') or {}).get('ref')
    return _guarded('AX type into %s (keys)' % app, lambda: call('type', fallback='keys', **body), spot=_spot(app, query, ref))


def menu(app, path=None, extras=None, list=False):
    if not path or list:
        return call('menu', app=app, path=path, extras=extras, list=list or None)
    return _guarded('menu %s > %s' % (app, path), lambda: call('menu', app=app, path=path, extras=extras))


def window(app, op, window=None, **xywh):
    body = dict(app=app, op=op, window=window, **xywh)
    if op in FOCUS_OPS:
        return _guarded('window %s: %s' % (op, app), lambda: call('window', **body), restore=op not in ('focus', 'activate'),
                        spot=_spot(app, window=window if window is not None else 0))
    return call('window', **body)


def spotlight(target, caption=None, estimate=None, step=None):
    import guard
    return guard.spotlight(target, caption, estimate, step)


# MARK: the CLI

def _opt(a, name, default=None, flag=False):
    if name in a:
        i = a.index(name)
        if flag:
            a.pop(i)
            return True
        v = a[i + 1]
        del a[i:i + 2]
        return v
    return False if flag else default


def _num(v):
    if v is None:
        return None
    try:
        return int(v)
    except ValueError:
        try:
            return float(v)
        except ValueError:
            return v


def _query_opts(a):
    q = {}
    for flag, key in (('--role', 'role'), ('--subrole', 'subrole'), ('--title', 'title'), ('--label', 'label'),
                      ('--id', 'identifier'), ('--value', 'value'), ('--description', 'description'), ('--ref', 'ref'),
                      ('--within', 'within')):
        v = _opt(a, flag)
        if v:
            q[key] = v
    for flag, key in (('--index', 'index'), ('--window', 'window'), ('--depth', 'depth'), ('--max', 'max'), ('--limit', 'limit')):
        v = _opt(a, flag)
        if v is not None and v is not False:
            q[key] = _num(v)
    if _opt(a, '--exact', flag=True):
        q['exact'] = True
    if _opt(a, '--menus', flag=True):
        q['menus'] = True
    if _opt(a, '--focused', flag=True):
        q['focused'] = True
    return q


def _line(e):
    f = e.get('frame') or {}
    words = ' '.join('%s=%r' % (k, e[k]) for k in ('title', 'description', 'identifier', 'value') if e.get(k) not in (None, ''))
    fr = ' @%d,%d %dx%d' % (f.get('x', 0), f.get('y', 0), f.get('w', 0), f.get('h', 0)) if f else ''
    flags = ('' if e.get('enabled', True) else ' (disabled)') + (' (secure)' if e.get('secure') else '')
    return '%-14s %-22s %s%s%s' % (e.get('ref', ''), e.get('role', ''), words, fr, flags)


def _print_tree(nodes, depth=0):
    for n in nodes:
        print('  ' * depth + _line(n) + ('  …+%d' % n['more'] if n.get('more') else ''))
        _print_tree(n.get('children') or [], depth + 1)


def _exit(r):
    if r.get('ok'):
        return 0
    s = r.get('_status')
    if s == 403:
        return 5
    if r.get('timeout') or s == 408:
        return 4
    return 1


def main(argv):
    a = list(argv)
    if not a or a[0] in ('-h', '--help', 'help'):
        print(__doc__)
        return 0
    verb = a.pop(0)
    if verb.startswith('ax-'):
        verb = verb[3:]
    if verb in ('help', '-h', '--help'):
        print(__doc__)
        return 0
    as_json = _opt(a, '--json', flag=True)
    est = _opt(a, '--estimate')
    if est:
        os.environ['GUARD_ESTIMATE'] = str(est)
    try:
        if verb == 'apps':
            r = apps(all=_opt(a, '--all', flag=True))
            if not as_json and r.get('ok'):
                for x in r['apps']:
                    print('%-6s %-32s %s%s' % (x['pid'], x['name'], x['bundle'], '  (front)' if x.get('front') else ''))
                return 0
        elif verb == 'focused':
            r = focused()
        elif verb == 'at':
            if len(a) < 2:
                print('usage: macro ax-at <x> <y>', file=sys.stderr)
                return 2
            r = at(float(a[0]), float(a[1]))
        elif verb == 'spotlight':
            cap, step = _opt(a, '--caption'), _opt(a, '--step')
            r = spotlight(' '.join(a), cap, est, step)
        else:
            if not a:
                print('usage: macro ax-%s "<app>" ... (macro ax-help)' % verb, file=sys.stderr)
                return 2
            app = a.pop(0)
            q = _query_opts(a)
            if verb == 'windows':
                r = windows(app)
                if not as_json and r.get('ok'):
                    for w in r['windows']:
                        f = w.get('frame') or {}
                        print('%-4s %-40s @%d,%d %dx%d%s%s' % (w['ref'], w['title'][:40], f.get('x', 0), f.get('y', 0), f.get('w', 0), f.get('h', 0),
                                                            ' main' if w.get('main') else '', ' minimized' if w.get('minimized') else ''))
                    return 0
            elif verb == 'tree':
                flat = _opt(a, '--flat', flag=True)
                r = tree(app, a[0] if a else None, flat=flat or None, **q)
                if not as_json and r.get('ok'):
                    if flat:
                        for n in r['nodes']:
                            print('  ' * n.get('depth', 0) + _line(n))
                    else:
                        _print_tree(r['tree'])
                    if r.get('truncated'):
                        print('(truncated: --depth / --max)')
                    return 0
            elif verb == 'find':
                r = find(app, a[0] if a else None, **q)
                if not as_json and r.get('ok'):
                    for m in r['matches']:
                        print(_line(m))
                    return 0
            elif verb in ('get', 'attr'):
                r = attr(app, a[0] if a else None, name=_opt(a, '--attr'), **q)
            elif verb in ('do', 'act', 'click', 'press'):
                action = 'AXPress' if verb in ('click', 'press') else (a.pop(0) if a else 'AXPress')
                fb = 'none' if _opt(a, '--no-fallback', flag=True) else (_opt(a, '--fallback') or 'ocr')
                r = act(app, action, a[0] if a else None, fb, **q)
            elif verb == 'set':
                if not a:
                    print('usage: macro ax-set "<app>" <value> [query] [--attr AXValue]', file=sys.stderr)
                    return 2
                raw = a.pop(0)
                val = {'true': True, 'false': False}.get(raw.lower(), raw)
                r = set_value(app, val, a[0] if a else None, _opt(a, '--attr') or 'AXValue', **q)
            elif verb == 'focus':
                r = focus(app, a[0] if a else None, **q)
            elif verb == 'type':
                if not a:
                    print('usage: macro ax-type "<app>" "<text>" [query] [--mode insert|replace|append] [--no-keys]', file=sys.stderr)
                    return 2
                text = a.pop(0)
                mode = _opt(a, '--mode') or 'insert'
                keys = not _opt(a, '--no-keys', flag=True)
                r = type_text(app, text, a[0] if a else None, mode, keys, **q)
            elif verb == 'menu':
                ex = True if _opt(a, '--extras', flag=True) else (False if _opt(a, '--no-extras', flag=True) else None)
                lst = _opt(a, '--list', flag=True)
                r = menu(app, a[0] if a else None, ex, lst)
                if not as_json and r.get('ok') and not r.get('pressed'):
                    for kind in ('menu-bar', 'status-item', 'items'):
                        for it in r.get(kind) or []:
                            print('%s%s%s%s' % (it['title'], ' ▸' if it.get('submenu') else '', '' if it.get('enabled', True) else ' (disabled)',
                                                '  ⌘' + it['key'] if it.get('key') else ''))
                    return 0
            elif verb == 'window':
                op = a.pop(0) if a else 'list'
                xy = {k: _num(_opt(a, '--' + k)) for k in ('x', 'y', 'w', 'h')}
                xy = {k: v for k, v in xy.items() if v is not None and v is not False}
                r = window(app, op, q.get('window'), **xy)
            elif verb == 'wait':
                until = _opt(a, '--until') or 'appears'
                eq = _opt(a, '--equals')
                t = float(_opt(a, '--timeout') or 10)
                r = wait(app, a[0] if a else None, until, t, equals=eq or None, **q)
            elif verb == 'observe':
                notes = _opt(a, '--notes')
                r = observe(app, a[0] if a else None, float(_opt(a, '--seconds') or 5),
                            notes.split(',') if notes else None, _opt(a, '--first', flag=True), **q)
            else:
                print('no verb ax-%s (macro ax-help)' % verb, file=sys.stderr)
                return 2
    except NotRunning as e:
        print(str(e), file=sys.stderr)
        return 3
    except Exception as e:
        if type(e).__name__ == 'Overridden':
            print('ABORTED: Marko took over: ' + str(e), file=sys.stderr)
            return 130
        if type(e).__name__ == 'Unavailable':
            print('guard not held: ' + str(e), file=sys.stderr)
            return 3
        raise
    if as_json or not r.get('ok') or verb in ('focused', 'at', 'get', 'attr', 'observe', 'spotlight'):
        out = dict(r)
        out.pop('_status', None)
        print(json.dumps(out, ensure_ascii=False, indent=None if as_json else 1))
    else:
        bits = ['ok']
        for k in ('route', 'pressed', 'op', 'until', 'waited', 'attribute', 'verified'):
            if k in r:
                bits.append('%s=%s' % (k, r[k]))
        if 'read_back' in r:
            bits.append('read_back=%r' % (r['read_back'],))
        if r.get('element'):
            bits.append('· ' + _line(r['element']).strip())
        print(' '.join(bits))
    return _exit(r)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
