"""Guard the tested-JAR handoff and runtime-only container packaging."""

import json
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ServerArtifactTest(unittest.TestCase):
    def test_server_build_artifact_is_required_by_container_job(self):
        workflow = json.loads(subprocess.check_output([
            "ruby", "-rpsych", "-rjson", "-e",
            "puts JSON.generate(Psych.safe_load(File.read(ARGV[0])))",
            str(ROOT / ".github/workflows/ci.yml"),
        ], text=True))
        build = workflow["jobs"]["server"]
        container = workflow["jobs"]["server-container"]
        self.assertEqual(container["needs"], "server")
        self.assertEqual(container["if"], "github.event_name != 'workflow_dispatch'")
        steps = build["steps"]
        build_index = next(i for i, step in enumerate(steps)
                           if step.get("name") == "Build and test server")
        upload_index = next(i for i, step in enumerate(steps)
                            if step.get("uses") == "actions/upload-artifact@v4")
        self.assertGreater(upload_index, build_index)
        upload = steps[upload_index]
        self.assertNotIn("if", upload)
        expected = "mirrorline-server-0.1.0-SNAPSHOT.jar"
        self.assertEqual(upload["with"]["path"], "apps/server/build/libs/" + expected)
        self.assertEqual(upload["with"]["if-no-files-found"], "error")
        download = next(s for s in container["steps"]
                        if s.get("uses") == "actions/download-artifact@v4")
        self.assertEqual(download["with"]["name"], upload["with"]["name"])
        commands = "\n".join(s.get("run", "") for s in container["steps"])
        self.assertIn(expected, commands)
        self.assertIn("BOOT-INF/classes/", commands)
        self.assertIn("Dockerfile.ci-runtime", commands)
        self.assertNotIn("gradlew", commands)

    def test_runtime_dockerfile_only_packages_the_expected_jar(self):
        dockerfile = (ROOT / "apps/server/Dockerfile.ci-runtime").read_text()
        lines = [line.strip() for line in dockerfile.splitlines() if line.strip()]
        self.assertEqual(sum(line.startswith("FROM ") for line in lines), 1)
        self.assertIn("FROM eclipse-temurin:21-jre-alpine", lines)
        self.assertIn("COPY mirrorline-server-0.1.0-SNAPSHOT.jar app.jar", lines)
        self.assertIn("USER mirrorline", lines)
        self.assertNotIn("gradle", dockerfile.lower())
        self.assertNotIn("jdk", dockerfile.lower())


if __name__ == "__main__":
    unittest.main()
