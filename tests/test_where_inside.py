#!/usr/bin/env python3
"""v75, the installed app: a macro started INSIDE the app (Library, Play, a quick key, its own hotkey) stops before its next action when the
place changed. Two scratch TextEdit documents on the MacBook Pro display; his player, keys and files are compared. About 60 s, no sound.
  python3 tests/test_where_inside.py [library play quick hotkey]      (lease macro-recorder; takes the lease keyboard itself)"""
import glob, hashlib, json, os, subprocess, sys, tempfile, time, urllib.error, urllib.request, uuid
import Quartz as Q, hands
D = os.path.expanduser("~/.mantra_macro"); tag = uuid.uuid4().hex[:6]; N = f"zz where {tag}"; F = f"{D}/macros/{N}.ahk"
T = tempfile.mkdtemp(prefix="where_"); ONE, TWO = f"in_one_{tag}.txt", f"in_two_{tag}.txt"; bad = 0
def call(path, body=None):
    r = urllib.request.Request("http://127.0.0.1:8829" + path, None if body is None else json.dumps(body).encode(), {"Content-Type": "application/json"})
    try: return json.load(urllib.request.urlopen(r, timeout=8))
    except urllib.error.HTTPError as e: return json.loads(e.read() or b"{}")
def ok(c, what):
    global bad
    bad += not c; print(("ok   " if c else "FAIL ") + what, flush=True)
def osa(s): return subprocess.run(["osascript", "-e", s], capture_output=True, text=True, timeout=15).stdout.strip()
def text(n): return osa(f'tell application "TextEdit" to get text of document "{n}"').lower()
def until(f, s):
    end = time.time() + s
    while time.time() < end:
        if f(): return True
        time.sleep(0.1)
    return bool(f())
def files(): return {f: hashlib.sha256(open(f, "rb").read()).hexdigest() for d in ("macros", "history", "recordings") for f in glob.glob(f"{D}/{d}/*") if os.path.isfile(f) and not hands.theirs(f)}
def settings(k): return json.load(open(D + "/settings.json")).get(k)
def builtin():
    for d in Q.CGGetActiveDisplayList(16, None, None)[1]:
        if Q.CGDisplayIsBuiltin(d): r = Q.CGDisplayBounds(d); return int(r.origin.x), int(r.origin.y)
    sys.exit("STOPPED: no built-in display")
X, Y = builtin()
def frame(n): return next(((w["frame"]["x"], w["frame"]["y"]) for w in call("/ax/windows", {"app": "TextEdit"}).get("windows", []) if n in w["title"]), None)
def put(n, x):
    for _ in range(4):
        osa(f'tell application "TextEdit" to set bounds of (first window whose name contains "{n}") to {{{X+x}, {Y+200}, {X+x+500}, {Y+600}}}')
        if until(lambda: frame(n) == (X + x, Y + 200), 1.5): return
    raise SystemExit(f"STOPPED: {n} stands at {frame(n)}")
def focus(): r = call("/ax/focused"); return f"{r.get('app')} · {(r.get('window') or {}).get('title')}"
def front(n):          # proven, not hoped: TextEdit without a window opens an empty one of its own when it comes in front
    for _ in range(4):
        subprocess.run(["open", "-a", "TextEdit", f"{T}/{n}"])
        if until(lambda: focus() == f"TextEdit · {n}", 3): return time.sleep(0.3)
        close_empty()
    raise SystemExit(f"STOPPED: {n} does not come in front, there is {focus()}")
def close_empty():
    if docs() - his - {ONE, TWO}: osa('tell application "TextEdit" to close (every document whose name starts with "Untitled" and modified is false) saving no')
def docs(): return set(filter(None, osa('tell application "TextEdit" to get name of every document').split(", "))) if subprocess.run(["pgrep", "-x", "TextEdit"], capture_output=True).returncode == 0 else set()
def last_end():
    rows = [json.loads(l) for l in open(D + "/run_log.jsonl", encoding="utf-8").read().splitlines()[-40:]]
    return next((r for r in reversed(rows) if r.get("event") == "run_end" and r.get("name") == N), {})
def quick(*a): return subprocess.run(["macro", "quick", *a], capture_output=True, text=True, timeout=60).stdout.strip()
def start(way):
    if way == "library": call("/ui/library/run", {"name": N})
    elif way == "play": call("/ui/play", {})
    elif way == "hotkey":
        # an up first: the lock swallows the up of the key that started a run, and macOS then takes the next press for a held key (v74 too, own item)
        for down in (False, True, False):
            e = Q.CGEventCreateKeyboardEvent(None, 80, down); Q.CGEventSetFlags(e, Q.kCGEventFlagMaskControl | Q.kCGEventFlagMaskAlternate | Q.kCGEventFlagMaskSecondaryFn)
            Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(0.03)
    else: quick("press", KEY)                          # the real chord, through macOS
def go(way, word, change=None):
    """the macro types <word>1, waits, types <word>2; the change comes when <word>1 stands there"""
    before = last_end().get("id"); start(way)
    if not until(lambda: word + "1" in text(ONE), 8):
        print("     nothing typed; lock", call("/status").get("lock"), "runs", call("/runs")["count"], "front", focus(), "last trigger", [l for l in open(D + "/run_log.jsonl") if "trigger_fired" in l][-1][-60:].strip()); return None
    if change: time.sleep(0.3); change()
    until(lambda: last_end().get("id") != before, 20); time.sleep(1)
    return last_end()
