"""Exercise the native bridge launcher in a disposable install."""
import ctypes
import fcntl
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
NAMES = ["codex", "opencode", "claude", "agy"]
# Report the real process state, then echo each inherited stream until EOF.
PROBE = """
import os, selectors, socket, sys
names = sys.argv[3:]
socks = {int(n): socket.socket(fileno=int(n)) for n in names if n != "-1"}
opened = []
for n in range(256):
    try:
        os.fstat(n)
        opened.append(n)
    except OSError:
        pass
info = repr(dict(argv=sys.argv[1:], fds=opened, cwd=os.getcwd(), env=dict(os.environ), pgid=os.getpgrp() == os.getpid()))
for s in socks.values():
    s.sendall(info.encode() + b"\\n")
for s in socks.values():
    while data := s.recv(4096):
        s.sendall(data)
"""


class BridgeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.build.cleanup)
        lib = Path(cls.build.name) / "bridge.so"
        subprocess.run([os.environ.get("CC", "clang"), "-std=c17", "-Wall", "-Wextra", "-Werror", "-shared", "-fPIC",
                        ROOT / "src/agents/bridge.c", "-o", lib], check=True)
        cls.lib = ctypes.CDLL(str(lib))
        cls.lib.scratch_bridge_start.argtypes = [ctypes.c_char_p, ctypes.c_size_t] * 2 + [
            ctypes.POINTER(ctypes.c_int32), ctypes.c_size_t]
        cls.lib.scratch_bridge_reap.argtypes = [ctypes.c_int32, ctypes.c_uint8]
        cls.lib.scratch_bridge_stop.argtypes = [ctypes.c_int32]

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.app = self.root / "app/scratch"
        self.write(self.app, "")
        self.home = self.root / "home"
        self.home.mkdir()
        # A folder with Python alone. The real one may also contain agent CLIs.
        self.python = self.root / "python"
        self.python.mkdir()
        (self.python / "python3").symlink_to(os.path.realpath(sys.executable))

    def write(self, path, text, mode=0o755):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        path.chmod(mode)

    def script(self, text=PROBE):
        self.write(self.app.parent / "tools/agent_drafts.py", text, 0o644)

    def agents(self, *names, folder="home/.local/bin"):
        for name in names:
            self.write(self.root / folder / name, "#!/bin/sh\n")

    def start(self, library="/library.json", **env):
        base = {"HOME": str(self.home), "PATH": env.pop("PATH", str(self.python)), **env}
        fds = (ctypes.c_int32 * 4)()
        exe, lib = os.fsencode(self.app), os.fsencode(library)
        with patch.dict(os.environ, base, clear=True):
            pid = self.lib.scratch_bridge_start(exe, len(exe), lib, len(lib), fds, 4)
        if pid > 0:
            self.addCleanup(self.lib.scratch_bridge_stop, pid)
        return pid, list(fds)

    def sockets(self, fds):
        out = []
        for fd in fds:
            if fd < 0:
                out.append(None)
                continue
            self.assertTrue(fcntl.fcntl(fd, fcntl.F_GETFL) & os.O_NONBLOCK)
            self.assertTrue(fcntl.fcntl(fd, fcntl.F_GETFD) & fcntl.FD_CLOEXEC)
            s = socket.socket(fileno=fd)
            s.settimeout(10)
            self.addCleanup(s.close)
            out.append(s)
        return out

    def report(self, sock):
        with sock.makefile("rb") as f:
            return eval(f.readline(), {"__builtins__": {}})

    def test_order_descriptors_environment_and_shutdown(self):
        self.script()
        self.agents(*NAMES)
        leak = os.open(self.app, os.O_RDONLY)
        self.addCleanup(os.close, leak)
        os.set_inheritable(leak, True)
        pid, fds = self.start(SCRATCH_UPDATES="/private", APPIMAGE="/image", KEEP="yes",
                              LD_LIBRARY_PATH=f"{self.app.parent}:/usr/lib")
        self.assertGreater(pid, 0)
        socks = self.sockets(fds)
        for i, s in enumerate(socks):
            info = self.report(s)
            self.assertEqual(info["argv"], ["--bridge", "/library.json", "3", "4", "5", "6"])
            self.assertEqual(info["fds"], [0, 1, 2, 3, 4, 5, 6])
            self.assertTrue(info["pgid"])
            self.assertEqual(info["env"]["KEEP"], "yes")
            for name in ("SCRATCH_UPDATES", "APPIMAGE", "LD_LIBRARY_PATH"):
                self.assertNotIn(name, info["env"])
            s.sendall(b"ping %d" % i)
        for i, s in enumerate(socks):
            self.assertEqual(s.recv(99), b"ping %d" % i)
            s.close()
        begin = time.monotonic()
        self.lib.scratch_bridge_stop(pid)
        self.assertLess(time.monotonic() - begin, 3)
        with self.assertRaises(ChildProcessError):
            os.waitpid(pid, os.WNOHANG)
        self.lib.scratch_bridge_stop(pid)

    def test_only_installed_agents_receive_a_stream(self):
        self.script()
        self.agents("opencode", "agy")
        if any(shutil.which(n, path="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/snap/bin") for n in NAMES):
            self.skipTest("an agent is installed system-wide")
        pid, fds = self.start()
        self.assertGreater(pid, 0)
        self.assertEqual([fd >= 0 for fd in fds], [False, True, False, True])
        info = self.report(self.sockets(fds)[1])
        self.assertEqual(info["argv"][2:], ["-1", "4", "-1", "6"])
        self.assertEqual(info["fds"], [0, 1, 2, 4, 6])

    def test_failures_leave_no_open_streams(self):
        def count():
            return len(os.listdir("/dev/fd"))
        before = count()
        self.agents(*NAMES)
        self.assertEqual(self.start(), (-1, [-1] * 4))
        self.write(self.app.parent / "bridge/scratch-bridge", "not executable format\0")
        self.assertEqual(self.start(), (-4, [-1] * 4))
        self.assertEqual(count(), before)

    def test_working_directory_is_never_searched(self):
        planted = self.root / "planted"
        self.write(planted / "tools/agent_drafts.py", PROBE)
        self.write(planted / "bridge/scratch-bridge", "#!/bin/sh\n")
        self.agents(*NAMES, folder="planted")
        old = os.getcwd()
        self.addCleanup(os.chdir, old)
        os.chdir(planted)
        self.assertEqual(self.start(PATH=":.:")[0], -1)
        self.script()
        pid, fds = self.start("notes.json", PATH=f":.:{self.python}")
        if pid > 0:  # Some agents may be installed system-wide.
            info = self.report(next(s for s in self.sockets(fds) if s))
            self.assertEqual(info["argv"][1], str(planted / "notes.json"))
            self.assertTrue(all(p.startswith("/") for p in info["env"]["PATH"].split(":")))
        else:
            self.assertEqual(pid, -2)

    def test_packaged_helper_wins_and_untrusted_helper_is_refused(self):
        self.script("raise SystemExit(9)")
        self.agents(*NAMES)
        folder = "../Resources/bridge" if sys.platform == "darwin" else "bridge"
        self.app = self.root / "app/MacOS/scratch"
        self.write(self.app, "")
        helper = (self.app.parent / folder / "scratch-bridge").resolve()
        self.write(helper, f"#!{sys.executable}\n{PROBE}")
        pid, fds = self.start()
        self.assertGreater(pid, 0)
        self.assertEqual(self.report(self.sockets(fds)[0])["argv"][0], "--bridge")
        helper.chmod(0o777)
        self.assertEqual(self.start()[0], -1)

    def test_nvm_uses_newest_node(self):
        self.script()
        for version in ("v9.1.0", "v22.3.0", "v22.12.0"):
            self.agents("codex", folder=f"home/.nvm/versions/node/{version}/bin")
        pid, fds = self.start()
        self.assertGreater(pid, 0)
        path = self.report(self.sockets(fds)[0])["env"]["PATH"].split(":")
        nodes = [Path(p).parent.name for p in path if "/.nvm/" in p]
        self.assertEqual(nodes, ["v22.12.0", "v22.3.0", "v9.1.0"])

    def test_reconnect_can_reap_without_blocking_the_editor(self):
        self.script("import time\ntime.sleep(60)\n")
        self.agents(*NAMES)
        pid, fds = self.start()
        self.assertGreater(pid, 0)
        for sock in self.sockets(fds):
            sock.close()
        start = time.monotonic()
        for _ in range(100):
            self.assertEqual(self.lib.scratch_bridge_reap(pid, 0), 0)
        self.assertLess(time.monotonic() - start, 0.25)
        self.lib.scratch_bridge_reap(pid, 2)
        for _ in range(100):
            if self.lib.scratch_bridge_reap(pid, 0):
                break
            time.sleep(.01)
        with self.assertRaises(ChildProcessError):
            os.waitpid(pid, os.WNOHANG)

    def test_hung_helper_is_killed_and_reaped(self):
        self.script("import signal, time\nsignal.signal(signal.SIGTERM, signal.SIG_IGN)\ntime.sleep(60)\n")
        self.agents(*NAMES)
        pid, fds = self.start()
        for s in self.sockets(fds):
            s.close()
        time.sleep(.5)
        begin = time.monotonic()
        self.lib.scratch_bridge_stop(pid)
        self.assertLess(time.monotonic() - begin, 7)
        with self.assertRaises(ProcessLookupError):
            os.kill(pid, 0)

    @unittest.skipUnless("SCRATCH_APP" in os.environ, "needs a packaged or development build")
    def test_installed_app(self):
        """The real helper accepts --bridge, stays up, and exits when its streams close."""
        self.app = Path(os.environ["SCRATCH_APP"]).resolve()
        for name in NAMES:
            self.write(self.home / ".local/bin" / name, "#!/bin/sh\nexec cat >/dev/null\n")
        pid, fds = self.start(str(self.root / "library.json"))
        self.assertGreater(pid, 0)
        socks = self.sockets(fds)
        self.assertEqual(len([s for s in socks if s]), 4)
        for _ in range(30):
            time.sleep(.1)
            self.assertEqual(os.waitpid(pid, os.WNOHANG)[0], 0, "the helper exited at startup")
        for s in socks:
            s.close()
        begin = time.monotonic()
        self.lib.scratch_bridge_stop(pid)
        self.assertLess(time.monotonic() - begin, 3.9)


if __name__ == "__main__":
    unittest.main()
