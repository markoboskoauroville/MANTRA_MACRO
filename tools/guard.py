#!/usr/bin/env python3
"""guard: the ONE input guard between Marko and every automation on this Mac (v27 14.11.2026, LEASE since v34 25.11.2026).

Marko, 14.11.2026: "this guard should be available for any action happening by Claude or any of my star apps so when
it's running, I'm not writing in the other parts of my computer when I don't want to write. When you finish, I want to
have it back." Marko, 25.11.2026: "I see you have finished the task and I still cannot use my computer for a long time.
... you are forgetting to block my inputs while you are working and bringing back when you are not working so we can
share the same computer."

The guard is Macro Recorder (Mantra)'s input lock, 127.0.0.1:8829 (MANTRA_MACRO app/Lock.swift + Guard.swift). While held,
his keys and clicks are swallowed (the bar at the bottom of every screen: CLAUDE · yours in N s · max · what · TAKE OVER),
his keys are kept; when it lifts his app, window, field and caret come back and his keys are replayed there (never ⌘⇥ or
other shortcuts; keys typed after an app switch go to the clipboard); clicks are written down (`guard last`, `guard log`).

HOLD IT PER BURST, NOT WHILE THINKING. The hold is a LEASE: every guarded step renews it; 4 s without one and the Mac is
his again by itself; the next guarded step takes it again (after his 1.5 s still moment, at most 6 s). One lease lasts at
most 60 s, renewed once while busy, never more than 90 s. It also drops at once when the holder's process is gone, on
`guard end`, ⌃⌥⌘Esc, the bar's STOP held 3 s, or `guard release-all`.
v46 (5.12.2026, Marko: "It needs to do its work without me ever stopping it"): a stray key or click never ends it; Escape
does nothing (unless the holder asks with esc_hold). --max-hold N (or GUARD_MAX_HOLD=N): the holder's own watchdog,
one lease never renewed, 300 s ceiling. The lock never engages on the lock screen or over Secure Input (status: refused).

    guard run [--what "<what>"] [--seconds N] [--max-hold N] [--no-restore] [--estimate N] [--spotlight T] [--no-dim] [--tutorial] -- <command> [args]
                                                    one command, held while it runs
    guard spotlight <x,y,w,h | App | App|window=1 | App|<query> | off> [--caption C] [--estimate N] [--step S]   (v51)
    guard estimate <seconds> [--step "step 3 of 7"] the corner clock's new estimate, counted from now (v51)
  v51 THE SPOTLIGHT: every hold darkens every screen (0.4 s fade), waits 2 s so Marko notices, then the first action runs;
  the hole follows the AX element / click / window worked on; ELAPSED and REMAINING (≈ end time) in the lower right corner.
  Always pass --estimate N (seconds) so the countdown is honest. --no-dim (GUARD_DIM=0) only for very short invisible jobs.
  v55 THE TUTORIAL LOOK (Marko, 22.12.2026: "a circle around the mouse, red circle and that's it ... I'm blocked from touching
  the screen, but it's not blacked out"): --tutorial on begin|run, or GUARD_TUTORIAL=1 for everything a shell starts (also
  `macro do|run`): his keys and clicks blocked as always, the bar stays, NO dark and no 2 s wait, a red ring follows the
  pointer and pulses at each click. A lease that lapsed starts again in the look of the NEXT call: export GUARD_TUTORIAL=1
  for a whole lesson. The look of the outer hold wins; `guard spotlight` is refused during it. status: look.
    guard begin "<what>" [--seconds N] [--idle S] [--max-hold N] [--tutorial]   a sequence: begin, then each step (macro do, guard run, ...), then end
    guard ping                                      the holder is still working (renews the lease; rarely needed)
    guard end [--linger MS]                         give it back now (MS at most the 4 s idle)
    guard release-all                               FAILSAFE: everything released, even a wedged lock (kills and restarts
                                                    Macro Recorder if it does not answer in 2 s)
    guard status | last | log [N] | wait-idle [S]   read only
  HE DICTATES (VG3, 25.12.2026): a guard does not begin while Vox records or writes; it waits until the text is written, at most 120 s
  (GUARD_VOX_MAX=N; GUARD_VOX=0 = no wait, only for tests of Vox itself). A step inside a held guard never waits.
  WHERE MARKO IS: check where Marko is at start and before every action; a miss = stop. (22.12.2026, MACRO_SKILLS tools/where.py; `macro expect --help`): --expect "app=DaVinci Resolve; page=color;
  window=Koncert" (or once per session: macro expect "..."): checked before the guard is taken, at every step, after the
  command, and app + page while it runs. Not so = nothing is done (or the command is stopped), exit 7, "expected X, found Y".
  His page is never switched back. Without an expectation nothing stops: `guard begin|run` only say where he is.
  At the start (not for a step inside a held guard) both print "guard: Marko is at: app · window · picture <file>".
Exit codes: 7 WHERE: another place than expected, stopped; 0 held / given back / done; 130 ABORTED (Marko took over: TAKE OVER, Escape, the Mac is his until he gives it
back); 3 no guard (Macro Recorder not running, no Accessibility); 4 still queued behind another holder after 180 s.
Messages on stderr say which: "guard: held", "guard: queued behind X (position N)", "guard: released", "guard: ABORTED".
Env: GUARD_BAR=0 (v77) no bar at the bottom, for a holder that itself shows him how to stop (TakeOver's plate); GUARD_OWNER (who holds it; default the Claude Code process above), GUARD=0 runs the command unguarded.

Python:  sys.path.insert(0, os.path.expanduser('~/Developer/MANTRA_MACRO/tools')); import guard
         with guard.held("WhatsApp draft"):  ...      # renews itself while the block runs; raises guard.Overridden on TAKE OVER
         guard.run(["cliclick", "c:100,200"], "click Save")   # = guard run, returns the exit code (130 = aborted)
Shell wrappers: `guard run -- <cmd>`; tools/guarded <cmd> is the same in one word.
"""
import json, os, re, signal, subprocess, sys, threading, time, urllib.request

