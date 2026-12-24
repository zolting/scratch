#!/usr/bin/python3 -I
"""AppImage launcher. Only the supervisor downloads or replaces executables."""
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

ROOT = Path(__file__).resolve().parent
REPO = "zolting/scratch"
ASSET = "Scratch-" + {"x86_64": "x86_64", "aarch64": "arm64", "arm64": "arm64"}[platform.machine()] + ".AppImage"
LIMIT = 256 * 1024 * 1024
DAY = 86400


def write(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name, path)


def request(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Scratch-Updater"})
    return urllib.request.urlopen(req, timeout=25)


def fetch(url, limit=65536):
    with request(url) as response:
        data = response.read(limit + 1)
        if len(data) > limit:
            raise ValueError("Response too large")
        return data


def sequence(tag, channel):
    pattern = r"v(\d+)\.(\d+)\.(\d+)" if channel == "Stable" else r"nightly-(\d+)"
    match = re.fullmatch(pattern, tag, re.ASCII)
    if not match:
        raise ValueError("Unexpected version")
    return tuple(map(int, match.groups()))


def verified_manifest(base, tag, channel, key):
    data = fetch(base + "update.json")
    signature = fetch(base + "update.sig", 64)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "manifest"
        path.write_bytes(data)
        sig = Path(tmp) / "signature"
        sig.write_bytes(signature)
        subprocess.run(["/usr/bin/openssl" if sys.platform == "linux" else "openssl", "pkeyutl", "-verify", "-rawin",
                        "-pubin", "-inkey", key, "-in", path, "-sigfile", sig],
                       check=True, stdout=subprocess.DEVNULL)
    info = json.loads(data)
    if info["tag"] != tag or info["channel"] != channel:
        raise ValueError("Release mismatch")
    digest = info["sha256"][ASSET]
    if not re.fullmatch("[0-9a-f]{64}", digest):
        raise ValueError("Bad digest")
    return digest


def discover(channel, current, installed, seen):
    api = f"https://api.github.com/repos/{REPO}/releases"
    if channel == "Stable":
        tag = json.loads(fetch(api + "/latest", 1048576))["tag_name"]
    else:
        releases = json.loads(fetch(api + "?per_page=30", 4194304))
        tags = [r["tag_name"] for r in releases if r["prerelease"] and
                not r["draft"] and re.fullmatch(r"nightly-[0-9]+", r["tag_name"])]
        tag = max(tags, key=lambda t: sequence(t, channel))
    number = sequence(tag, channel)
    if channel == installed and number <= sequence(current, channel):
        return None
    if seen and number < sequence(seen, channel):
        raise ValueError("Older release")
    base = f"https://github.com/{REPO}/releases/download/{tag}/"
    return tag, base + ASSET, verified_manifest(base, tag, channel, ROOT / "update.pub")


def matches(path, digest):
    if not path.is_file() or path.is_symlink() or path.stat().st_size > LIMIT:
        return False
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(262144), b""):
            h.update(chunk)
    return h.hexdigest() == digest


def download(release, stage):
    _, url, digest = release
    if matches(stage, digest):
        return
    with tempfile.NamedTemporaryFile(dir=stage.parent, delete=False) as f:
        tmp = Path(f.name)
    try:
        with request(url) as src, tmp.open("wb") as f:
            while chunk := src.read(262144):
                if f.tell() + len(chunk) > LIMIT:
                    raise ValueError("Update too large")
                f.write(chunk)
            f.flush()
            os.fsync(f.fileno())
        if not matches(tmp, digest):
            raise ValueError("Update verification failed")
        tmp.chmod(0o755)
        os.replace(tmp, stage)
    finally:
        tmp.unlink(missing_ok=True)


def replace(image, stage, digest, args, ready):
    if not matches(stage, digest):
        raise ValueError("Staged update changed")
    backup = image.with_suffix(".AppImage.previous")
    with tempfile.TemporaryDirectory(dir=image.parent) as tmp:
        copy = Path(tmp) / "previous"
        shutil.copy2(image, copy)
        os.replace(copy, backup)
    os.replace(stage, image)
    env = os.environ.copy()
    for name in ("APPIMAGE", "APPDIR", "ARGV0", "OWD"):
        env.pop(name, None)
    try:
        child = subprocess.Popen([image, *args], env=dict(env, SCRATCH_BOOT=str(ready)))
        while child.poll() is None:
            if ready.exists():
                # Desktop launchers can scope the entire process tree to the
                # original PID. Keep it alive until the new session exits.
                return child.wait()
            time.sleep(.2)
        if ready.exists():
            return child.returncode
    except OSError:
        pass
    os.replace(backup, image)
    return subprocess.Popen([image, *args], env=dict(env, SCRATCH_ROLLBACK="1")).wait()


