import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import updater as u


class UpdaterTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.image = self.root / "Scratch.AppImage"
        self.stage = self.root / "pending.AppImage"
        self.old = b"#!/bin/sh\necho restored > \"$0.ok\"\n"
        self.image.write_bytes(self.old)
        self.image.chmod(0o755)
        self.data = b"#!/bin/sh\ntouch \"$SCRATCH_BOOT\"\n"
        self.digest = hashlib.sha256(self.data).hexdigest()

    def test_signature_and_architecture(self):
        private = self.root / "private"
        key = self.root / "key"
        meta = self.root / "update.json"
        sig = self.root / "update.sig"
        meta.write_text(json.dumps(dict(channel="Stable", tag="v1.0.0", sha256={u.ASSET: self.digest})))
        subprocess.run(["openssl", "genpkey", "-algorithm", "ED25519", "-out", private], check=True)
        subprocess.run(["openssl", "pkey", "-in", private, "-pubout", "-out", key], check=True)
        subprocess.run(["openssl", "pkeyutl", "-sign", "-rawin", "-inkey", private,
                        "-in", meta, "-out", sig], check=True)
        with patch.object(u, "fetch", side_effect=lambda name, *a: (self.root / name).read_bytes()):
            self.assertEqual(u.verified_manifest("", "v1.0.0", "Stable", key), self.digest)
            with self.assertRaises(ValueError):
                u.verified_manifest("", "v1.0.0", "Nightly", key)
            with patch.object(u, "ASSET", "wrong-arch"), self.assertRaises(KeyError):
                u.verified_manifest("", "v1.0.0", "Stable", key)
            meta.write_bytes(meta.read_bytes() + b" ")
            with self.assertRaises(subprocess.CalledProcessError):
                u.verified_manifest("", "v1.0.0", "Stable", key)

    def test_channels(self):
        self.assertGreater(u.sequence("v1.10.0", "Stable"), u.sequence("v1.9.9", "Stable"))
        with patch.object(u, "fetch", return_value=b'{"tag_name":"v1.0.1"}'):
            self.assertIsNone(u.discover("Stable", "v1.0.2", "Stable", None))
        versions = [{"tag_name": tag, "draft": False, "prerelease": True}
                    for tag in ["nightly-9", "nightly-10", "v1.0.1"]]
        with patch.object(u, "fetch", return_value=json.dumps(versions)), \
                patch.object(u, "verified_manifest", return_value=self.digest):
            self.assertEqual(u.discover("Nightly", "v1.0.0", "Stable", None)[0], "nightly-10")
            with self.assertRaises(ValueError):
                u.discover("Nightly", "v1.0.0", "Stable", "nightly-11")

    def test_install(self):
        with patch.object(u, "ROOT", self.root), patch.object(u.shutil, "which", return_value=True), \
                patch.object(u.subprocess, "call", return_value=0):
            (self.root / "scratch.png").write_bytes(b"icon")
            target = u.install(self.image, self.root)
            self.assertEqual(target.read_bytes(), self.old)
            desktop = (self.root / ".local/share/applications/scratch-blood.desktop").read_text()
            self.assertIn(str(target), desktop)
            self.assertTrue(os.access(target, os.X_OK))

    def test_tampering(self):
        with patch.object(u, "request", return_value=io.BytesIO(b"corrupt")), self.assertRaises(ValueError):
            u.download(("v1.0.0", "url", self.digest), self.stage)
        self.assertFalse(self.stage.exists())
        self.stage.write_bytes(b"corrupt")
        with self.assertRaises(ValueError):
            u.replace(self.image, self.stage, self.digest, [], self.root / "ready")
        self.assertEqual(self.image.read_bytes(), self.old)

    def test_restart_and_rollback(self):
        for data in [self.data, b"#!/bin/sh\nexit 1\n"]:
            self.image.write_bytes(self.old)
            digest = hashlib.sha256(data).hexdigest()
            with patch.object(u, "request", return_value=io.BytesIO(data)):
                u.download(("v1.0.0", "url", digest), self.stage)
            ready = self.root / "ready"
            self.assertEqual(u.replace(self.image, self.stage, digest, [], ready), 0)
            if data == self.data:
                self.assertEqual(self.image.read_bytes(), data)
                self.assertEqual(self.image.with_suffix(".AppImage.previous").read_bytes(), self.old)
                ready.unlink()
            else:
                self.assertEqual(self.image.read_bytes(), self.old)
                self.assertTrue(Path(str(self.image) + ".ok").exists())

    def test_launcher_stays_alive_after_first_frame(self):
        ready = self.root / "started"
        self.stage.write_bytes(self.data)
        with patch.object(u.subprocess, "Popen") as launch:
            launch.return_value.poll.return_value = None
            launch.return_value.wait.return_value = 0
            ready.touch()
            self.assertEqual(u.replace(self.image, self.stage, self.digest, [], ready), 0)
            launch.return_value.wait.assert_called_once()
            launch.assert_called_once()

    def test_daily_and_manual_checks(self):
        with u.concurrent.futures.ThreadPoolExecutor() as pool, \
                patch.object(u.time, "monotonic", return_value=1) as clock, \
                patch.object(u, "discover", return_value=None) as check:
            state = u.Updates(self.root, self.root, "v1.0.0", "Stable")
            state.tick(pool)
            state.job.result()
            state.tick(pool)
            self.assertEqual(state.phase, "current")
            clock.return_value += u.DAY
            state.tick(pool)
            state.job.result()
            self.assertEqual(check.call_count, 2)
            (self.root / "command-1").write_text("automatic")
            state.tick(pool)
            clock.return_value += u.DAY
            state.tick(pool)
            self.assertIsNone(state.job)
            (self.root / "command-2").write_text("check")
            state.tick(pool)
            state.job.result()
            self.assertEqual(check.call_count, 3)
            self.assertFalse(u.Updates(self.root, self.root, "v1.0.0", "Stable").config["automatic"])