URL = os.environ.get('GUARD_URL', 'http://127.0.0.1:8829')
IDLE_S = float(os.environ.get('GUARD_IDLE', '1.5'))
IDLE_MAX_S = float(os.environ.get('GUARD_IDLE_MAX', '6'))
QUEUE_MAX_S = float(os.environ.get('GUARD_QUEUE_MAX', '180'))
LEASE_IDLE_S = float(os.environ.get('GUARD_LEASE_IDLE', '4'))     # v34: the app drops the lease after this long idle
VOX_URL = os.environ.get('GUARD_VOX_URL', 'http://127.0.0.1:8865')
VOX_MAX_S = float(os.environ.get('GUARD_VOX_MAX', '120'))         # longest wait for a take: see wait_vox
VOX_CALM_S = 1.0                                                  # Vox says idle a moment BEFORE it pastes: idle this long = written
PING_S = 1.0                                                      # held() / run ping this often while their work runs
APP = 'Macro Recorder (Mantra)'


class Overridden(Exception):
    """Marko pressed TAKE OVER (or held Escape): stop touching the Mac. CLI exit 130."""


class Unavailable(Exception):
    """Macro Recorder is not running / has no Accessibility: NOTHING is guarded."""


class Misplaced(Exception):
    """Marko is not where the holder expected him (app, page, window): nothing was done. Never "run it unguarded" on this."""


def _where():
    """the one place check (MACRO_SKILLS/tools/where.py), or None where that repository is not installed"""
    p = os.path.expanduser('~/Developer/MACRO_SKILLS/tools')
    if p not in sys.path:
        sys.path.append(p)
    try:
        import where
        return where
    except ImportError:
        return None


def _place(what, o, when, keys=None):
    w = _where()
    if w is None:
        if os.environ.get('GUARD_EXPECT'):
            raise Misplaced('an expectation is set but MACRO_SKILLS/tools/where.py is missing: not checked, not done')
        return None
    return w.guard_check(what, o, when, **({'keys': keys} if keys else {}))


def _here(o):
    """where Marko is, with his window's picture: asked at the START of a `guard begin|run`, before the screen goes dark.
    None for a step inside a held guard, or with the check switched off (MACRO_WHERE=0: `macro run|do` has said it already)."""
    w = _where()
    if w is None or w.off() or os.environ.get('MACRO_WHERE') == '0':
        return None
    st = status()
    if st.get('lock') == 'unreachable' or (st.get('lock') == 'on' and st.get('owner') == o):
        return None
    try:
        return w.here()
    except Exception as e:                             # saying where he is never stops the guard
        return 'Marko is at: not readable (%s)' % type(e).__name__