def install(image, home):
    directory = home / ".local/share/scratch"
    target = directory / "Scratch.AppImage"
    if target == image or target.exists() or not shutil.which("zenity"):
        return image
    if subprocess.call(["zenity", "--question", "--title=Scratch",
                        "--text=Install Scratch for your account and add it to Applications?",
                        "--ok-label=Install", "--cancel-label=Run once"]):
        return image
    directory.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=directory) as tmp:
        copy = Path(tmp) / "Scratch"
        shutil.copyfile(image, copy)
        copy.chmod(0o755)
        os.replace(copy, target)
    icon = directory / "scratch.png"
    shutil.copyfile(ROOT / "scratch.png", icon)
    apps = home / ".local/share/applications"
    apps.mkdir(parents=True, exist_ok=True)
    exe = str(target).replace("%", "%%")
    write(apps / "scratch-blood.desktop", (
        f'[Desktop Entry]\nType=Application\nName=Scratch\nExec="{exe}"\n'
        f'Icon={icon}\nTerminal=false\nCategories=Utility;TextEditor;\n').encode())
    return target


class Updates:
    def __init__(self, folder, session, tag, channel):
        self.session = session
        self.prefs = folder / "updates.json"
        self.stage = folder / "pending.AppImage"
        self.tag, self.installed = tag, channel
        self.config = dict(channel=channel, automatic=True, download=True, seen={})
        if self.prefs.exists():
            try:
                self.config.update(json.loads(self.prefs.read_text()))
            except (ValueError, OSError, TypeError):
                pass
        self.release = self.job = None
        self.serial = 1
        self.due = 0
        self.status("idle")

    def status(self, phase):
        self.phase = phase
        state = {k: self.config[k] for k in ("channel", "automatic", "download")}
        state.update(version=self.tag, phase=phase, target=self.release[0] if self.release else "")
        write(self.session / "status", json.dumps(state).encode())

    def save(self):
        write(self.prefs, json.dumps(self.config).encode())

    def start_download(self, pool):
        self.status("downloading")
        self.job = pool.submit(download, self.release, self.stage)

    def tick(self, pool):
        cmd = self.session / f"command-{self.serial}"
        if cmd.exists():
            action = cmd.read_text()
            cmd.unlink()
            self.serial += 1
            if action in ("automatic", "download"):
                self.config[action] = not self.config[action]
                self.save()
                self.status(self.phase)
                if action == "download" and self.config[action] and self.phase == "available":
                    self.start_download(pool)
            elif action in ("Stable", "Nightly") and action != self.config["channel"]:
                self.config["channel"] = action
                self.save()
                self.release = self.job = None
                self.status("idle")
                action = "check"
            if action == "fetch" and self.phase == "available":
                self.start_download(pool)
            if action == "check" and not self.job:
                self.due = 0
        else:
            action = ""
        if self.job and self.job.done():
            job, self.job = self.job, None
            try:
                result = job.result()
                if self.phase == "downloading":
                    self.status("ready")
                elif not result:
                    self.status("current")
                else:
                    self.release = result
                    self.config["seen"][self.config["channel"]] = result[0]
                    self.save()
                    if self.config["download"]:
                        self.start_download(pool)
                    else:
                        self.status("available")
            except Exception as error:
                print("Scratch update failed:", error, file=sys.stderr)
                self.release = None
                self.status("error")
        if not self.job and (action == "check" or
                             (self.config["automatic"] and time.monotonic() >= self.due)):
            self.due = time.monotonic() + DAY
            self.release = None
            self.status("checking")
            channel = self.config["channel"]
            self.job = pool.submit(discover, channel, self.tag, self.installed,
                                   self.config["seen"].get(channel))


def main():
    args = sys.argv[1:]
    env = os.environ.copy()
    env["LD_LIBRARY_PATH"] = str(ROOT) + ":" + env.get("LD_LIBRARY_PATH", "/usr/lib")
    binary = ROOT / "scratch"
    if "APPIMAGE" not in env or args[:2] == ["--blood-ui", "--snapshot"]:
        os.execve(binary, [binary, *args], env)
    image = Path(env["APPIMAGE"]).resolve()
    boot = os.environ.pop("SCRATCH_BOOT", "")
    rollback = os.environ.pop("SCRATCH_ROLLBACK", "")
    if not boot and not rollback:
        image = install(image, Path.home())
    folder = Path.home() / ".local/share/scratch"
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        session = Path(tmp)
        updates = Updates(folder, session, *(ROOT / "version").read_text().split())
        if rollback:
            updates.status("rollback")
            updates.due = time.monotonic() + DAY
        pool = concurrent.futures.ThreadPoolExecutor(max_workers=1)
        child = subprocess.Popen([binary, *args], env=dict(env, SCRATCH_UPDATES=tmp))
        while child.poll() is None:
            if (session / "started").exists():
                if boot:
                    Path(boot).touch()
                    boot = ""
                updates.tick(pool)
            time.sleep(.25)
        pool.shutdown(wait=False, cancel_futures=True)
        restart = session / "restart"
        if child.returncode == 0 and restart.exists() and updates.phase == "ready" and \
                restart.read_text() == updates.release[0]:
            try:
                return replace(image, updates.stage, updates.release[2], args, session / "boot")
            except (ValueError, OSError) as error:
                print("Could not apply update:", error, file=sys.stderr)
                os.execve(image, [image, *args], dict(os.environ, SCRATCH_ROLLBACK="1"))
        return child.returncode


if __name__ == "__main__":
    sys.exit(main())
