"""Check the manual feasibility gate against the actual workflow."""

import json
from pathlib import Path
import subprocess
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
                         "github.event_name == 'workflow_dispatch' && inputs.mode == 'server'")
        for name, job in jobs.items():
            if name != "server-image-feasibility":
                self.assertEqual(job["if"], "github.event_name != 'workflow_dispatch'", name)
        commands = "\n".join(s.get("run", "") for s in manual["steps"])
        self.assertNotIn("docker push", commands)
        self.assertNotIn("docker login", commands)
        self.assertIn('test "$(uname -m)" = x86_64', commands)
        self.assertIn("./gradlew --offline clean build --no-build-cache --no-daemon", commands)
        self.assertIn("external network egress is NOT blocked", commands)
        self.assertIn('git archive "$SOURCE_SHA" apps/server', commands)
        self.assertIn('test ! -e "$RUNNER_TEMP/ci-offline-source/apps/server/build"', commands)
        self.assertIn("--network host", commands)
        self.assertNotIn("-x test", commands)
        self.assertNotIn("-x jacoco", commands)
        self.assertIn("postgres:16-alpine postgres:17-alpine postgres:18-alpine", commands)
        # Psych treats the YAML 1.1 spelling "on" as boolean true.
        self.assertEqual(workflow["true"]["workflow_dispatch"]["inputs"]["mode"]["options"],
                         ["server"])


if __name__ == "__main__":
    unittest.main()
