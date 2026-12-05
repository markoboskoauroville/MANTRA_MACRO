#!/usr/bin/env python3
"""needmarko: the attention frame. When Marko himself must do something on the Mac, this puts the window in front
of him on the external display (the built-in one when none is attached), draws a frame around it and, in a bar inside
the frame at the top, WHAT TO DO and WHY. He acts, presses Done (or the --wait-for test sees it), and the window goes
back where it was. One request at a time; the rest wait in one queue shared by every session and worker.

    needmarko --do "<what to do>" --why "<why>" [--app "Google Chrome"] [--window-title "Suno"] [--profile "Marko"]
              [--point X,Y] [--wait-for "<shell test>"] [--timeout 1800] [--who "<who asks>"] [--id ID]
              [--steps steps.json] [--once] [--no-wait]
        prints one word when it ends: done | timeout | cancelled | dismissed (dismissed only with --once)
        exit 0 done, 1 timeout, 2 cancelled/dismissed. --no-wait prints the id at once and returns.
        No --app: a message panel with the same bar (e.g. "Put on headphones").
        --point X,Y: a ring at that spot, in points from the window's top-left corner.
        --steps: a JSON list of {"do","why","wait_for","point"}; shown as Step 1 of N in the same frame.
    needmarko update <id> [--do ...] [--why ...] [--wait-for ...] [--point X,Y]   change the text now (no flicker)
    needmarko next <id>        the caller's signal: this step is done, show the next (the last one ends the item: done)
    needmarko done <id>  /  needmarko cancel <id>
    needmarko wait <id> [--timeout S]       block until it ends; prints the word
    needmarko list [--json]  /  needmarko status [<id>] [--json]  /  needmarko log [n]

Not now does not lose the item: it goes to the back and comes round again after the others, then every 10 minutes.
While Macro Recorder's input lock is on, a new item waits (his clicks would be swallowed); one already up stays and says so.
Code: MANTRA_MACRO tools/needmarko.py (5.12.2026). Data: ~/.mantra_macro/needmarko/ (queue.json, log.jsonl).
"""
import fcntl, json, os, subprocess, sys, threading, time, urllib.request, uuid

HOME = os.path.expanduser("~")
D = os.path.join(HOME, ".mantra_macro", "needmarko")
QF, QL, LOG, DLOCK, DOUT = (os.path.join(D, n) for n in ("queue.json", "queue.lock", "log.jsonl", "daemon.lock", "daemon.out"))
MACRO = os.path.join(HOME, ".local", "bin", "macro")
SNOOZE = 600
ACTIVE = ("waiting", "showing")
os.makedirs(D, exist_ok=True)

# ---------------------------------------------------------------- the queue (file + lock, shared by every caller)

def _read():
    try:
        with open(QF) as f:
            return json.load(f)
    except Exception:
        return {"items": []}


def load():
    with open(QL, "a+") as l:
        fcntl.flock(l, fcntl.LOCK_SH)
        return _read()


def mutate(fn):
    with open(QL, "a+") as l:
        fcntl.flock(l, fcntl.LOCK_EX)
        q = _read()
        r = fn(q)
        tmp = QF + ".tmp"
        with open(tmp, "w") as f:
            json.dump(q, f, indent=1)
        os.replace(tmp, QF)
        return r


def find(q, iid):
    return next((i for i in q["items"] if i["id"] == iid), None)


def step_of(i):
    s = i.get("steps") or []
    if s:
        k = min(i.get("step", 0), len(s) - 1)
        return s[k], k + 1, len(s)
    return {"do": i["do"], "why": i.get("why", ""), "wait_for": i.get("wait_for"), "point": i.get("point")}, 1, 1


def finish(i, result):
    i["state"], i["result"], i["ended"] = result, result, time.time()
    try:
        with open(LOG, "a") as f:
            f.write(json.dumps({"time": time.strftime("%Y-%m-%d %H:%M:%S"), "id": i["id"], "who": i.get("who"),
                                "app": i.get("app"), "do": i["do"], "why": i.get("why"), "steps": len(i.get("steps") or []),
                                "result": result, "waited_s": round(time.time() - i["created"])}) + "\n")
    except Exception:
        pass