def _say(msg, quiet=False):
    if not quiet:
        print('guard: ' + msg, file=sys.stderr, flush=True)


def _call(method, path, body=None, timeout=3):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(URL + path, data=data, method=method, headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read() or b'{}')


def status():
    try:
        return _call('GET', '/status')
    except Exception as e:
        return {'lock': 'unreachable', 'error': str(e)}


def _ancestor():
    """(owner, pid) of the long-lived process that holds the guard: the Claude Code process above us, else our parent."""
    pid = os.getpid()
    seen = 0
    while pid > 1 and seen < 12:
        seen += 1
        try:
            out = subprocess.run(['ps', '-o', 'ppid=,comm=', '-p', str(pid)], capture_output=True, text=True, timeout=2).stdout.strip()
        except Exception:
            break
        if not out:
            break
        ppid, comm = out.split(None, 1)
        name = os.path.basename(comm)
        if pid != os.getpid() and name in ('claude', 'node') and 'claude' in comm:
            return f'claude-{pid}', pid
        pid = int(ppid)
    return f'pid-{os.getppid()}', os.getppid()


def owner():
    o = os.environ.get('GUARD_OWNER')
    if o:
        return o, int(os.environ.get('GUARD_PID', '0') or 0)
    return _ancestor()


def idle_seconds():
    try:
        out = subprocess.run(['ioreg', '-c', 'IOHIDSystem'], capture_output=True, text=True, timeout=2).stdout
        for line in out.splitlines():
            if 'HIDIdleTime' in line:
                return int(line.rsplit('=', 1)[1].strip()) / 1e9
    except Exception:
        pass
    return 99.0


def wait_idle(need=IDLE_S, most=IDLE_MAX_S):
    """Real input must not start while he is typing: wait until he has been still `need` s, at most `most` s."""
    end = time.time() + most
    while True:
        i = idle_seconds()
        if i >= need:
            return i
        if time.time() >= end:
            return i
        time.sleep(max(0.1, min(0.4, need - i)))


def vox_state():
    """what Vox to Txt (Mantra) does now: idle, recording, paused, writing, fixing; '' = not running; None = no answer in time"""
    try:
        with urllib.request.urlopen(VOX_URL + '/debug/state', timeout=0.7) as r:
            return str(json.loads(r.read()).get('state') or '')
    except Exception as e:
        late = isinstance(e, TimeoutError) or isinstance(getattr(e, 'reason', None), TimeoutError)
        return None if late else ''


def wait_vox(most=None, quiet=False):
    """VG3 (Marko, 24.12.2026: "I am voice typing, and suddenly Claude takes my screen with macro recorder"): idle hands are not
    an idle man. A guard does not begin while Vox records or writes. Returns the seconds waited, None = given up (not asked again).
    The limit, 120 s, is measured (25.12.2026): 392 real takes, key to text: middle 14 s, 99 % 72 s, longest 98 s; the one recording
    over it (340 s) was a forgotten one he stopped with X. Past the limit the guard begins, and Vox (v123 on) keeps the text until it ends.
    Vox idle or not running costs one local question. Vox hanging: three questions, then on. GUARD_VOX=0: no wait."""
    if os.environ.get('GUARD_VOX') == '0':
        return 0.0
    most = VOX_MAX_S if most is None else most
    start, calm, late, waited = time.time(), None, 0, False
    while True:
        s, t = vox_state(), time.time()
        late = late + 1 if s is None else 0
        if late >= 3:
            return None
        if s == '':
            break
        if s == 'idle':
            if not waited:
                break
            calm = calm or t
            if t - calm >= VOX_CALM_S:
                break
        else:
            calm = None
            if s and not waited:
                waited = True
                _say('waiting: Vox is %s (at most %d s)' % (s, most), quiet)
        if t - start >= most:
            _say('Vox is still not idle after %d s: the guard begins, his text waits in Vox' % most, quiet)
            return None
        time.sleep(0.15)
    return time.time() - start


