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
