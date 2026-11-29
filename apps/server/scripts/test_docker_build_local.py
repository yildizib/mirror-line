#!/usr/bin/env python3
"""Focused CLI tests; Docker is replaced by a recording executable."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SERVER = Path(__file__).resolve().parent.parent
SCRIPT = SERVER / "scripts" / "docker-build-local.sh"


class LocalBuilderTest(unittest.TestCase):
    def setUp(self):
        scratch = SERVER / "build" / "local-builder-tests"
        scratch.mkdir(parents=True, exist_ok=True)
        self.tmp = tempfile.TemporaryDirectory(dir=scratch)
        self.addCleanup(self.tmp.cleanup)
        self.tmpdir = Path(self.tmp.name)
        docker = self.tmpdir / "docker"
        docker.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, sys\n"
            "with open(os.environ['MOCK_LOG'], 'a') as f:\n"
            "    f.write(json.dumps(sys.argv[1:]) + '\\n')\n"
            "if sys.argv[1:3] == ['image', 'inspect'] and os.environ.get('MOCK_IMAGE_ABSENT') == '1':\n"
            "    sys.exit(1)\n"
            "if os.environ.get('MOCK_FAIL') == str(len(open(os.environ['MOCK_LOG']).readlines())):\n"
            "    sys.exit(42)\n"
        )
        docker.chmod(0o755)
        self.log = self.tmpdir / "calls.jsonl"
        self.env = {
            **os.environ,
            "PATH": str(self.tmpdir) + os.pathsep + os.environ["PATH"],
            "MOCK_LOG": str(self.log),
        }
        for key in (
            "MIRRORLINE_GRADLE_WORKERS", "MIRRORLINE_GRADLE_JVMARGS",
            "MIRRORLINE_GRADLE_VOLUME", "MIRRORLINE_BUILDER_IMAGE",
            "MIRRORLINE_BUILDER_MEMORY",
        ):
            self.env.pop(key, None)

    def run_script(self, *args, **env):
        result = subprocess.run(
            ["sh", str(SCRIPT), *args], cwd=self.tmpdir,
            env={**self.env, **env}, text=True, capture_output=True,
        )
        calls = []
        if self.log.exists():
            calls = [json.loads(line) for line in self.log.read_text().splitlines()]
        return result, calls

    def test_cold_command_and_relative_paths(self):
        result, calls = self.run_script(MOCK_IMAGE_ABSENT="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(calls), 4)
        self.assertEqual(calls[0][:2], ["image", "inspect"])
        self.assertEqual(calls[1][0], "build")
        self.assertIn(str(SERVER / "scripts" / "Dockerfile.builder"), calls[1])
        self.assertIn(f"{os.getuid()}:{os.getgid()}", calls[3])
        self.assertIn(f"type=bind,source={SERVER},target=/workspace", calls[3])
        self.assertIn("type=volume,source=mirrorline-server-gradle-local-"
                      f"{os.getuid()},target=/gradle-home", calls[3])
        self.assertIn("--max-workers=2", calls[3])
        self.assertIn("-Dorg.gradle.jvmargs=-Xmx1g -XX:MaxMetaspaceSize=512m", calls[3])
        self.assertIn("-Pkotlin.compiler.execution.strategy=in-process", calls[3])
        self.assertIn("verifyLocalBootJar", calls[3])
        self.assertNotIn("--refresh-dependencies", calls[3])
        self.assertTrue(all("--rm" in call for call in calls[2:]))

    def test_warm_image_is_reused(self):
        result, calls = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([call[0] for call in calls], ["image", "run", "run"])
        self.assertEqual(calls[0][1], "inspect")

    def test_overrides_and_refresh_are_quoted(self):
        result, calls = self.run_script(
            "--refresh", MIRRORLINE_GRADLE_WORKERS="3",
            MIRRORLINE_GRADLE_JVMARGS="-Xmx768m -Dexample=a b",
            MIRRORLINE_GRADLE_VOLUME="isolated-volume",
            MIRRORLINE_BUILDER_IMAGE="builder:test",
            MIRRORLINE_BUILDER_MEMORY="768m",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("builder:test", calls[0])
        self.assertIn("type=volume,source=isolated-volume,target=/gradle-home", calls[1])
        self.assertIn("type=volume,source=isolated-volume,target=/gradle-home", calls[2])
        self.assertIn("--max-workers=3", calls[2])
        self.assertIn("-Dorg.gradle.jvmargs=-Xmx768m -Dexample=a b", calls[2])
        self.assertIn("--refresh-dependencies", calls[2])
        self.assertIn("--memory=768m", calls[2])
        self.assertIn("--memory-swap=768m", calls[2])

    def test_invalid_input_does_not_call_docker(self):
        for args, env in [
            (("--bad",), {}), (("--refresh", "extra"), {}),
            ((), {"MIRRORLINE_GRADLE_WORKERS": "0"}),
            ((), {"MIRRORLINE_GRADLE_WORKERS": "1;bad"}),
        ]:
            with self.subTest(args=args, env=env):
                result, calls = self.run_script(*args, **env)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(calls, [])

    def test_docker_failures_stop_immediately(self):
        # Inspect failure is the expected signal to bootstrap, so test failures
        # in the image build separately from the two warm-path containers.
        for step, absent in ((2, "1"), (2, "0"), (3, "0")):
            with self.subTest(step=step):
                self.log.unlink(missing_ok=True)
                result, calls = self.run_script(
                    MOCK_FAIL=str(step), MOCK_IMAGE_ABSENT=absent,
                )
                self.assertEqual(result.returncode, 42)
                self.assertEqual(len(calls), step)
                if absent == "1":
                    self.assertEqual(calls[-1][0], "build")


if __name__ == "__main__":
    unittest.main()
