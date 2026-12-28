"""hands.py: a live test that posts keys holds the Dispatcher's `keyboard` lease from its first key to its end.

Why (measured 27.12.2026, test_keypad_keys at 22:51): the lease macro-recorder does not keep another session's input guard away. A
guard came on between two keys of the test: it held the posted 7 as if Marko had typed it and replayed it into Firefox, and the
chord after it ran nothing, since no quick key starts while the input lock is held. That is how the app has to work. Every guard
asks for the lease `keyboard` first (tools/guard.py), so whoever holds it is alone; this is the guard's own code for it."""
import atexit, os, sys, threading, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import guard

def hold(what):
    me = f'livetest-{os.getpid()}'
    try: token = guard._keyboard_lease(me, os.getpid(), 'live test: ' + what, False)      # waits its turn; nothing to do when this session holds it
    except guard.Unavailable as e: sys.exit(f'STOPPED: {e}')
    atexit.register(guard._keyboard_release, me, True)
    def keep():                                                                   # the lease lives 90 s; a test may wait for his still moment
        import dispatchclient as dc
        while True:
            time.sleep(30)
            try: dc.renew(token, 90)
            except Exception: pass
    if token: threading.Thread(target=keep, daemon=True).start()
    end = time.time() + 15                                                        # a macro of his may hold the lock without a guard
    while guard.status().get('lock') == 'on':
        if time.time() > end: sys.exit('STOPPED: the input lock is held')
        time.sleep(0.2)

def theirs(path):
    """a macro another program writes whenever it likes. Mantra Workflow rewrote one at 23:51:40, inside a test that compares his files,
    and BEFORE it asked for the lease macro-recorder: that is no fault of the recorder, so such a file is not compared."""
    return os.path.basename(path).startswith('Mantra Workflow - ')

# --- his player (v76) ---
DIR = os.path.expanduser('~/.mantra_macro')

def _door(path, body=None):
    import json, urllib.error, urllib.request
    r = urllib.request.Request('http://127.0.0.1:8829' + path, None if body is None else json.dumps(body).encode(), {'Content-Type': 'application/json'})
    try: return json.load(urllib.request.urlopen(r, timeout=8))
    except urllib.error.HTTPError as e: return json.loads(e.read() or b'{}')

def player():
    """what stands in his player (a macro, an unsaved row of the recorded list, or nothing), and KEYPAD. Asked before the first step of a live test."""
    import json
    s, u = json.load(open(DIR + '/settings.json', encoding='utf-8')), _door('/ui')          # 'Untitled Macro N' is the app's own offer, not a name he gave
    held = s.get('current') or s.get('historyRow')          # their name is theirs; a window not drawn yet reads it empty
    return {'macro': s.get('current'), 'row': s.get('historyRow'), 'name': '' if held or u['name'].startswith('Untitled Macro ') else u['name'], 'keypad_alone': u['keypad_alone'], 'keypad_keys': u['keypad_keys']}

def keep():
    """player(), and it is put back when the test ends however it ends, also when its own cleanup fails"""
    was = player(); atexit.register(put_back, was)
    return was

def put_back(was):
    """puts that back, an EMPTY player too, and returns what is still different ({} = all back)"""
    now = player()
    if now['keypad_keys'] != was['keypad_keys']: _door('/ui/keypad-keys', {'keys': was['keypad_keys']})
    if now['keypad_alone'] != was['keypad_alone']: _door('/ui/keypad-alone', {'on': was['keypad_alone']})
    if (now['macro'], now['row']) != (was['macro'], was['row']) or now['name'] != was['name']:
        if was['macro']: _door('/ui/library-open', {'macro': was['macro']})
        elif was['row']: _door('/history/open', {'id': was['row']})
        else: _door('/ui/new', {})
    end = time.time() + 4
    while (now := player()) != was and time.time() < end: time.sleep(0.2)
    return {k: (was[k], now[k]) for k in was if was[k] != now[k]}