def advance(q, iid, force_done=False):
    i = find(q, iid)
    if not i or i["state"] not in ACTIVE:
        return
    n = len(i.get("steps") or [])
    if not force_done and n and i.get("step", 0) < n - 1:
        i["step"] = i.get("step", 0) + 1
        i["rev"] = i.get("rev", 0) + 1
    else:
        finish(i, "done")


def prune(q):
    cut = time.time() - 86400
    q["items"] = [i for i in q["items"] if i["state"] in ACTIVE or i.get("ended", 0) > cut]

# ---------------------------------------------------------------- the daemon: the only process that draws

def daemon_alive():
    with open(DLOCK, "a+") as l:
        try:
            fcntl.flock(l, fcntl.LOCK_EX | fcntl.LOCK_NB)
            fcntl.flock(l, fcntl.LOCK_UN)
            return False
        except OSError:
            return True


def ensure_daemon():
    if daemon_alive():
        return
    subprocess.Popen([sys.executable, os.path.realpath(__file__), "daemon"], stdin=subprocess.DEVNULL,
                     stdout=open(DOUT, "a"), stderr=subprocess.STDOUT, start_new_session=True)


def macro(*a, timeout=30):
    try:
        return subprocess.run([MACRO, *a], capture_output=True, text=True, timeout=timeout).stdout
    except Exception as e:
        return f"ERR {e}"


def front_app(app):
    """front an app through the one guard, without the guard putting his old app back afterwards (that is the point)"""
    subprocess.run([os.path.join(HOME, ".local", "bin", "guard"), "run", "--no-restore", "--what", f"attention frame: {app} in front",
                    "--", MACRO, "do", f'WinActivate "{app}"'], capture_output=True, timeout=90)


def lock_on():
    try:
        with urllib.request.urlopen("http://127.0.0.1:8829/status", timeout=0.6) as r:
            return json.load(r).get("lock", "off") != "off"
    except Exception:
        return False


def win_list():
    out = []
    for ln in macro("win-list").splitlines():
        p = ln.split("\t")
        if len(p) >= 9 and p[8].startswith("#"):
            try:
                out.append({"app": p[0], "title": p[1], "x": float(p[2]), "y": float(p[3]), "w": float(p[4]),
                            "h": float(p[5]), "z": int(p[7]), "id": p[8], "min": len(p) > 9 and "minimized" in p[9]})
            except ValueError:
                pass
    return out


def pick_window(i):
    app, t, prof = (i.get("app") or "").lower(), (i.get("window_title") or "").lower(), (i.get("profile") or "").lower()
    c = [w for w in win_list() if w["app"].lower() == app and w["w"] > 50 and w["h"] > 50
         and t in w["title"].lower() and prof in w["title"].lower()]
    c.sort(key=lambda w: (w["min"], w["z"] == 0, w["z"]))
    return c[0] if c else None