ui = call("/ui")
if ui["unsaved"] or ui["recording"] or call("/runs")["count"]: sys.exit("STOPPED: unsaved changes, a recording or a running macro: his")
idle = Q.CGEventSourceSecondsSinceLastEventType(Q.kCGEventSourceStateHIDSystemState, Q.kCGAnyInputEventType); print(f"idle {idle:.0f} s")
if idle < 60: sys.exit("STOPPED: he is at the Mac")
hands.hold("where inside")
was = call("/ax/focused").get("app")
te = subprocess.run(["pgrep", "-x", "TextEdit"], capture_output=True).returncode == 0; calc = subprocess.run(["pgrep", "-x", "Calculator"], capture_output=True).returncode == 0
print("his player:", settings("current")); his = docs(); keep = {k: settings(k) for k in ("triggers", "slots", "autorun", "keys", "current")}; before = files(); player = settings("current"); QF = D + "/quick.json"; pads = open(QF, "rb").read()
KEY = next((s["key"] for s in call("/ui/quick")["slots"] if s["empty"]), None)
wait = int(2500 * (settings("speed") or 1))          # the playback speed divides a Sleep
def write(w): open(F, "w").write(f'SendText "{w}1"\nSleep {wait}\nSendText "{w}2"\n')
try:
    for n in (TWO, ONE):
        open(f"{T}/{n}", "w").close(); subprocess.run(["open", "-a", "TextEdit", f"{T}/{n}"]); put(n, 100)
    close_empty()
    for i, way in enumerate(sys.argv[1:] or ["library", "play", "quick", "hotkey"]):
        a, b, c = (f"#{i}{k}#" for k in (7, 8, 9))          # no letters: TextEdit's autocorrect panel would hold it (28.12.2026)
        write(a)
        if way == "play":                             # only Play needs the app's window; it lies over the documents
            if not ui["visible"]: call("/ui/open", {"focus": False, "display": "built-in"}); time.sleep(0.8)
            call("/ui/library-open", {"macro": N}); time.sleep(0.8)
        elif not ui["visible"]: call("/ui/close", {})
        if way == "quick": print("     quick key", KEY, quick("assign", KEY, N))
        if way == "hotkey":
            call("/ui/library/hotkey", {"name": N}); time.sleep(0.5); start("hotkey"); time.sleep(0.6)          # the key it waits for
            if (settings("triggers").get(N) or {}).get("key") != "f19": ok(False, "hotkey: ctrl alt F19 was not taken"); continue
        front(ONE); r = go(way, a)
        ok(r is not None and r.get("result") == "done" and a + "2" in text(ONE), f"{way}: a normal run types both | {r and r.get('result')} {r and r.get('seconds')} s {r and r.get('error', '')}")
        write(b); time.sleep(0.8); front(ONE); r = go(way, b, lambda: (subprocess.run(["open", "-a", "Calculator"]), time.sleep(0.8)))
        e = (r or {}).get("error", "")
        ok(bool(r) and r["result"] == "error" and "expected app TextEdit, found Calculator" in e and b + "2" not in text(ONE) + text(TWO), f"{way}: another app in front stops it | {r and r['result']} {e}")
        if way != "library": continue
        x, y = X + 350, Y + 450
        open(F, "w").write(f'; at: role=textarea; app=TextEdit\nClick {x}, {y}\nSendText "{c}1"\nSleep {wait}\n; at: role=textarea; app=TextEdit\nClick {x}, {y}\nSendText "{c}2"\n')
        put(ONE, 100); front(ONE); r = go(way, c, lambda: put(ONE, 900)); e = (r or {}).get("error", "")
        ok(bool(r) and r["result"] == "error" and "expected target" in e and "line 6" in e and c + "2" not in text(ONE) + text(TWO), f"{way}: the target window moved stops it | {r and r['result']} {e}")
        put(ONE, 100); front(ONE)
        open(F, "w").write(f'; expect: app=TextEdit; window={TWO}\nSendText "#q#"\n'); old = last_end().get("id"); start(way); until(lambda: last_end().get("id") != old, 8); e = last_end().get("error", "")
        ok("not started" in e and "#q#" not in text(ONE) + text(TWO), f"{way}: the wrong place at the start, nothing typed | {e}")
finally:
    for n in (ONE, TWO): osa(f'tell application "TextEdit" to close document "{n}" saving no')
    if player and settings("current") != player: call("/ui/library-open", {"macro": player}); time.sleep(0.6)
    if os.path.exists(F): call("/ui/library/delete", {"name": N, "confirm": True}); time.sleep(0.6)
    if open(QF, "rb").read() != pads: open(QF, "wb").write(pads); quick("list")          # the app reads the file again
    for f in glob.glob(f"{D}/trash/*{tag}*"): os.remove(f)
    for f in glob.glob(f"{D}/history/*"):
        if os.path.isfile(f) and N in open(f, errors="ignore").read(): os.remove(f)
    close_empty()
    if not calc: osa('tell application "Calculator" to quit')
    if not te: osa('tell application "TextEdit" to quit saving no')
    if not ui["visible"]: call("/ui/close", {})
    if was and was not in ("loginwindow", "TextEdit"): subprocess.run(["open", "-a", was])
    ok(files() == before, "his macros, recordings and rows are as before")
    now = {k: settings(k) for k in keep}; ok(now == keep, "his keys, slots and player are as before" + "".join(f" | {k}: {keep[k]} -> {now[k]}"[:300] for k in keep if now[k] != keep[k]))
print("FAILED" if bad else "all pass"); sys.exit(bool(bad))