# ---- one owner of the lock (Dispatcher (Mantra), 7.12.2026) ----------------------------------------------------------
# Before the guard is taken, the Dispatcher's `keyboard` lease is asked for (127.0.0.1:8842), so a worker of another
# session that holds the keyboard (a long keystroke step) is waited for, in its first-come queue, instead of two
# queues deciding apart. A keyboard lease held by this process or one of its parents (the same Claude Code session,
# `dispatch guard-key`, macdialog) is ours: no wait; with DISPATCH_WHO set, only a lease of that same worker is ours.
# Dispatcher not installed or down: said once, and the guard works as before. GUARD_DISPATCH=0 skips it.
_DTOK = os.path.expanduser('~/.mantra/dispatcher/guard-tokens')
_CLI_END = False                                       # set by `guard end` (the end of a CLI begin ... end sequence)


def _ancestors():
    pids, pid = {os.getpid()}, os.getpid()
    for _ in range(16):
        try:
            out = subprocess.run(['ps', '-o', 'ppid=', '-p', str(pid)], capture_output=True, text=True, timeout=2).stdout.strip()
            pid = int(out)
        except Exception:
            break
        if pid <= 1:
            break
        pids.add(pid)
    return pids


def _keyboard_lease(o, pid, what, quiet):
    """returns the token this call took (to release at end), or None (ours already / not needed / no Dispatcher)"""
    if os.environ.get('GUARD_DISPATCH') == '0':
        return None
    try:
        sys.path.insert(0, os.path.expanduser('~/.local/lib/mantra'))
        import dispatchclient as dc
    except ImportError:
        return None
    try:
        st = dc.call('GET', '/status', timeout=2)[1]
    except dc.DispatchError:
        return None                                    # Dispatcher not running: the guard alone, as before
    me = os.environ.get('DISPATCH_WHO')
    kb = next((r for r in st.get('resources', []) if r.get('name') == 'keyboard'), {})
    anc = _ancestors()
    for h in kb.get('holders', []):
        if h.get('pid') in anc and (not me or h.get('who') == me):
            return None                                # this session's own keyboard lease
    os.makedirs(_DTOK, exist_ok=True)
    path = os.path.join(_DTOK, re.sub(r'[^A-Za-z0-9_.-]', '_', o) + '.tok')
    try:
        front = dc.front_app()
        g = dc.acquire('keyboard', who=me or ('guard ' + o), what=what[:80], ttl=90, wait=QUEUE_MAX_S, app=front or 'the front app',
                       pid=pid, quiet=quiet, restore=False)
    except dc.DispatchError as e:
        if e.kind == 'timeout':
            u = Unavailable('the Dispatcher keyboard lease is held by another worker: ' + str(e))
            u.queued = True
            raise u
        return None
    if g.get('reentrant'):
        return None
    with open(path, 'w') as fh:
        fh.write('%s %d' % (g['token'], os.getpid()))
    return g['token']


def _keyboard_release(o, final=False):
    """The lease goes with the guard: released by the process that took it, or when this owner's guard is no longer on
    (a nested `guard run` inside a held block never releases the outer lease), or by the CLI `guard end`."""
    path = os.path.join(_DTOK, re.sub(r'[^A-Za-z0-9_.-]', '_', o) + '.tok')
    try:
        tok, creator = (open(path).read().split() + ['0'])[:2]
    except OSError:
        return
    if not (final or int(creator) == os.getpid()):
        st = status()
        if st.get('lock') == 'on' and st.get('owner') == o:
            return
    try:
        os.remove(path)
    except OSError:
        pass
    try:
        sys.path.insert(0, os.path.expanduser('~/.local/lib/mantra'))
        import dispatchclient as dc
        dc.release(tok, 'guard ended', quiet=True)
    except Exception:
        pass


