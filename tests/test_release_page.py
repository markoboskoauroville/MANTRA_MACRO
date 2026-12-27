#!/usr/bin/env python3
"""test_release_page.py: the public page keeps offering the release. tools/check_live.sh must fail when the page's number or
the downloaded app is older than asked, pass when both are it; deploy_site.sh and release.sh must end in that check.
A small local server stands in for the page: nothing is published and the live site is not touched."""
import functools, http.server, os, plistlib, subprocess, sys, tempfile, threading

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHECK = os.path.join(ROOT, "tools", "check_live.sh")
bad = []


def ok(cond, what):
    print(("ok    " if cond else "FAIL  ") + what)
    cond or bad.append(what)


def site(d, page_v, app_v):
    app = os.path.join(d, "stage", "Macro Recorder (Mantra).app", "Contents")
    os.makedirs(app)
    with open(os.path.join(app, "Info.plist"), "wb") as f:
        plistlib.dump({"CFBundleShortVersionString": str(app_v)}, f)
    os.makedirs(os.path.join(d, "www", "download"))
    with open(os.path.join(d, "www", "index.html"), "w") as f:
        f.write('<p>Version <span id="app-version">%d</span></p>' % page_v)
    subprocess.run(["hdiutil", "create", "-quiet", "-srcfolder", os.path.join(d, "stage"), "-volname", "t",
                    os.path.join(d, "www", "download", "MacroRecorder.dmg")], check=True)


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


def check(page_v, app_v, want):
    with tempfile.TemporaryDirectory() as d:
        site(d, page_v, app_v)
        s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=os.path.join(d, "www")))
        threading.Thread(target=s.serve_forever, daemon=True).start()
        env = dict(os.environ, MACRO_SITE="http://127.0.0.1:%d" % s.server_address[1], MACRO_TRIES="1")
        r = subprocess.run([CHECK, str(want)], env=env, capture_output=True, text=True) if os.path.exists(CHECK) else None
        s.shutdown()
        return r.returncode if r else None


ok(check(74, 74, 74) == 0, "page and download are v74: passes")
ok(check(33, 74, 74) == 1, "the page says an older number: fails")
ok(check(74, 33, 74) == 1, "the download holds an older app: fails")
for name in ("deploy_site.sh", "release.sh"):
    p = os.path.join(ROOT, "tools", name)
    text = open(p).read() if os.path.exists(p) else ""
    ok("tools/check_live.sh" in text, name + " ends in the live check")
rel = os.path.join(ROOT, "tools", "release.sh")
ok(os.path.exists(rel) and all(w in open(rel).read() for w in ("tools/make_dmg.sh", "tools/deploy_site.sh", "gh release create", "--latest")),
   "release.sh does DMG, page and the Latest release in one command")
print("ALL OK" if not bad else "%d FAILED" % len(bad))
sys.exit(1 if bad else 0)
