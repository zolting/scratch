"""Offline integration tests for the release binary. Run after building ./scratch."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

from epub_fixtures import build
from epub_probe import measure

BINARY = Path(os.environ.get("SCRATCH_APP", Path(__file__).resolve().parents[1] / "scratch")).resolve()


class ReaderTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.library = self.root / "pad.json"
        self.library.write_text("UNRELATED_NOTE_CANARY")

    def probe(self, case, status, eager_status=None):
        file = self.root / (case + ".epub")
        build(file, case)
        before = hashlib.sha256(file.read_bytes()).digest()
        result = subprocess.run([BINARY, "--epub-probe", file], capture_output=True,
                                env=dict(os.environ, SCRATCH_FILE=str(self.library)), timeout=15)
        self.assertEqual(result.returncode, int(status != "ok"), result)
        report = json.loads(result.stdout)
        self.assertEqual(report["status"], status, report)
        eager = subprocess.run([BINARY, "--epub-probe", file, "--eager"],
                               capture_output=True, timeout=15)
        reference = json.loads(eager.stdout)
        self.assertEqual(reference["status"], eager_status or status, reference)
        if status == "ok" and not eager_status:
            for key in ("opened", "order", "image_pages", "nonlinear", "text_bytes", "ignored_fonts"):
                self.assertEqual(report[key], reference[key], key)
        self.assertEqual(hashlib.sha256(file.read_bytes()).digest(), before)
        self.assertEqual(self.library.read_text(), "UNRELATED_NOTE_CANARY")
        self.assertFalse((self.root / "pad.json.lock").exists())
        for word in (b"CANARY", b"willows", b"Mara"):
            self.assertNotIn(word, result.stdout + result.stderr)
        return report

    def test_river(self):
        for case in ("river2", "river3", "revised", "empty-layout"):
            report = self.probe(case, "ok")
            self.assertEqual(report["opened"], ["OPS/the bend.xhtml"] +
                             [f"OPS/p{i}.xhtml" for i in range(1, 6)])
            self.assertEqual(report["nonlinear"], ["note"])
            self.assertGreater(report["first_text_ns"], 0)
            self.assertGreater(report["text_bytes"], 0)

    def test_incomplete_or_unsupported(self):
        for case, status in (("fixed", "fixed-layout"), ("item-fixed", "fixed-layout"),
                             ("protected", "protected"), ("bad-encryption", "protected"),
                             ("empty", "empty-text"), ("utf8", "invalid-utf8"),
                             ("escape", "invalid-path"), ("enhanced", "enhanced-deflate"),
                             ("missing", "missing-resource"), ("corrupt", "crc"),
                             ("chapter-crc", "crc"), ("duplicate-entry", "duplicate-entry"),
                             ("bad-mime", "invalid-mimetype"),
                             ("fixed-cdata", "fixed-layout"), ("deep", "depth-limit"),
                             ("truncated", "truncated"), ("blank", "incomplete-text"),
                             ("entry-limit", "entry-limit"), ("markup-limit", "markup-limit")):
            with self.subTest(case=case):
                self.probe(case, status)
        self.probe("bad-container", "invalid-container", "missing-resource")
        self.probe("all-images", "unsupported-spine", "no-linear-html")
        repeated = self.probe("duplicate", "ok", "duplicate-spine")
        self.assertEqual(repeated["order"][0], repeated["order"][-1])
        self.assertEqual(len(repeated["order"]), 7)
        report = self.probe("image-only", "ok")
        self.assertEqual(report["image_pages"], ["OPS/p1.xhtml"])
        self.assertEqual(report["order"][1], "OPS/p1.xhtml")
        self.assertNotIn("OPS/p1.xhtml", report["opened"])
        self.assertEqual(self.probe("mixed", "unsupported-spine")["unsupported"], ["map"])

    def test_resource_boundaries(self):
        for resource in ("markup", "entry", "spine", "linear-bytes", "count", "archive"):
            with self.subTest(resource=resource):
                self.probe(resource + "-at-limit", "ok")
        self.probe("spine-limit", "spine-limit")
        self.probe("linear-bytes-limit", "spine-bytes-limit")
        self.probe("count-limit", "entry-count-limit")

    def test_input_limit_and_symlink(self):
        file = self.root / "too-large.epub"
        with file.open("wb") as stream:
            stream.truncate(64 * 1024 ** 2 + 1)
        target = self.root / "valid.epub"
        build(target, "river3")
        link = self.root / "link.epub"
        link.symlink_to(target)
        for path in (file, link, self.root / "missing.epub", self.root):
            result = subprocess.run([BINARY, "--epub-probe", path], capture_output=True, timeout=5)
            self.assertEqual(result.returncode, 1)
            self.assertEqual(json.loads(result.stdout)["status"], "archive-limit" if path == file else "unreadable")

    def test_illustrated(self):
        self.assertTrue(self.probe("technical", "ok")["ignored_fonts"])
        for _ in range(3):
            elapsed = measure(BINARY, self.root / "technical.epub", cancel_delay=0)
            if elapsed is not None:
                self.assertLess(elapsed, 2000)
                return
        self.fail("No successful mid-open cancellation")

    def test_page(self):
        subprocess.run([BINARY, "--epub-page-probe"], check=True, timeout=20)


if __name__ == "__main__":
    unittest.main()
