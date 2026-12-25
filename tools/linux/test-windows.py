"""Exercise GTK grabs and session restoration on a private X server."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


def check(binary, directory):
    env = dict(os.environ, GDK_BACKEND="x11", GDK_SCALE="1",
               SCRATCH_FILE=str(directory / "pad.json"), XDG_CURRENT_DESKTOP="sway")
    layout = directory / "pad.json.windows"

    def x(*args):
        return subprocess.check_output(["xdotool", *map(str, args)], text=True).strip()

    def wait_for(predicate):
        deadline = time.monotonic() + 12
        while app.poll() is None and time.monotonic() < deadline:
            if result := predicate():
                return result
            time.sleep(0.08)
        raise RuntimeError(f"window state did not settle, exit={app.poll()}, "
                           f"layout={layout.read_text() if layout.exists() else 'missing'}")

    def window(title):
        def find():
            try:
                return x("search", "--all", "--onlyvisible", "--pid", app.pid, "--name", f"^{title}$")
            except subprocess.CalledProcessError:
                return None
        return wait_for(find).splitlines()[0]

    def tabs():
        if not layout.exists():
            return []
        return [w["tabs"] for w in json.loads(layout.read_text())["windows"]]

    def quit_app():
        x("key", "ctrl+q")
        if app.wait(timeout=10):
            raise RuntimeError("Scratch failed to quit")

    app = subprocess.Popen([binary], env=env)
    try:
        first = window("Scratchpad")
        # Xvfb's default keycode 76 is F10. Some xdotool versions synthesize
        # Alt+F10 when given the symbol. Return activates the first menu item.
        x("windowfocus", first, "key", "76", "sleep", .4, "key", "Return")
        window("Untitled")
        x("key", "ctrl+shift+n")
        second = window("Untitled 2")
        # The tiling frame has no theme-dependent shadow margins. Put the
        # windows side by side and release over the first tab of the left one.
        x("windowmove", first, 0, 0, "windowmove", second, 1150, 0)
        time.sleep(0.4)
        x("mousemove", 1450, 22, "mousedown", 1, "sleep", .2,
          "mousemove", 1460, 22, "sleep", .15, "mousemove", 1470, 110, "sleep", .3,
          "mousemove", 350, 22, "sleep", .2, "mousemove", 330, 22, "sleep", .2, "mouseup", 1)
        wait_for(lambda: len(tabs()) == 1 and len(tabs()[0]) == 3)
        assert window("Untitled 2") == first
        x("windowfocus", first, "key", "ctrl+shift+n")
        third = window("Untitled 3")
        x("windowfocus", third)
        wait_for(lambda: len(tabs()) == 2)
        quit_app()
        saved = tabs()
        app = subprocess.Popen([binary], env=env)
        top = window("Untitled 3")
        assert window("Untitled 2") != top
        x("windowfocus", top)
        quit_app()
        assert sorted(tabs()) == sorted(saved)
    finally:
        if app.poll() is None:
            app.kill()
            app.wait()


if __name__ == "__main__":
    if len(sys.argv) == 2:
        # Never send input to the user's desktop.
        subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 2300x1000x24 -nolisten tcp",
                        sys.executable, __file__, sys.argv[1], "--isolated"], check=True)
    elif len(sys.argv) == 3 and sys.argv[2] == "--isolated":
        with tempfile.TemporaryDirectory(prefix="scratch-windows-") as root:
            check(Path(sys.argv[1]).resolve(strict=True), Path(root))
        print("GTK tab transfer and session restoration passed")
    else:
        sys.exit("Usage: python3 tools/linux/test-windows.py ./scratch")
