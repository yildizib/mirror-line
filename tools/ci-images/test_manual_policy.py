"""Validate manual publication and ordinary CI integration."""

import json
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]


def workflow(name):
    return json.loads(subprocess.check_output(
        ["ruby", "-rpsych", "-rjson", "-e",
         "puts JSON.generate(Psych.safe_load(File.read(ARGV[0])))",
         str(ROOT / ".github/workflows" / name)], text=True))


class ManualPolicyTest(unittest.TestCase):
    def test_dispatch_uses_shared_publisher_only(self):
        ci = workflow("ci.yml")
        publisher = workflow("ci-images.yml")
        manual = ci["jobs"]["publish-environments"]
        self.assertEqual(manual["if"], "github.event_name == 'workflow_dispatch'")
        self.assertEqual(manual["concurrency"], publisher["concurrency"])
        commands = [step.get("run", "") for step in manual["steps"]]
        self.assertIn("python3 tools/ci-images/publish.py", commands)
        self.assertNotIn("git archive", "\n".join(commands))
        self.assertEqual(ci["true"]["workflow_dispatch"]["inputs"]["mode"]["options"],
                         ["server", "mobile", "both"])

    def test_ci_uses_real_pins_and_preserves_server_artifact_chain(self):
        jobs = workflow("ci.yml")["jobs"]
        for name in ("mobile-analyze", "mobile-test", "mobile-build"):
            job = jobs[name]
            self.assertEqual(job["needs"], "image-references")
            self.assertEqual(job["container"]["image"],
                             "${{ needs.image-references.outputs.mobile }}")
            self.assertEqual(job["permissions"]["packages"], "read")
            self.assertEqual(job["container"]["credentials"]["password"],
                             "${{ secrets.GITHUB_TOKEN }}")
            commands = "\n".join(step.get("run", "") for step in job["steps"])
            self.assertIn("flutter pub get", commands)
            if name != "mobile-analyze":
                self.assertLess(commands.index("flutter pub get"), commands.index(
                    "mobile_sqlite_assets.py seed --project . --assets /opt/sqlite-assets"))
        server = "\n".join(step.get("run", "") for step in jobs["server"]["steps"])
        self.assertEqual(jobs["server"]["permissions"]["packages"], "read")
        self.assertTrue(any(
            step.get("uses") == "docker/login-action@v3"
            and step.get("with", {}).get("password") == "${{ secrets.GITHUB_TOKEN }}"
            for step in jobs["server"]["steps"]
        ))
        self.assertIn("--network host", server)
        self.assertIn("/var/run/docker.sock:/var/run/docker.sock", server)
        self.assertIn("./gradlew clean build --no-build-cache", server)
        self.assertEqual(jobs["server-container"]["needs"], "server")
        self.assertTrue(any(s.get("with", {}).get("name") == "server-bootjar"
                            for s in jobs["server"]["steps"]))
        self.assertTrue(any(s.get("with", {}).get("name") == "server-bootjar"
                            for s in jobs["server-container"]["steps"]))
        builder = next(step for step in jobs["infrastructure"]["steps"]
                       if step.get("name") == "Verify cold, warm and refreshed local Docker builds")
        self.assertNotIn("if", builder)


if __name__ == "__main__":
    unittest.main()
