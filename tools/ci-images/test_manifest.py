import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch

import manifest


class ManifestTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(dir=manifest.ROOT)
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.pubspec = self.root / "apps/mobile/pubspec.yaml"
        self.pubspec.parent.mkdir(parents=True)
        self.pubspec.write_text("name: example\n")
        self.gradle = self.root / "apps/mobile/android/app/build.gradle.kts"
        self.gradle.parent.mkdir(parents=True)
        self.gradle.write_text("plugins {}\n")
        self.lock = self.root / "pubspec.lock"
        self.lock.write_text("packages: {}\n")
        self.tracked = "\0".join([
            "apps/mobile/pubspec.yaml",
            "apps/mobile/android/app/build.gradle.kts",
        ]).encode()
        self.mock = patch.object(
            manifest.subprocess, "check_output", return_value=self.tracked
        )
        self.mock.start()
        self.addCleanup(self.mock.stop)

    def test_fingerprint_detects_dependency_input_change(self):
        before = manifest.fingerprint(self.root, "mobile")
        self.gradle.write_text("plugins { changed }\n")
        self.assertNotEqual(before, manifest.fingerprint(self.root, "mobile"))

    def test_mobile_manifest_requires_and_fingerprints_actual_lock(self):
        source = "a" * 40
        with self.assertRaises(ValueError):
            manifest.manifest(self.root, "mobile", source)
        before = manifest.manifest(self.root, "mobile", source, self.lock)
        self.lock.write_text("packages: {other: value}\n")
        after = manifest.manifest(self.root, "mobile", source, self.lock)
        self.assertNotEqual(before["resolved_pub_lock_sha256"],
                            after["resolved_pub_lock_sha256"])
        with self.assertRaises(ValueError):
            manifest.manifest(self.root, "mobile", "main", self.lock)

    def test_new_tracked_definition_changes_input_set(self):
        before = manifest.fingerprint(self.root, "mobile")
        extra = self.gradle.parent / "extra.gradle"
        extra.write_text("// additional build definition\n")
        manifest.subprocess.check_output.return_value = (
            self.tracked + b"\0apps/mobile/android/app/extra.gradle"
        )
        self.assertNotEqual(before, manifest.fingerprint(self.root, "mobile"))


if __name__ == "__main__":
    unittest.main()
