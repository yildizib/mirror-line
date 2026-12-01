"""Check the manual feasibility gate against the actual workflow."""

import json
import io
from pathlib import Path
import shlex
import subprocess
import tarfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ManualPolicyTest(unittest.TestCase):
    def test_dispatch_is_separate_and_cannot_publish(self):
        workflow = json.loads(subprocess.check_output(
            ["ruby", "-rpsych", "-rjson", "-e",
             "puts JSON.generate(Psych.safe_load(File.read(ARGV[0])))",
             str(ROOT / ".github/workflows/ci.yml")], text=True))
        self.assertEqual(workflow["permissions"], {"contents": "read"})
        jobs = workflow["jobs"]
        manual = jobs["server-image-feasibility"]
        self.assertEqual(manual["if"],
                         "github.event_name == 'workflow_dispatch' && (inputs.mode == 'server' || inputs.mode == 'both')")
        for name, job in jobs.items():
            if name not in ("server-image-feasibility", "mobile-image-feasibility"):
                self.assertEqual(job["if"], "github.event_name != 'workflow_dispatch'", name)
        commands = "\n".join(s.get("run", "") for s in manual["steps"])
        self.assertNotIn("docker push", commands)
        self.assertNotIn("docker login", commands)
        self.assertIn('test "$(uname -m)" = x86_64', commands)
        self.assertIn("./gradlew clean build --no-build-cache --no-daemon", commands)
        self.assertIn("Network access is enabled", commands)
        self.assertIn('git archive "$SOURCE_SHA" apps/server protocol-fixtures', commands)
        self.assertIn('test ! -e "$RUNNER_TEMP/ci-offline-source/apps/server/build"', commands)
        self.assertIn("--network host", commands)
        self.assertNotIn("-x test", commands)
        self.assertNotIn("-x jacoco", commands)
        self.assertIn("postgres:16-alpine postgres:17-alpine postgres:18-alpine", commands)
        # Psych treats the YAML 1.1 spelling "on" as boolean true.
        self.assertEqual(workflow["true"]["workflow_dispatch"]["inputs"]["mode"]["options"],
                         ["server", "mobile", "both"])

    def test_fresh_source_archive_contains_test_fixtures_at_resolved_paths(self):
        workflow = json.loads(subprocess.check_output(
            ["ruby", "-rpsych", "-rjson", "-e",
             "puts JSON.generate(Psych.safe_load(File.read(ARGV[0])))",
             str(ROOT / ".github/workflows/ci.yml")], text=True))
        steps = workflow["jobs"]["server-image-feasibility"]["steps"]
        prepare = next(s for s in steps
                       if s.get("name") == "Prepare fresh source and Testcontainers images")
        line = next(line.strip() for line in prepare["run"].splitlines()
                    if line.strip().startswith("git archive "))
        archive_command = shlex.split(line.split("|", 1)[0])
        self.assertEqual(archive_command[:3], ["git", "archive", "$SOURCE_SHA"])
        source_sha = subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        archive_command[2] = source_sha
        data = subprocess.check_output(archive_command, cwd=ROOT)
        with tarfile.open(fileobj=io.BytesIO(data)) as archive:
            for fixture in ("v1-golden.json", "key-rotation-v1.json",
                            "pairing-api-v1.json"):
                path = f"protocol-fixtures/{fixture}"
                # Tests run from apps/server and use ../../protocol-fixtures.
                self.assertEqual((ROOT / "apps/server" / "../.." / path).resolve(),
                                 (ROOT / path).resolve())
                content = archive.extractfile(path).read()
                expected = subprocess.check_output(
                    ["git", "show", f"{source_sha}:{path}"], cwd=ROOT)
                self.assertEqual(content, expected, path)
            self.assertFalse(any(name.startswith("apps/server/build/")
                                 for name in archive.getnames()))


if __name__ == "__main__":
    unittest.main()
