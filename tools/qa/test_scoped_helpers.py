import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


class MobileCoverageTest(unittest.TestCase):
    def run_mobile(self, include_empty):
        with tempfile.TemporaryDirectory(dir=ROOT / "tools/qa") as temporary:
            root = Path(temporary)
            mobile = root / "apps/mobile"
            source = mobile / "lib"
            source.mkdir(parents=True)
            (source / "measured.dart").write_text("int value() => 1;\n")
            empty = source / "empty.dart"
            empty.write_text("typedef Value = int;\n")
            tools = root / "tools/mobile-quality"
            tools.mkdir(parents=True)
            shutil.copy2(ROOT / "tools/mobile-quality/check_mobile_quality.py", tools)
            evidence = root / "evidence"
            evidence.mkdir()
            empty_fixture = root / "empty.json"
            empty_fixture.write_text(json.dumps({
                "schema": 1, "producer": "analyzer_ast_zero_executable_v1",
                "sources": ([{"path": "empty.dart",
                              "sha256": hashlib.sha256(empty.read_bytes()).hexdigest(),
                              "kind": "typedef_only", "executable_ranges": []}]
                            if include_empty else []),
            }))
            bin_dir = root / "bin"
            bin_dir.mkdir()
            flutter = bin_dir / "flutter"
            flutter.write_text(
                "#!/bin/sh\n"
                'if [ "$1" = test ]; then\n'
                "mkdir -p coverage\n"
                "printf 'SF:lib/measured.dart\\nDA:1,1\\nend_of_record\\n' > coverage/lcov.info\n"
                "printf '%s\\n' "
                '\'{"type":"testStart","test":{"id":1}}\' '
                '\'{"type":"testDone","testID":1,"skipped":false,"result":"success","hidden":false}\' '
                '\'{"type":"done","success":true}\'\n'
                "fi\n"
            )
            dart = bin_dir / "dart"
            dart.write_text(
                "#!/bin/sh\n"
                'case "$3" in */collect_empty_source_evidence.dart) '
                'cp "$EMPTY_FIXTURE" "$5";; *) exit 1;; esac\n'
            )
            git = bin_dir / "git"
            git.write_text("#!/bin/sh\nexit 0\n")
            for path in (flutter, dart, git):
                path.chmod(0o755)
            env = dict(os.environ, PATH=str(bin_dir) + os.pathsep + os.environ["PATH"],
                       QA_EVIDENCE=str(evidence), QA_MERGE_BASE="base", QA_CANDIDATE="head",
                       EMPTY_FIXTURE=str(empty_fixture))
            result = subprocess.run(
                ["bash", str(ROOT / "tools/qa/mobile.sh"), "mobile-test"],
                cwd=root, env=env, capture_output=True, text=True,
            )
            report = evidence / "quality-summary.json"
            return result.returncode, result.stderr, json.loads(report.read_text()) if report.exists() else None

    def test_empty_source_evidence_allows_complete_lcov(self):
        status, error, report = self.run_mobile(True)
        self.assertEqual(status, 0, error)
        self.assertTrue(report["aggregate"]["collection_complete"])
        self.assertEqual((report["aggregate"]["hit"], report["aggregate"]["total"]), (1, 1))

    def test_missing_empty_source_evidence_fails_closed(self):
        status, error, report = self.run_mobile(False)
        self.assertNotEqual(status, 0)
        self.assertIn("Whole-mobile line coverage", error)
        self.assertEqual(report["aggregate"]["missing_sources"], ["empty.dart"])


class ComposeValidationTest(unittest.TestCase):
    def run_compose(self, plugin, fail):
        with tempfile.TemporaryDirectory(dir=ROOT / "tools/qa") as temporary:
            root = Path(temporary)
            evidence = root / "evidence"
            evidence.mkdir()
            trace = root / "compose-trace"
            python = root / "python3"
            python.write_text(
                "#!/bin/sh\n"
                'if [ "$1" = tools/qa/server_docker.py ]; then\n'
                "  echo 'export DOCKER_HOST=unix:///synthetic'; exit 0\n"
                "fi\n"
                f"exec '{sys.executable}' \"$@\"\n"
            )
            plugin_status = 0 if plugin else 1
            config_status = 17 if fail else 0
            write_config = (
                f'printf "%s\\n%s\\n%s\\n%s\\n%s\\n" "$*" '
                '"$POSTGRES_PASSWORD" "$MIRRORLINE_DOMAIN" '
                '"$MIRRORLINE_PAIRING_CODE_HMAC_KEY" "${UNRELATED_SECRET-unset}" '
                f'> "{trace}"\nexit {config_status}\n'
            )
            docker = root / "docker"
            docker.write_text(
                "#!/bin/sh\n"
                f'if [ "$1 $2" = "compose version" ]; then exit {plugin_status}; fi\n'
                + write_config
            )
            standalone = root / "docker-compose"
            standalone.write_text(
                "#!/bin/sh\n"
                'if [ "$1" = version ]; then exit 0; fi\n'
                + write_config
            )
            for path in (python, docker, standalone):
                path.chmod(0o755)
            env = dict(os.environ, PATH=str(root) + os.pathsep + os.environ["PATH"],
                       QA_EVIDENCE=str(evidence), UNRELATED_SECRET="must-not-leak",
                       POSTGRES_PASSWORD="real-secret-must-not-leak")
            result = subprocess.run(
                ["bash", "tools/qa/server_infrastructure.sh"], cwd=ROOT, env=env,
                capture_output=True, text=True,
            )
            return (result.returncode, trace.read_text() if trace.exists() else "",
                    (evidence / "compose.txt").exists())

    def test_plugin_and_standalone_use_synthetic_config(self):
        for plugin in (True, False):
            with self.subTest(plugin=plugin):
                status, trace, evidence = self.run_compose(plugin, False)
                self.assertEqual(status, 0)
                self.assertIn("--env-file", trace)
                self.assertIn("-f infra/vps/compose.yml config --quiet", trace)
                self.assertIn("compose-validation-only\nlocalhost\n", trace)
                self.assertIn("\nunset\n", trace)
                self.assertNotIn("must-not-leak", trace)
                self.assertTrue(evidence)

    def test_compose_config_failure_is_propagated(self):
        for plugin in (True, False):
            with self.subTest(plugin=plugin):
                status, _, evidence = self.run_compose(plugin, True)
                self.assertNotEqual(status, 0)
                self.assertFalse(evidence)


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