def daemon():
    import AppKit, Quartz
    from Foundation import NSObject, NSTimer, NSMakeRect
    from PyObjCTools import AppHelper

    lk = open(DLOCK, "a+")
    try:
        fcntl.flock(lk, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return
    ORANGE = AppKit.NSColor.colorWithSRGBRed_green_blue_alpha_(0xE8 / 255, 0xA3 / 255, 0x3D / 255, 1)   # the guard's colours
    BARBG = AppKit.NSColor.colorWithSRGBRed_green_blue_alpha_(0x10 / 255, 0x11 / 255, 0x14 / 255, 0xF2 / 255)
    B, BAR, MINW, BTNW = 6, 150, 820, 150

    def screens():
        return list(AppKit.NSScreen.screens())

    def primary_h():
        return screens()[0].frame().size.height

    def target_screen():
        for s in screens():
            n = s.deviceDescription()["NSScreenNumber"]
            if not Quartz.CGDisplayIsBuiltin(n):
                return s
        return screens()[0]

    def vis_cg(s):     # the screen's visible frame in top-left coordinates (as macro win-move uses)
        v = s.visibleFrame()
        return v.origin.x, primary_h() - v.origin.y - v.size.height, v.size.width, v.size.height

    def to_cocoa(x, y, w, h):
        return NSMakeRect(x, primary_h() - y - h, w, h)

    def bounds(wid):
        info = Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionIncludingWindow, int(wid.lstrip("#")))
        if not info:
            return None
        d = info[0]
        if not d.get("kCGWindowIsOnscreen"):
            return None
        b = d["kCGWindowBounds"]
        return b["X"], b["Y"], b["Width"], b["Height"]

    def panel(r, mouse=False):
        p = AppKit.NSPanel.alloc().initWithContentRect_styleMask_backing_defer_(
            r, AppKit.NSWindowStyleMaskBorderless | AppKit.NSWindowStyleMaskNonactivatingPanel, AppKit.NSBackingStoreBuffered, False)
        p.setOpaque_(False); p.setBackgroundColor_(AppKit.NSColor.clearColor()); p.setHasShadow_(False)
        p.setLevel_(AppKit.NSStatusWindowLevel); p.setCanHide_(False); p.setHidesOnDeactivate_(False)
        p.setCollectionBehavior_(AppKit.NSWindowCollectionBehaviorCanJoinAllSpaces | AppKit.NSWindowCollectionBehaviorStationary
                                 | AppKit.NSWindowCollectionBehaviorFullScreenAuxiliary | AppKit.NSWindowCollectionBehaviorIgnoresCycle)
        p.setReleasedWhenClosed_(False); p.setIgnoresMouseEvents_(not mouse)
        p.setSharingType_(AppKit.NSWindowSharingReadOnly)
        p.setTitle_("Macro Recorder attention frame")
        v = AppKit.NSView.alloc().initWithFrame_(NSMakeRect(0, 0, r.size.width, r.size.height)); v.setWantsLayer_(True)
        p.setContentView_(v)
        return p

    def label(size, color, bold, lines):
        t = AppKit.NSTextField.labelWithString_("")
        t.setFont_(AppKit.NSFont.boldSystemFontOfSize_(size) if bold else AppKit.NSFont.systemFontOfSize_(size))
        t.setTextColor_(color); t.setMaximumNumberOfLines_(lines)
        t.cell().setWraps_(True); t.cell().setLineBreakMode_(AppKit.NSLineBreakByWordWrapping)
        t.setPreferredMaxLayoutWidth_(2000)
        return t

    class Tgt(NSObject):            # the Objective-C face: the timer and the two buttons
        def tick_(self, t):
            self.c.tick()

        def done_(self, s):
            self.c.done()

        def notnow_(self, s):
            self.c.notnow()

    class Ctl:
        def __init__(self):
            self.t = Tgt.alloc().init(); self.t.c = self
            self.cur, self.rev, self.wid, self.busy, self.ending = None, -1, None, False, False
            self.edges, self.bar, self.ring, self.lastb, self.idle_since = [], None, None, None, time.time()
            self.lockflag, self.msgrect = False, None

        # ---- buttons
        def done(self):
            if self.cur:
                mutate(lambda q: advance(q, self.cur))

        def notnow(self):
            if not self.cur:
                return
            iid = self.cur

            def f(q):
                i = find(q, iid)
                if not i or i["state"] not in ACTIVE:
                    return
                if i.get("once"):
                    finish(i, "dismissed"); return
                i["state"], i["snooze_until"] = "waiting", time.time() + SNOOZE
                i["order"] = max([x.get("order", 0) for x in q["items"]] + [0]) + 1
                i["notnow"] = i.get("notnow", 0) + 1
            mutate(f)

        # ---- drawing
        def build(self):
            self.teardown(); self.shown_text = None; self.bw = None
            self.edges = [panel(NSMakeRect(0, 0, 10, 10)) for _ in range(4)]
            for e in self.edges:
                e.contentView().layer().setBackgroundColor_(ORANGE.CGColor())
            self.bar = panel(NSMakeRect(0, 0, MINW, BAR), mouse=True)
            v = self.bar.contentView(); v.layer().setBackgroundColor_(BARBG.CGColor())
            self.meta = label(14, ORANGE, True, 1)
            self.dol = label(24, AppKit.NSColor.whiteColor(), True, 2)
            self.why = label(16, AppKit.NSColor.colorWithWhite_alpha_(0.78, 1), False, 2)
            for t in (self.meta, self.dol, self.why):
                v.addSubview_(t)
            self.bdone = AppKit.NSButton.buttonWithTitle_target_action_("Done", self.t, "done:")
            self.bnot = AppKit.NSButton.buttonWithTitle_target_action_("Not now", self.t, "notnow:")
            for b, big in ((self.bdone, True), (self.bnot, False)):
                b.setBordered_(False); b.setWantsLayer_(True); b.layer().setCornerRadius_(8)
                b.layer().setBackgroundColor_((ORANGE if big else AppKit.NSColor.colorWithWhite_alpha_(0.3, 1)).CGColor())
                b.setAttributedTitle_(AppKit.NSAttributedString.alloc().initWithString_attributes_(
                    b.title(), {AppKit.NSFontAttributeName: AppKit.NSFont.boldSystemFontOfSize_(18 if big else 14),
                                AppKit.NSForegroundColorAttributeName: AppKit.NSColor.blackColor() if big else AppKit.NSColor.whiteColor()}))
                v.addSubview_(b)
            self.ring = panel(NSMakeRect(0, 0, 64, 64))
            rl = self.ring.contentView().layer(); rl.setCornerRadius_(32); rl.setBorderWidth_(6); rl.setBorderColor_(ORANGE.CGColor())

        def teardown(self):
            for p in self.edges + [self.bar, self.ring]:
                if p:
                    p.orderOut_(None); p.close()
            self.edges, self.bar, self.ring = [], None, None

        def place(self, wx, wy, ww, wh, point):
            bw = max(ww, MINW); bx = wx - (bw - ww) / 2
            ox, oy, ow, oh = bx - B, wy - BAR - B, bw + 2 * B, wh + BAR + 2 * B
            rects = [(ox, oy, ow, B), (ox, oy + oh - B, ow, B), (ox, oy, B, oh), (ox + ow - B, oy, B, oh)]
            for e, r in zip(self.edges, rects):
                e.setFrame_display_(to_cocoa(*r), True); e.contentView().setFrame_(NSMakeRect(0, 0, r[2], r[3])); e.orderFrontRegardless()
            self.bar.setFrame_display_(to_cocoa(bx, wy - BAR, bw, BAR), True)
            self.bar.contentView().setFrame_(NSMakeRect(0, 0, bw, BAR))
            self.bw = bw; self.relayout()
            self.bdone.setFrame_(NSMakeRect(bw - BTNW - 18, BAR - 20 - 64, BTNW, 64))
            self.bnot.setFrame_(NSMakeRect(bw - BTNW - 18, 16, BTNW, 36))
            self.bar.orderFrontRegardless()
            if point and wh > 0:
                self.ring.setFrame_display_(to_cocoa(wx + point[0] - 32, wy + point[1] - 32, 64, 64), True)
                self.ring.contentView().setFrame_(NSMakeRect(0, 0, 64, 64)); self.ring.orderFrontRegardless()
            else:
                self.ring.orderOut_(None)

        def relayout(self):       # WHAT TO DO right under the top line, WHY right under it: no hole when DO is one line
            if not getattr(self, "bw", None):
                return
            tw = self.bw - BTNW - 44
            dh = min(62, self.dol.sizeThatFits_((tw, 1000)).height)
            self.meta.setFrame_(NSMakeRect(18, BAR - 32, tw, 20))
            self.dol.setFrame_(NSMakeRect(18, BAR - 38 - dh, tw, dh))
            wh = min(44, self.why.sizeThatFits_((tw, 1000)).height)
            self.why.setFrame_(NSMakeRect(18, BAR - 46 - dh - wh, tw, wh))

        def text(self, i, q):
            st, k, n = step_of(i)
            waiting = [x for x in q["items"] if x["state"] in ACTIVE]
            meta = "NEEDS YOU"
            if n > 1:
                meta += f"  ·  STEP {k} OF {n}"
            meta += f"  ·  1 of {len(waiting)} waiting for you" if len(waiting) > 1 else ""
            if i.get("who"):
                meta += f"  ·  asked by {i['who']}"
            if i.get("note"):
                meta += f"  ·  {i['note']}"
            if self.lockflag:
                meta += "  ·  Macro is working: wait for its bar to go"
            new = (meta, st.get("do", ""), ("Why: " + st["why"]) if st.get("why") else "")
            if new != getattr(self, "shown_text", None):
                self.shown_text = new
                self.meta.setStringValue_(new[0]); self.dol.setStringValue_(new[1]); self.why.setStringValue_(new[2])
                self.relayout()
            return st

        # ---- the loop
        def tick(self):
            try:
                self._tick()
            except Exception as e:
                print("tick", repr(e), flush=True)

        def _tick(self):
            now = time.time()

            def expire(q):
                for i in q["items"]:
                    if i["state"] in ACTIVE and i.get("deadline") and now > i["deadline"]:
                        finish(i, "timeout")
                prune(q)
                return q
            q = load()
            if any(i["state"] in ACTIVE and i.get("deadline") and now > i["deadline"] for i in q["items"]):
                q = mutate(expire)
            if self.busy:
                return
            if self.cur:
                i = find(q, self.cur)
                if not i or i["state"] != "showing":
                    self.end(i)
                    return
                st = self.text(i, q)
                if i.get("rev", 0) != self.rev:
                    self.rev = i.get("rev", 0); self.speak(st.get("do", ""))
                self.follow(st)
                return
            act = [i for i in q["items"] if i["state"] in ACTIVE]
            if not act:
                if now - self.idle_since > 30:
                    AppKit.NSApp.terminate_(None)
                return
            self.idle_since = now
            if self.lockflag:
                return
            ready = sorted([i for i in act if i.get("snooze_until", 0) <= now], key=lambda i: (i.get("order", 0), i["created"]))
            if ready:
                self.start(ready[0]["id"])

        def follow(self, st):
            pt = st.get("point")
            if self.wid:
                b = bounds(self.wid)
                if b and (b != self.lastb or pt != getattr(self, "lastpt", None)):
                    self.lastb, self.lastpt = b, pt; self.place(*b, pt)
                elif b is None and self.lastb:
                    for e in self.edges + [self.ring]:
                        e.orderOut_(None)
                    self.lastb = None
            elif self.msgrect and getattr(self, "placed_pt", "x") != pt:
                self.place(*self.msgrect, None); self.placed_pt = pt

        def start(self, iid):
            def claim(q):
                i = find(q, iid)
                if i and i["state"] == "waiting":
                    i["state"] = "showing"; i["shown_at"] = time.time(); return dict(i)
            i = mutate(claim)
            if not i:
                return
            self.cur, self.busy, self.rev, self.wid, self.lastb, self.msgrect = iid, True, -1, None, None, None
            threading.Thread(target=self.prepare, args=(i,), daemon=True).start()

        def prepare(self, i):
            try:
                self._prepare(i)
            except Exception as e:
                import traceback; traceback.print_exc()
                AppHelper.callAfter(self.shown, i["id"], None, vis_cg(target_screen()))

        def _prepare(self, i):
            print(time.strftime("%H:%M:%S"), "show", i["id"], flush=True)
            front = AppKit.NSWorkspace.sharedWorkspace().frontmostApplication()
            prev = front.localizedName() if front else None
            w, note = None, None
            if i.get("app"):
                if i.get("tab"):
                    subprocess.run(["chrometabs", "go", i["tab"]], capture_output=True, timeout=30)
                w = pick_window(i)
                if not w:
                    note = f"window not found: {i['app']} {i.get('window_title') or ''}".strip()
            s = target_screen(); vx, vy, vw, vh = vis_cg(s)
            saved = None
            if w:
                saved = {"id": w["id"], "x": w["x"], "y": w["y"], "w": w["w"], "h": w["h"], "min": w["min"]}
                if w["min"]:
                    macro("win-restore", w["id"])
                m = 30
                ww, wh = min(vw - 2 * m - 2 * B, 1800), min(vh - 2 * m - BAR - 2 * B, 1250)
                wx, wy = vx + (vw - ww) / 2, vy + BAR + B + m + (vh - 2 * m - BAR - 2 * B - wh) / 2
                macro("win-move", str(int(wx)), str(int(wy)), str(int(ww)), str(int(wh)), w["id"])
                macro("win-top", w["id"])

            def save(q):
                x = find(q, i["id"])
                if x:
                    x["prev_app"], x["saved"] = prev, saved
                    if note:
                        x["note"] = note
            mutate(save)
            AppHelper.callAfter(self.shown, i["id"], w["id"] if w else None, (vx, vy, vw, vh))
            if w:      # the frame is up already; fronting goes through the guard, which waits for his still moment
                front_app(i["app"])
                macro("win-top", w["id"])

        def shown(self, iid, wid, v):
            print(time.strftime("%H:%M:%S"), "shown", iid, wid, flush=True)
            self.busy = False
            self.build(); self.wid = wid
            if not wid:
                vx, vy, vw, vh = v
                self.msgrect = (vx + (vw - 1000) / 2, vy + (vh - BAR) / 2 - 40, 1000, 0)
                self.placed_pt = "x"
            self.rev = -1

        def end(self, i):
            self.teardown()
            self.busy, self.ending = True, True
            iid = self.cur

            def back():
                print(time.strftime("%H:%M:%S"), "end", iid, (i or {}).get("state"), (i or {}).get("saved"), (i or {}).get("prev_app"), flush=True)
                if i and i.get("saved"):
                    s = i["saved"]
                    macro("win-move", str(int(s["x"])), str(int(s["y"])), str(int(s["w"])), str(int(s["h"])), s["id"])
                    if s.get("min"):
                        macro("win-minimize", s["id"])
                if i and i.get("prev_app") and i.get("prev_app") != i.get("app"):
                    front_app(i["prev_app"])
                AppHelper.callAfter(self.ended, iid)
            threading.Thread(target=back, daemon=True).start()

        def ended(self, iid):
            self.cur, self.busy, self.ending, self.wid = None, False, False, None

        def speak(self, words):
            def go():
                try:
                    if "ON" in subprocess.run(["voiceengine", "status"], capture_output=True, text=True, timeout=5).stdout:
                        subprocess.Popen(["langsay", "en", words], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                except Exception:
                    pass
            if words:
                threading.Thread(target=go, daemon=True).start()

    def watcher(ctl):      # the wait-for tests and the input lock, off the main thread
        while True:
            ctl.lockflag = lock_on()
            for i in [x for x in load()["items"] if x["state"] in ACTIVE]:
                wf = step_of(i)[0].get("wait_for")
                if not wf:
                    continue
                try:
                    ok = subprocess.run(["/bin/sh", "-c", wf], capture_output=True, timeout=20).returncode == 0
                except Exception:
                    ok = False
                if ok:
                    k = i.get("step", 0)
                    mutate(lambda q, iid=i["id"], k=k: advance(q, iid) if (find(q, iid) or {}).get("step", 0) == k else None)
            time.sleep(1.5)

    app = AppKit.NSApplication.sharedApplication()
    app.setActivationPolicy_(AppKit.NSApplicationActivationPolicyAccessory)
    ctl = Ctl()

    def reset(q):      # a crash or restart: what was showing waits again
        for i in q["items"]:
            if i["state"] == "showing":
                i["state"] = "waiting"
    mutate(reset)
    threading.Thread(target=watcher, args=(ctl,), daemon=True).start()
    NSTimer.scheduledTimerWithTimeInterval_target_selector_userInfo_repeats_(0.25, ctl.t, "tick:", None, True)
    print(time.strftime("%H:%M:%S"), "needmarko daemon up", os.getpid(), flush=True)
    AppHelper.runEventLoop()

# ---------------------------------------------------------------- the commands

WORD = {"done": 0, "timeout": 1, "cancelled": 2, "dismissed": 2}


def wait(iid, timeout=None):
    t0 = time.time()
    while True:
        i = find(load(), iid)
        if not i:
            print("cancelled"); return 2
        if i["state"] not in ACTIVE:
            print(i["state"]); return WORD.get(i["state"], 2)
        if i["state"] == "waiting" and not daemon_alive():
            ensure_daemon()
        if timeout and time.time() - t0 > timeout:
            print("waiting"); return 3
        time.sleep(0.4)


def point(s):
    if not s:
        return None
    x, y = s.split(",")
    return [float(x), float(y)]


def main(argv):
    import argparse
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(__doc__); return 0
    cmd = argv[0]
    if cmd == "daemon":
        daemon(); return 0
    if cmd in ("update", "next", "done", "cancel", "wait", "status") and len(argv) > 1:
        iid = argv[1]
        if not find(load(), iid):
            print(f"no item {iid}", file=sys.stderr); return 4
        if cmd == "next":
            mutate(lambda q: advance(q, iid)); return 0
        if cmd == "done":
            mutate(lambda q: advance(q, iid, force_done=True)); return 0
        if cmd == "cancel":
            mutate(lambda q: finish(find(q, iid), "cancelled") if find(q, iid)["state"] in ACTIVE else None); return 0
        if cmd == "wait":
            p = argparse.ArgumentParser(); p.add_argument("--timeout", type=float)
            return wait(iid, p.parse_args(argv[2:]).timeout)
        if cmd == "status":
            i = find(load(), iid)
            print(json.dumps(i) if "--json" in argv else f"{i['state']}  step {step_of(i)[1]}/{step_of(i)[2]}  {step_of(i)[0].get('do')}")
            return 0
        p = argparse.ArgumentParser(prog="needmarko update")
        p.add_argument("--do"); p.add_argument("--why"); p.add_argument("--wait-for"); p.add_argument("--point")
        a = p.parse_args(argv[2:])

        def up(q):
            i = find(q, iid); st = step_of(i)[0] if i.get("steps") else i
            for k, v in (("do", a.do), ("why", a.why), ("wait_for", a.wait_for)):
                if v is not None:
                    st[k] = v
            if a.point is not None:
                st["point"] = point(a.point)
            i["rev"] = i.get("rev", 0) + 1
        mutate(up); return 0
    if cmd in ("list", "status"):
        q = load(); act = sorted([i for i in q["items"] if i["state"] in ACTIVE], key=lambda i: (i.get("order", 0), i["created"]))
        if "--json" in argv:
            print(json.dumps(act, indent=1)); return 0
        if not act:
            print("nothing waiting for Marko"); return 0
        for i in act:
            st, k, n = step_of(i)
            sn = f" (not now, again in {int(i['snooze_until'] - time.time())} s)" if i.get("snooze_until", 0) > time.time() else ""
            print(f"{i['id']}  {i['state']}{sn}  {time.strftime('%H:%M', time.localtime(i['created']))}  {i.get('who') or '-'}  "
                  f"{i.get('app') or 'message'}  step {k}/{n}: {st.get('do')}")
        return 0
    if cmd == "log":
        n = int(argv[1]) if len(argv) > 1 else 20
        try:
            print("".join(open(LOG).readlines()[-n:]), end="")
        except FileNotFoundError:
            pass
        return 0
    if cmd == "ask":
        argv = argv[1:]
    p = argparse.ArgumentParser(prog="needmarko")
    p.add_argument("--do"); p.add_argument("--why", default=""); p.add_argument("--app"); p.add_argument("--window-title")
    p.add_argument("--profile"); p.add_argument("--tab"); p.add_argument("--point"); p.add_argument("--wait-for")
    p.add_argument("--timeout", type=float, default=1800); p.add_argument("--who", default=os.environ.get("NEEDMARKO_WHO", ""))
    p.add_argument("--id"); p.add_argument("--steps"); p.add_argument("--once", action="store_true")
    p.add_argument("--no-wait", action="store_true")
    a = p.parse_args(argv)
    steps = json.load(open(a.steps)) if a.steps else []
    for s in steps:
        if "point" in s and isinstance(s["point"], str):
            s["point"] = point(s["point"])
    if not a.do and not steps:
        p.error("--do or --steps is needed")
    iid = a.id or "nm-" + uuid.uuid4().hex[:6]
    now = time.time()
    item = {"id": iid, "who": a.who, "app": a.app, "window_title": a.window_title, "profile": a.profile, "tab": a.tab,
            "do": a.do or steps[0].get("do", ""), "why": a.why, "wait_for": a.wait_for, "point": point(a.point),
            "steps": steps, "step": 0, "rev": 0, "once": a.once, "created": now, "state": "waiting",
            "deadline": now + a.timeout if a.timeout else None}

    def add(q):
        if find(q, iid) and find(q, iid)["state"] in ACTIVE:
            return False
        q["items"] = [i for i in q["items"] if i["id"] != iid]
        item["order"] = max([x.get("order", 0) for x in q["items"]] + [0]) + 1
        q["items"].append(item); return True
    if not mutate(add):
        print(f"{iid} is already waiting", file=sys.stderr); return 4
    ensure_daemon()
    if a.no_wait:
        print(iid); return 0
    try:
        return wait(iid)
    except KeyboardInterrupt:
        mutate(lambda q: finish(find(q, iid), "cancelled") if find(q, iid)["state"] in ACTIVE else None)
        print("cancelled"); return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
