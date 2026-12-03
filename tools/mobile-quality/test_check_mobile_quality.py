import json
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from check_mobile_quality import (
    audit_all_sources,
    check_coverage,
    check_tests,
    changed_coverage,
    main,
)


def report(*events):
    return "\n".join(json.dumps(event) for event in events)


START = {"type": "testStart", "test": {"id": 1, "metadata": {"skip": False}}}
PASS = {"type": "testDone", "testID": 1, "result": "success", "skipped": False, "hidden": False}
DONE = {"type": "done", "success": True}


class MobileQualityTest(unittest.TestCase):
    def empty_evidence(self, root, relative, kind="abstract_interface"):
        source = root / relative
        evidence = root.parent / "empty-evidence.json"
        evidence.write_text(json.dumps({
            "schema": 1,
            "producer": "analyzer_ast_zero_executable_v1",
            "sources": [{
                "path": relative,
                "sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
                "kind": kind,
                "executable_ranges": [],
            }],
        }))
        return evidence

    def test_missing_files_fail_cli(self):
        with patch("sys.argv", ["checker", "--tests", "missing", "--coverage", "missing"]), \
                patch("pathlib.Path.read_text", side_effect=FileNotFoundError("missing")):
            self.assertEqual(main(), 1)

    def test_complete_run(self):
        self.assertEqual(check_tests(report(START, PASS, DONE)), {"passed": 1, "skipped": 0})
        self.assertEqual(
            check_tests("\n" + report(START, PASS, DONE) + "\n\n"),
            {"passed": 1, "skipped": 0},
        )
        self.assertEqual(
            check_tests(
                report([{"event": "test.startedProcess", "params": {}}], START, PASS, DONE)
            ),
            {"passed": 1, "skipped": 0},
        )

    def test_missing_empty_failed_skipped_or_incomplete_never_passes(self):
        for value in [
            "", "not json", report(DONE), report(START, DONE), report(START, PASS),
            report(START, {**PASS, "skipped": True}, DONE),
            report(START, {**PASS, "result": "failure"}, DONE),
            report(START, {**PASS, "hidden": True}, DONE),
            report(START, PASS, {**DONE, "success": False}),
            report(START, PASS, PASS, DONE),
            report(START, PASS, DONE, DONE),
            report(START, {"type": "error", "error": "failure"}, PASS, DONE),
            report({"type": "testStart", "test": {"id": 1, "metadata": {"skip": True}}}, PASS, DONE),
            report(["unexpected"], START, PASS, DONE),
        ]:
            with self.subTest(value=value), self.assertRaises((ValueError, KeyError)):
                check_tests(value)

    def test_exact_threshold_and_duplicate_records_do_not_inflate(self):
        value = "SF:lib/a.dart\n" + "".join(f"DA:{i},{int(i < 5)}\n" for i in range(1, 6)) + "end_of_record\n"
        result, files = check_coverage(value + value)
        self.assertEqual(result["percent"], 80)
        self.assertEqual(result["total"], 5)
        self.assertTrue(result["passes"])
        result, _ = check_coverage(value.replace("DA:5,0", "DA:5,1"))
        self.assertTrue(result["passes"])
        self.assertEqual(changed_coverage(files, "apps/mobile/lib/a.dart")["lib/a.dart"]["percent"], 80)

    def test_coverage_requires_valid_measured_complete_records(self):
        for value in ["", "SF:lib/a.dart\nend_of_record\n",
                      "DA:1,1\n", "SF:lib/a.dart\nDA:1,1",
                      "SF:lib/a.dart\nDA:1,-1\nend_of_record",
                      "SF:lib/a.dart\nDA:0,1\nend_of_record",
                      "SF:lib/a.dart\nDA:no,1\nend_of_record"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                check_coverage(value)

    def test_full_source_audit_fails_closed_for_unloaded_sources(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'covered.dart').write_text('one\ntwo\n')
            (root / 'unloaded.dart').write_text('one\n\ntwo\nthree\n')
            report, files = check_coverage(
                'SF:lib/covered.dart\nDA:1,1\nDA:2,0\nend_of_record\n'
            )
            self.assertEqual(report['total'], 2)
            audit = audit_all_sources(files, root)
            self.assertEqual(audit['hit'], 1)
            self.assertEqual(audit['total'], 2)
            self.assertEqual(audit['missing_sources'], ['unloaded.dart'])
            self.assertFalse(audit['collection_complete'])
            self.assertFalse(audit['passes'])

    def test_full_source_audit_ignores_foreign_entries_and_merges_aliases(self):
        with TemporaryDirectory() as directory:
            root = Path(directory) / 'lib'
            root.mkdir()
            covered = root / 'covered.dart'
            covered.write_text('one\ntwo\n')
            (root / 'also.dart').write_text('one\n')
            report, files = check_coverage(
                f'SF:{covered}\nDA:1,0\nDA:2,1\nend_of_record\n'
                'SF:lib/covered.dart\nDA:1,1\nDA:2,0\nend_of_record\n'
                'SF:/dependency/looks-covered.dart\nDA:1,999\nend_of_record\n'
            )
            self.assertEqual(report['hit'], 3)
            audit = audit_all_sources(files, root)
            self.assertEqual(audit['hit'], 2)
            self.assertEqual(audit['total'], 2)
            self.assertEqual(audit['missing_sources'], ['also.dart'])

    def test_full_source_audit_rejects_missing_or_empty_root(self):
        with self.assertRaises(ValueError):
            audit_all_sources({}, Path('definitely-missing'))
        with TemporaryDirectory() as directory:
            with self.assertRaises(ValueError):
                audit_all_sources({}, Path(directory))

    def test_verified_zero_executable_evidence_completes_only_that_source(self):
        with TemporaryDirectory() as directory:
            root = Path(directory) / "lib"
            root.mkdir()
            source = root / "port.dart"
            source.write_text("abstract interface class Port { void run(); }\n")
            (root / "covered.dart").write_text("void covered() {}\n")
            evidence = self.empty_evidence(root, "port.dart")
            audit = audit_all_sources(
                {"lib/covered.dart": {1: 1}}, root, evidence,
            )
            self.assertTrue(audit["collection_complete"])
            self.assertEqual(audit["total"], 1)
            source.write_text("abstract interface class Port { void changed(); }\n")
            with self.assertRaises(ValueError):
                audit_all_sources({"lib/covered.dart": {1: 1}}, root, evidence)

    def test_zero_executable_evidence_cannot_hide_other_or_changed_source(self):
        with TemporaryDirectory() as directory:
            root = Path(directory) / "lib"
            root.mkdir()
            port = root / "port.dart"
            port.write_text("abstract interface class Port { void run(); }\n")
            (root / "real.dart").write_text("void run() {}\n")
            (root / "covered.dart").write_text("void covered() {}\n")
            evidence = self.empty_evidence(root, "port.dart")
            audit = audit_all_sources({"lib/covered.dart": {1: 1}}, root, evidence)
            self.assertEqual(audit["missing_sources"], ["real.dart"])
            changed = changed_coverage(
                {},
                "lib/port.dart\nlib/real.dart\n",
                {port.resolve()},
                root,
            )
            self.assertEqual(changed["lib/port.dart"]["status"], "empty_executable")
            self.assertEqual(changed["lib/real.dart"]["status"], "unmeasured")

    def test_plain_enum_evidence_is_hashed_and_does_not_hide_other_sources(self):
        with TemporaryDirectory() as directory:
            root = Path(directory) / "lib"
            root.mkdir()
            enum = root / "mode.dart"
            enum.write_text("enum Mode { a, b }\n")
            (root / "executable.dart").write_text(
                "enum Other { a; int get value => 1; }\n"
            )
            (root / "covered.dart").write_text("void covered() {}\n")
            evidence = self.empty_evidence(root, "mode.dart", "plain_enum")
            audit = audit_all_sources({"lib/covered.dart": {1: 1}}, root, evidence)
            self.assertEqual(audit["missing_sources"], ["executable.dart"])
            enum.write_text("enum Mode { a; int get value => 1; }\n")
            with self.assertRaises(ValueError):
                audit_all_sources({"lib/covered.dart": {1: 1}}, root, evidence)

    def test_changed_sources_missing_coverage_are_explicit_not_excluded(self):
        result = changed_coverage({}, "apps/mobile/lib/new.dart\napps/server/a.kt")
        self.assertEqual(result, {"lib/new.dart": {"status": "unmeasured", "hit": 0, "total": 0}})

    def test_cli_writes_a_complete_changed_source_report(self):
        with TemporaryDirectory() as directory:
            root = Path(directory) / "lib"
            root.mkdir()
            (root / "covered.dart").write_text("void covered() {}\n")
            tests = Path(directory) / "tests.jsonl"
            tests.write_text(report(START, PASS, DONE))
            lcov = Path(directory) / "lcov.info"
            lcov.write_text("SF:lib/covered.dart\nDA:1,1\nend_of_record\n")
            changed = Path(directory) / "changed.txt"
            changed.write_text("apps/mobile/lib/covered.dart\n")
            output = Path(directory) / "summary.json"
            with patch("sys.argv", [
                "checker", "--tests", str(tests), "--coverage", str(lcov),
                "--source-root", str(root), "--changed", str(changed),
                "--output", str(output),
            ]):
                self.assertEqual(main(), 0)
            document = json.loads(output.read_text())
            self.assertTrue(document["aggregate"]["passes"])
            self.assertEqual(
                document["changed_files"]["lib/covered.dart"]["status"],
                "measured",
            )

    def test_cli_returns_failure_for_complete_but_subthreshold_coverage(self):
        with TemporaryDirectory() as directory:
            tests = Path(directory) / "tests.jsonl"
            tests.write_text(report(START, PASS, DONE))
            lcov = Path(directory) / "lcov.info"
            lcov.write_text("SF:lib/covered.dart\nDA:1,0\nend_of_record\n")
            with patch("sys.argv", [
                "checker", "--tests", str(tests), "--coverage", str(lcov),
            ]):
                self.assertEqual(main(), 1)


if __name__ == "__main__":
    unittest.main()
