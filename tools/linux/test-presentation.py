"""Smoke-test the installed Linux presenters from a graphical Wayland session."""

import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import time


def check(binary, backend, override, expected):
    with tempfile.TemporaryDirectory(prefix="scratch-present-") as directory:
        env = dict(os.environ, GDK_BACKEND=backend, SCRATCH_FILE=f"{directory}/notes.json")
        env.pop("SCRATCH_PRESENT", None)
        if override:
            env["SCRATCH_PRESENT"] = override
        log = Path(directory) / "startup.log"
        with log.open("w") as output, subprocess.Popen(
            [binary], env=env, stdout=output, stderr=subprocess.STDOUT
        ) as app:
            try:
                deadline = time.monotonic() + 15
                while time.monotonic() < deadline and app.poll() is None:
                    if "Scratch presentation:" in log.read_text():
                        # Allow a late failure on the next frame to select Cairo.
                        time.sleep(1)
                        break
                    time.sleep(0.1)
                messages = log.read_text()
                paths = [line.split("Scratch presentation: ")[1] for line in messages.splitlines()
                         if "Scratch presentation: " in line]
                if app.poll() is not None or len(paths) != 1 or not paths[0].startswith(expected):
                    raise RuntimeError(f"{backend} ({override or 'auto'}) expected {expected}\n{messages}")
                print(f"{backend} ({override or 'auto'}) {paths[0]}", flush=True)
            finally:
                if app.poll() is None:
                    app.terminate()
                    try:
                        app.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        app.kill()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("--x11", action="store_true")
    args = parser.parse_args()
    binary = args.binary.resolve(strict=True)
    check(binary, "wayland", None, "Wayland Vulkan")
    check(binary, "wayland", "cairo", "Cairo readback")
    if args.x11:
        check(binary, "x11", None, "Cairo readback")