def begin(what, seconds=60, restore=True, own=None, quiet=False, idle=None, place=None, max_hold=None):
    """Take the guard (waits for his still moment, then for its turn in the queue). Returns the server's answer.
    Raises Overridden (Marko has the Mac), Unavailable (no guard, or still queued after QUEUE_MAX_S: .queued is True)."""
    o, pid = own or owner()
    st = status()
    if st.get('lock') == 'unreachable':
        raise Unavailable('Macro Recorder (Mantra) is not running on 127.0.0.1:8829: nothing is guarded')
    mine = st.get('lock') == 'on' and st.get('owner') == o
    bad = _place(what, o, 'before')                    # before the screen goes dark and before his app is left
    if bad:
        raise Misplaced(bad)
    vox_left = VOX_MAX_S
    if not mine:
        w = wait_vox(quiet=quiet)
        vox_left = 0 if w is None else vox_left - w    # before the keyboard lease: nobody else waits for his take
        _keyboard_lease(o, pid, what, quiet)
        wait_idle()
    end = time.time() + QUEUE_MAX_S
    said = None
    body = {'text': what, 'seconds': int(seconds), 'owner': o, 'pid': pid, 'restore': bool(restore),
            'idle': float(idle or LEASE_IDLE_S)}
    if place:
        body['place'] = place
    # v46: the holder's own watchdog (seconds, <= 300 in the app): --max-hold N or GUARD_MAX_HOLD=N; a test uses 3
    mh = max_hold or os.environ.get('GUARD_MAX_HOLD')
    if mh:
        body['max_hold'] = float(mh)
    # v51: the spotlight (Marko, 13.12.2026: "First you darken the screen, then you wait for two seconds so I can notice it,
    # and then you start action"). Default on; GUARD_DIM=0 / --no-dim only for very short invisible jobs. GUARD_ESTIMATE=N
    # (--estimate N): the corner clock counts down from N s (default: the lock's own seconds).
    body['dim'] = os.environ.get('GUARD_DIM', '1') != '0'
    if os.environ.get('GUARD_BAR') == '0':                   # v77: no bar at the bottom: the holder shows its own words (TakeOver)
        body['bar'] = False
    tutorial = os.environ.get('GUARD_TUTORIAL') == '1'       # v55: no dark, the red ring round the pointer (CursorRing.swift)
    if tutorial:
        body.update(tutorial=True, dim=False)                # an app before v55 then shows the bar alone, never the dark
    if os.environ.get('GUARD_ESTIMATE'):
        body['estimate'] = float(os.environ['GUARD_ESTIMATE'])
    while True:
        if not mine and vox_left > 0:                  # a take begun meanwhile; the keyboard lease lives 90 s, so 80 at most
            w = wait_vox(min(80, vox_left), quiet)
            vox_left = 0 if w is None else vox_left - w
        if not mine:                                   # he may have moved while his still moment or the queue was waited for
            bad = _place(what, o, 'before')
            if bad:
                _keyboard_release(o)
                raise Misplaced(bad)
        r = _call('POST', '/lock', body)
        if r.get('ok'):
            if os.environ.get('GUARD_SPOTLIGHT') and not tutorial:
                spotlight(os.environ['GUARD_SPOTLIGHT'])
            settle = (r.get('settle_ms') or 0) / 1000.0
            if settle > 0:
                time.sleep(min(settle, 3.0))      # dark first, 2 s for him to notice, then the first action
                try:
                    _call('POST', '/ping', {'owner': o})      # the lease's idle time starts now, not at the dark
                except Exception:
                    pass
            if not r.get('nested'):
                _say('held by %s: %s' % (o, what), quiet)
            if r.get('refront'):
                # its own app comes front again after a pause (Lock.swift refrontHolder): wait until it is there
                t = time.time() + 1.2
                while time.time() < t and status().get('front_now') != r['refront']:
                    time.sleep(0.08)
                w = _where()
                if w and not mine:
                    w.undo_refront(r['refront'], o)    # the place was right a moment ago; the guard itself changed it
            if not mine:
                bad = _place(what, o, 'before')
                if bad:
                    end(own=(o, pid))
                    raise Misplaced(bad)
            return r
        if r.get('overridden'):
            raise Overridden(r.get('error'))      # the Mac is his until he gives it back: never wait him out
        if not r.get('busy'):
            raise Unavailable(r.get('error') or json.dumps(r))
        msg = 'queued behind %s (position %s): %s' % (r.get('held_by', '?'), r.get('queued', '?'), r.get('error', 'busy'))
        if msg != said:
            _say(msg, quiet)
            said = msg
        if r.get('paused') or status().get('paused'):
            end = time.time() + QUEUE_MAX_S       # v29: Macro Recorder is paused: wait for RESUME, however long it takes
        if time.time() > end:
            e = Unavailable('still queued after %d s: %s' % (QUEUE_MAX_S, r.get('error')))
            e.queued = True
            raise e
        time.sleep(0.3)
        if status().get('lock') != 'on':
            wait_idle(IDLE_S, 2)


