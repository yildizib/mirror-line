import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ContainerSmokeTest(unittest.TestCase):
    def run_smoke(self, image_user):
        with tempfile.TemporaryDirectory(dir=ROOT / "tools/qa") as temporary:
            root = Path(temporary)
            evidence = root / "evidence"
            evidence.mkdir()
            python = root / "python3"
            python.write_text(
                "#!/bin/sh\n"
                'if [ "$1" = tools/qa/server_docker.py ]; then\n'
                "  echo 'export DOCKER_HOST=unix:///synthetic'; exit 0\n"
                "fi\n"
                f"exec '{sys.executable}' \"$@\"\n"
            )
            docker = root / "docker"
            docker.write_text(
                "#!/bin/sh\n"
                'printf "%s\\n" "$*" >> "$TRACE_FILE"\n'
                'if [ "$1 $2" = "image inspect" ]; then\n'
                '  case "$*" in *Config.User*) echo "$IMAGE_USER";; *) echo "sha256:fixture";; esac\n'
                "fi\n"
            )
            python.chmod(0o755)
            docker.chmod(0o755)
            env = dict(os.environ, PATH=str(root) + os.pathsep + os.environ["PATH"],
                       QA_EVIDENCE=str(evidence), TRACE_FILE=str(root / "calls"),
                       IMAGE_USER=image_user)
            result = subprocess.run(
                ["bash", "tools/qa/server_container.sh"], cwd=ROOT, env=env,
                capture_output=True, text=True,
            )
            calls = (root / "calls").read_text()
            return result.returncode, calls, (evidence / "smoke.txt").exists()

    def test_nonroot_image_runs_smoke(self):
        status, calls, evidence = self.run_smoke("mirrorline")
        self.assertEqual(status, 0)
        self.assertIn("run --rm --entrypoint /bin/sh", calls)
        self.assertTrue(evidence)

    def test_wrong_image_user_fails_before_runtime(self):
        status, calls, evidence = self.run_smoke("root")
        self.assertNotEqual(status, 0)
        self.assertNotIn("run --rm", calls)
        self.assertFalse(evidence)


if __name__ == "__main__":
    unittest.main()
