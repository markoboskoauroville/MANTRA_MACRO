"""The input lock on a port of its own, beside the installed app (tests/LockHost.swift): built once, its own home, its log inside it."""
import json, os, shutil, subprocess, tempfile, time, urllib.request
import Quartz

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
EXE = ROOT + "/build/t/LockHost"


def build():
    r = subprocess.run(["sh", ROOT + "/tests/run_editor_tests.sh"], env=dict(os.environ, TESTS="LockHost", NO_RUN="1"), capture_output=True, text=True)
    if r.returncode:
        raise SystemExit("LockHost does not build:\n" + r.stdout + r.stderr)


class Host:
    def __init__(self, port=8899):
        self.url, self.home = f"http://127.0.0.1:{port}", tempfile.mkdtemp()
        os.makedirs(self.home + "/.mantra_macro")
        env = dict(os.environ, LOCKHOST_PORT=str(port), CFFIXED_USER_HOME=self.home, MACRO_SPOT_CAPTURE="1")
        self.p = subprocess.Popen([EXE], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(self.home + "/log", "w"), text=True)
        up = self.p.stdout.readline().strip()
        if up != "up true":
            self.close()
            raise SystemExit(f"LockHost: {up or open(self.home + '/log').read()[-300:]} (up false = this terminal has no Accessibility)")
        for _ in range(50):                              # the port opens a moment after
            try:
                self.call("GET", "/status")
                return
            except OSError:
                time.sleep(0.05)
        raise SystemExit("LockHost does not answer")

    def call(self, method, path, body=None):
        r = urllib.request.Request(self.url + path, method=method, data=json.dumps(body).encode() if body is not None else None)
        try:
            with urllib.request.urlopen(r, timeout=5) as a:
                return json.loads(a.read())
        except urllib.error.HTTPError as e:
            return json.loads(e.read())

    def shows(self, x, y):
        """what a click of a macro asks of the spotlight, without the click"""
        self.p.stdin.write(f"{x} {y}\n")
        self.p.stdin.flush()
        return self.p.stdout.readline().strip()

    def windows(self):
        """its windows on the screen: (title, x, y, w, h)"""
        out = []
        for w in Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionOnScreenOnly, Quartz.kCGNullWindowID) or []:
            if int(w["kCGWindowOwnerPID"]) == self.p.pid:
                b = w["kCGWindowBounds"]
                out.append((w.get("kCGWindowName") or "", b["X"], b["Y"], b["Width"], b["Height"]))
        return out

    def close(self):
        try:
            self.call("POST", "/release-all", {})
        except Exception:
            pass
        self.p.kill()                                    # its key filter goes with it
        self.p.wait()
        shutil.rmtree(self.home, ignore_errors=True)