def spotlight_body(target):
    """'x,y,w,h' (screen points) | 'App' (its front window) | 'App|window=1' | 'App|<query>' (role=button&title=Save, #id,
    ref:w0/3, or a label) | 'off'"""
    t = (target or '').strip()
    if t in ('off', 'none'):
        return {'off': True}
    parts = t.split(',')
    if len(parts) == 4:
        try:
            x, y, w, h = (float(v) for v in parts)
            return {'rect': {'x': x, 'y': y, 'w': w, 'h': h}}
        except ValueError:
            pass
    if t.startswith('app:'):
        t = t[4:]
    app, _, q = t.partition('|')
    body = {'app': app.strip()}
    if q.strip():
        body['q'] = q.strip()
    return body


def spotlight(target, caption=None, estimate=None, step=None):
    """POST /spotlight: the hole on a rect, a window or an element (v51). Returns the answer."""
    body = spotlight_body(target) if target else {}
    if caption:
        body['caption'] = caption
    if estimate is not None:
        body['estimate'] = float(estimate)
    if step:
        body['step'] = step
    try:
        return _call('POST', '/spotlight', body, timeout=15)
    except Exception as e:
        return {'ok': False, 'error': str(e)}


def estimate(seconds=None, step=None):
    """POST /estimate: the holder's new estimate (seconds from now) and/or its step ("step 3 of 7")."""
    body = {}
    if seconds is not None:
        body['seconds'] = float(seconds)
    if step:
        body['step'] = step
    try:
        return _call('POST', '/estimate', body)
    except Exception as e:
        return {'ok': False, 'error': str(e)}


def ping(own=None):
    o, _ = own or owner()
    try:
        return _call('POST', '/ping', {'owner': o}, timeout=2)
    except Exception as e:
        return {'ok': False, 'error': str(e)}


def end(linger_ms=0, own=None):
    o, _ = own or owner()
    try:
        return _call('POST', '/unlock', {'owner': o, 'linger_ms': int(linger_ms)})
    except Exception as e:
        return {'ok': False, 'error': str(e)}
    finally:
        _keyboard_release(o, final=_CLI_END)


def last():
    try:
        return _call('GET', '/last')
    except Exception as e:
        return {'ok': False, 'error': str(e)}


def release_all(why='release-all'):
    """FAILSAFE. Asks the app (answered off its main thread: the tap goes off at once). No answer in 2 s = the app hangs:
    it is killed (its event tap dies with it, his hands are free) and started again."""
    try:
        r = _call('POST', '/release-all', {'why': why}, timeout=2)
        return {'ok': True, 'how': 'released by the app', 'answer': r}
    except Exception as e:
        err = str(e)
    if subprocess.run(['pgrep', '-x', 'MacroRecorder'], capture_output=True).returncode != 0:
        return {'ok': True, 'how': 'Macro Recorder is not running: nothing can hold the keyboard', 'error': err}
    subprocess.run(['pkill', '-9', '-x', 'MacroRecorder'])
    time.sleep(0.8)
    subprocess.run(['open', '-g', '-a', APP, '--args', '--login'])
    return {'ok': True, 'how': 'the app did not answer (%s): killed and started again' % err}


class _Watch(threading.Thread):
    """Renews the lease every PING_S while the work runs; when Marko takes over (or the lock is gone), calls on_override once."""

    def __init__(self, o, on_override, renew=True, place=None):
        super().__init__(daemon=True)
        self.place = place                             # returns the words of a stop when he left the expected app or page
        self.o, self.on_override, self.stop = o, on_override, threading.Event()
        self.renew = renew
        self.fired = False

    def run(self):
        n = 0
        while not self.stop.wait(0.25):
            n += 1
            if self.renew and n % int(PING_S / 0.25) == 0:
                ping((self.o, 0))
            if self.place and n % 2 == 0:
                bad = self.place()
                if bad and not self.stop.is_set():
                    self.fired = True
                    self.on_override({'lock': 'misplaced', 'ended': bad})
                    return
            st = status()
            if st.get('lock') == 'overridden' or (st.get('lock') == 'off' and not st.get('giving_back')) or \
                    (st.get('lock') == 'on' and st.get('owner') not in (self.o, None, '')):
                # overridden = TAKE OVER; off = the watchdog lifted it (90 s, release-all): stop rather than run on unguarded
                self.fired = True
                self.on_override(st)
                return


