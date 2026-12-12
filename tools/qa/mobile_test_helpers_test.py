import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "mobile_tooling_coverage", ROOT / "tools/qa/mobile_tooling_coverage.py"
)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class CoverageGateTest(unittest.TestCase):
    def test_coverage_threshold_and_missing_report(self):
        with tempfile.TemporaryDirectory(dir=ROOT) as directory:
            root = Path(directory)
            tooling = root / "tools/mobile-quality"
            coverage = root / "coverage"
            tooling.mkdir(parents=True)
            (coverage / "tooling-python-trace").mkdir(parents=True)
            (tooling / "sample.py").write_text("pass\n")
            (tooling / "collector.dart").write_text("// source\n")
            report = {
                "scripts": [{"uri": "file:///tools/mobile-quality/collector.dart"}],
                "ranges": [{"scriptIndex": 0, "coverage": {"hits": [1, 2, 3], "misses": [4]}}],
            }
            (coverage / "tooling-collector-vm-source-report.json").write_text(json.dumps(report))
            trace = coverage / "tooling-python-trace/sample.cover"
            with patch.object(sys, "argv", ["coverage", str(coverage), str(tooling)]):
                with self.assertRaisesRegex(SystemExit, "missing or ambiguous"):
                    MODULE.main()
                trace.write_text("    1:pass\n")
                with contextlib.redirect_stdout(io.StringIO()):
                    MODULE.main()
                result = json.loads((coverage / "tooling-coverage-summary.json").read_text())
                self.assertEqual(result["aggregate"]["percent"], 80)
                trace.write_text(">>>>>>:pass\n")
                with contextlib.redirect_stdout(io.StringIO()):
                    with self.assertRaisesRegex(SystemExit, "below 80%"):
                        MODULE.main()


class InputTest(unittest.TestCase):
    def test_invalid_release_never_invokes_tools(self):
        with tempfile.TemporaryDirectory(dir=ROOT) as evidence:
            env = dict(os.environ, QA_EVIDENCE=evidence, QA_CANDIDATE="a",
                       QA_BASE="b", QA_MERGE_BASE="c", QA_RELEASE_VERSION="invalid")
            result = subprocess.run(
                ["bash", "tools/qa/mobile.sh", "release-dry-run"],
                cwd=ROOT, env=env, text=True, capture_output=True,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Release version must", result.stderr)

    def test_release_build_mismatch_fails_before_tools(self):
        with tempfile.TemporaryDirectory(dir=ROOT) as evidence:
            env = dict(os.environ, QA_EVIDENCE=evidence, QA_CANDIDATE="a",
                       QA_BASE="b", QA_MERGE_BASE="c", QA_RELEASE_VERSION="v0.4.0+999")
            result = subprocess.run(
                ["bash", "tools/qa/mobile.sh", "release-dry-run"],
                cwd=ROOT, env=env, text=True, capture_output=True,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("pubspec version/build does not match", result.stderr)


if __name__ == "__main__":
    unittest.main()