class held:
    """with guard.held("what"): ... — renews itself while the block runs (a block of real work, not of thinking);
    TAKE OVER raises KeyboardInterrupt in the main thread (or calls on_override), then Overridden at the end."""

    def __init__(self, what, seconds=60, restore=True, linger_ms=0, on_override=None):
        self.what, self.seconds, self.restore, self.linger = what, seconds, restore, linger_ms
        self.on_override = on_override
        self.own = None
        self.watch = None
        self.skip = os.environ.get('GUARD') == '0'

    def __enter__(self):
        if self.skip:
            return self
        name, _ = owner()
        self.own = (name, os.getpid())            # v34: this process: gone = lifted at once
        begin(self.what, self.seconds, self.restore, own=self.own, quiet=True)
        cb = self.on_override or (lambda st: os.kill(os.getpid(), signal.SIGINT))
        self.watch = _Watch(self.own[0], cb)
        self.watch.start()
        return self

    @property
    def overridden(self):
        return bool(self.watch and self.watch.fired)

    def __exit__(self, et, ev, tb):
        if self.skip:
            return False
        if self.watch:
            self.watch.stop.set()
        fired = self.overridden
        end(self.linger, own=self.own)
        if fired and et is KeyboardInterrupt:
            raise Overridden('Marko took over (TAKE OVER): the action was stopped')
        return False


def run(cmd, what=None, seconds=60, restore=True, linger_ms=0, quiet=False):
    """`guard run` for Python callers: runs cmd (list) while the guard is held. Returns its exit code; 130 = aborted
    (Marko took over or the guard was lifted), 3 = no guard (the command did NOT run), 4 = still queued."""
    what = what or ' '.join(os.path.basename(x) if i == 0 else x for i, x in enumerate(cmd))[:70]
    if os.environ.get('GUARD') == '0':
        return subprocess.call(cmd)
    name, _ = owner()
    o = (name, os.getpid())
    at = _here(o[0])
    if at:
        _say(at, quiet)
    try:
        begin(what, seconds, restore, own=o, quiet=quiet)
    except Overridden as e:
        _say('ABORTED, command not run: %s' % e, quiet)
        return 130
    except Unavailable as e:
        _say('NOT held, command not run: %s' % e, quiet)
        return 4 if getattr(e, 'queued', False) else 3
    except Misplaced as e:
        _say('NOT run: %s' % e, quiet)
        return 7
    env = dict(os.environ, GUARD_OWNER=o[0], GUARD_PID=str(o[1]))
    p = subprocess.Popen(cmd, env=env, start_new_session=True)
    stopped = []

    def kill(st):
        stopped.append(st)
        try:
            os.killpg(p.pid, signal.SIGINT)
            time.sleep(0.8)
            if p.poll() is None:
                os.killpg(p.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    wh = _where()
    seen = bool(wh and not wh.off() and wh.session_expect(o[0]))
    w = _Watch(o[0], kill, place=(lambda: _place(what, o[0], 'during', ('app', 'page'))) if seen else None)
    w.start()
    try:
        rc = p.wait()
    except KeyboardInterrupt:
        os.killpg(p.pid, signal.SIGINT)
        rc = p.wait()
    w.stop.set()
    bad = _place(what, o[0], 'after') if seen and not stopped else None
    end(linger_ms, own=o)
    if bad or (stopped and stopped[0].get('lock') == 'misplaced'):
        _say(bad or 'command stopped: ' + stopped[0]['ended'], quiet)
        return 7
    if stopped:
        why = 'Marko took over (TAKE OVER)' if stopped[0].get('lock') == 'overridden' else \
            'the guard was lifted (%s)' % (stopped[0].get('ended') or stopped[0].get('lock'))
        _say('ABORTED, command stopped: ' + why, quiet)
        return 130
    _say('released', quiet)
    return rc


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


def main(argv):
    a = list(argv)
    if not a or a[0] in ('-h', '--help', 'help'):
        print(__doc__)
        return 0
    cmd = a.pop(0)
    if cmd == 'status':
        print(json.dumps(status(), ensure_ascii=False))
        return 0
    if cmd == 'last':
        print(json.dumps(last(), ensure_ascii=False, indent=1))
        return 0
    if cmd == 'log':
        n = int(a[0]) if a else 10
        p = os.path.expanduser('~/.mantra_macro/guard_log.jsonl')
        lines = open(p).read().splitlines()[-n:] if os.path.exists(p) else []
        for line in lines:
            try:
                j = json.loads(line)
                print(time.strftime('%d.%m %H:%M:%S', time.localtime(j['at'])), '·', j.get('what', ''), '·', j.get('notice', ''))
            except Exception:
                pass
        return 0
    if cmd == 'wait-idle':
        print('idle %.1f s' % wait_idle(float(a[0]) if a else IDLE_S))
        return 0
    if cmd in ('release-all', 'release', 'panic'):
        r = release_all(' '.join(a) or 'release-all')
        print('guard: released everything (%s)' % r['how'])
        return 0
    if cmd == 'ping':
        r = ping()
        print('guard: ' + ('lease renewed' if r.get('ok') else 'not held (%s)' % (r.get('ended') or r.get('error') or r.get('lock'))))
        return 0 if r.get('ok') else 1
    mh = _opt(a, '--max-hold', None) if cmd in ('begin', 'run') else None
    if mh:
        os.environ['GUARD_MAX_HOLD'] = str(mh)
    if cmd in ('begin', 'run'):          # v51: the spotlight and its clock
        if _opt(a, '--no-dim', flag=True):
            os.environ['GUARD_DIM'] = '0'
        if '--tutorial' in (a[:a.index('--')] if '--' in a else a):      # never the command's own flag
            a.remove('--tutorial')
            os.environ['GUARD_TUTORIAL'] = '1'
        est = _opt(a, '--estimate', None)
        if est:
            os.environ['GUARD_ESTIMATE'] = str(est)
        ex = _opt(a, '--expect', None)
        if ex:
            os.environ['GUARD_EXPECT'] = ex
        sp = _opt(a, '--spotlight', None)
        if sp:
            os.environ['GUARD_SPOTLIGHT'] = sp
    if cmd == 'spotlight':
        cap = _opt(a, '--caption', None)
        est = _opt(a, '--estimate', None)
        step = _opt(a, '--step', None)
        r = spotlight(' '.join(a), cap, est, step)
        print(json.dumps(r, ensure_ascii=False))
        return 0 if r.get('ok') else 1
    if cmd == 'estimate':
        step = _opt(a, '--step', None)
        r = estimate(float(a[0]) if a else None, step)
        print(json.dumps(r, ensure_ascii=False))
        return 0 if r.get('ok') else 1
    if cmd == 'begin':
        secs = int(_opt(a, '--seconds', 60))
        idle = float(_opt(a, '--idle', LEASE_IDLE_S))
        restore = not _opt(a, '--no-restore', flag=True)
        what = ' '.join(a) or 'working'
        if os.environ.get('GUARD') == '0':
            print('guard: skipped (GUARD=0)')
            return 0
        at = _here(owner()[0])
        if at:
            print('guard: ' + at)
        try:
            r = begin(what, secs, restore, idle=idle, quiet=True)
        except Overridden as e:
            print('guard: ABORTED, NOT held: %s' % e)
            return 130
        except Unavailable as e:
            print('guard: NOT held: %s' % e)
            return 4 if getattr(e, 'queued', False) else 3
        except Misplaced as e:
            print('guard: NOT held: %s' % e)
            return 7
        o, pid = owner()
        print('guard: held by %s (pid %s)%s; lease %g s idle, %s s max: hold it per burst, `guard end` when the steps are done'
              % (o, pid, ' nested' if r.get('nested') else '', idle, (r.get('lease') or {}).get('max_left', secs)))
        return 0
    if cmd == 'end':
        global _CLI_END
        _CLI_END = True
        r = end(int(_opt(a, '--linger', 0)))
        print('guard: ' + ('released (given back)' if r.get('ok') else 'NOT given back: %s' % r.get('error')))
        return 0 if r.get('ok') else 1
    if cmd == 'run':
        secs = int(_opt(a, '--seconds', 60))
        what = _opt(a, '--what', None)
        restore = not _opt(a, '--no-restore', flag=True)
        linger = int(_opt(a, '--linger', 0))
        if a and a[0] == '--':
            a.pop(0)
        if not a:
            print('guard run [--what X] -- <command>', file=sys.stderr)
            return 2
        return run(a, what, secs, restore, linger)
    print(__doc__)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
