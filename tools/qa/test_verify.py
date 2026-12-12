"""Orchestration regression tests; no real QA helpers are run."""

import importlib.machinery
import importlib.util
import io
import json
import os
import pickle
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

LOADER = importlib.machinery.SourceFileLoader("verify", str(Path(__file__).with_name("verify")))
SPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)
verify = importlib.util.module_from_spec(SPEC)
LOADER.exec_module(verify)


class VerifyTests(unittest.TestCase):
    def test_standard_entry_keeps_detached_checkout_free_of_bytecode(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            base = Path(tmp)
            repo, checkout = base / "repo", base / "checkout"
            repo.mkdir()
            qa = repo / "tools/qa"
            qa.mkdir(parents=True)
            for name in ("verify", "mobile_changed_coverage.py"):
                shutil.copy2(Path(__file__).with_name(name), qa / name)
            (qa / "records.sh").write_text(
                'python3 -c "import sys; sys.pycache_prefix=None; import mobile_changed_coverage"\n'
                'printf "synthetic\\n" > "$QA_EVIDENCE/result.txt"\n'
            )
            bin_dir = base / "bin"
            bin_dir.mkdir()
            wrapper = bin_dir / "python3"
            wrapper.write_text(
                "#!/bin/sh\n"
                'case "$1" in */tools/qa/verify)\n'
                f"  exec '{sys.executable}' -c "
                "'import runpy,sys;sys.pycache_prefix=None;p=sys.argv.pop(1);"
                "runpy.run_path(p,run_name=\"__main__\")' \"$@\";;\n"
                f"*) exec '{sys.executable}' \"$@\";; esac\n"
            )
            wrapper.chmod(0o755)
            env = dict(os.environ, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null")
            env.pop("PYTHONDONTWRITEBYTECODE", None)
            env["PATH"] = str(bin_dir) + os.pathsep + env["PATH"]
            for args in (("init", "-q"), ("config", "user.name", "QA"),
                         ("config", "user.email", "qa@example.test"),
                         ("add", "tools"), ("commit", "-qm", "fixture")):
                subprocess.run(["git", *args], cwd=repo, env=env, check=True,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            sha = subprocess.check_output(["git", "rev-parse", "HEAD"],
                                          cwd=repo, env=env, text=True).strip()
            subprocess.run(["git", "worktree", "add", "--detach", str(checkout), sha],
                           cwd=repo, env=env, check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            env["PYTHONPATH"] = str(checkout / "tools/qa")
            result = subprocess.run(
                [str(checkout / "tools/qa/verify"), "--candidate", sha, "--base", sha,
                 "--evidence", str(repo / "evidence"), "--area", "records",
                 "--reason", "record change"],
                cwd=checkout, env=env, capture_output=True, text=True, timeout=90,
            )
            self.assertTrue((repo / "evidence/manifest.json").exists(), result.stderr)
            self.assertEqual("", subprocess.check_output(
                ["git", "clean", "-ndx"], cwd=checkout, env=env, text=True))
            manifest = json.loads((repo / "evidence/manifest.json").read_text())
            self.assertTrue(manifest["checkout_unchanged"])
            self.assertEqual(0, manifest["checks"]["records"]["exit_code"])
            self.assertFalse((checkout / "tools/qa/__pycache__").exists())

    def test_changed_coverage_maps_reports_and_marks_missing(self):
        coverage = verify.mobile_changed_coverage
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            root = Path(tmp)
            evidence = root / "evidence"
            lcov = evidence / "mobile-test/coverage/lcov.info"
            lcov.parent.mkdir(parents=True)
            lcov.write_text("SF:lib/main.dart\nDA:3,1\nDA:4,0\nend_of_record\n")
            xml = evidence / "server-build/reports/jacoco/test/jacocoTestReport.xml"
            xml.parent.mkdir(parents=True)
            xml.write_text('<report><package name="com/test"><sourcefile name="App.kt">'
                           '<line nr="5" ci="1"/><line nr="6" ci="0"/>'
                           '</sourcefile></package></report>')
            qa = root / "tools/qa/tool.py"
            qa.parent.mkdir(parents=True)
            qa.write_text("x = 1\ny = 2\n")
            with (evidence / "qa-trace.dat").open("wb") as stream:
                pickle.dump(({(str(qa), 1): 1}, {}, {}), stream)
            changes = {
                "apps/mobile/lib/main.dart": [3, 4],
                "apps/mobile/lib/missing.dart": [1],
                "apps/server/src/main/kotlin/com/test/App.kt": [5, 6],
                "tools/qa/tool.py": [1, 2],
            }
            with mock.patch.object(coverage, "changed_lines", return_value=changes):
                result = coverage.report(root, evidence, "base", "candidate")["areas"]
            self.assertEqual(result["mobile"]["result"], "UNKNOWN")
            self.assertEqual((result["mobile"]["covered"], result["mobile"]["executable"]), (1, 2))
            self.assertEqual((result["server"]["covered"], result["server"]["executable"]), (1, 2))
            self.assertEqual((result["qa"]["covered"], result["qa"]["executable"]), (1, 2))

    def test_unified_diff_and_absolute_lcov_paths(self):
        coverage = verify.mobile_changed_coverage
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            root = Path(tmp)
            responses = [b"apps/mobile/lib/a.dart\0",
                         b"@@ -1,2 +1,3 @@\n context\n-old\n+new\n+other\n"]
            with mock.patch.object(coverage, "git", side_effect=responses):
                self.assertEqual(coverage.changed_lines(root, "base", "candidate"),
                                 {"apps/mobile/lib/a.dart": [2, 3]})
            report = root / "lcov"
            report.write_text(f"SF:{root}/apps/mobile/lib/a.dart\nDA:2,1\n"
                              "SF:/outside/secret.dart\nDA:3,1\n")
            self.assertEqual(coverage.lcov(report, root), {"apps/mobile/lib/a.dart": {2: True}})
            self.assertEqual(coverage.lcov(root / "missing", root), {})
            self.assertEqual(coverage.jacoco(root / "missing"), {})

    def test_changed_unmapped_source_is_unknown_not_na(self):
        coverage = verify.mobile_changed_coverage
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            root = Path(tmp)
            source = root / "apps/mobile/lib/a.dart"
            source.parent.mkdir(parents=True)
            source.write_text("void f() {}\n")
            lcov = root / "evidence/mobile-test/coverage/lcov.info"
            lcov.parent.mkdir(parents=True)
            lcov.write_text("SF:lib/a.dart\nend_of_record\n")
            with mock.patch.object(coverage, "changed_lines",
                                   return_value={"apps/mobile/lib/a.dart": [1]}):
                result = coverage.report(root, root / "evidence", "b", "c")
            self.assertEqual(result["areas"]["mobile"]["result"], "UNKNOWN")
            self.assertEqual(result["areas"]["mobile"]["files"][0]["unmapped_changed_lines"], [1])

    def test_other_production_changes_are_not_silently_omitted(self):
        coverage = verify.mobile_changed_coverage
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            root = Path(tmp)
            with mock.patch.object(coverage, "changed_lines",
                                   return_value={"apps/server/src/main/db/schema.sql": [1]}):
                result = coverage.report(root, root, "base", "candidate")
            self.assertEqual(result["areas"]["other"]["result"], "UNKNOWN")
            self.assertEqual(result["areas"]["mobile"]["result"], "N/A")

    def test_full_commit_required(self):
        with mock.patch.object(verify, "git", return_value="a" * 40):
            with self.assertRaisesRegex(ValueError, "full commit"):
                verify.full_commit(Path("."), "aaaa")
            self.assertEqual(verify.full_commit(Path("."), "a" * 40), "a" * 40)

    def test_git_failure_and_missing_tool_are_not_success(self):
        with mock.patch.object(verify.subprocess, "run",
                               return_value=subprocess.CompletedProcess([], 1, "", "")):
            with self.assertRaisesRegex(ValueError, "git .* failed"):
                verify.git(Path("."), "status")
        with mock.patch.object(verify.subprocess, "run", side_effect=OSError):
            self.assertTrue(all(value is None for value in verify.tool_versions().values()))
        with mock.patch.object(verify.subprocess, "run",
                               return_value=subprocess.CompletedProcess([], 0, b"tool 3.47.1")):
            self.assertEqual(verify.tool_versions()["flutter"], "3.47.1")

    def test_compose_falls_back_only_when_plugin_probe_fails(self):
        def run(command, **_kwargs):
            if command == ["docker", "compose", "version"]:
                return subprocess.CompletedProcess(command, 1, b"")
            return subprocess.CompletedProcess(command, 0, b"version 5.8.1")
        with mock.patch.object(verify.subprocess, "run", side_effect=run):
            self.assertEqual(verify.tool_versions()["compose"], "docker-compose 5.8.1")

    def test_commands_route_to_contract(self):
        for check in (check for checks in verify.AREAS.values() for check in checks):
            command = verify.command_for(check)
            expected = ("mobile.sh" if check in verify.MOBILE else
                        "records.sh" if check == "records" else
                        "qa.sh" if check == "qa" else "server.sh")
            self.assertTrue(command[1].endswith(expected))

    def test_only_selected_areas_run_and_reason_is_recorded(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            sha = "a" * 40
            versions = {name: "1.2.3" for name in verify.TOOLS}
            with (mock.patch.object(verify, "preflight", return_value=(sha, sha, sha, evidence)),
                  mock.patch.object(verify, "git", side_effect=[str(evidence), sha, ""]),
                  mock.patch.object(verify, "tool_versions", return_value=versions),
                  mock.patch.object(verify, "run_check", return_value={"result": "PASS"}) as run,
                  mock.patch.object(verify.mobile_changed_coverage, "report",
                                    return_value={"areas": {}}),
                  mock.patch.object(verify.sys, "argv", ["verify", "--candidate", sha,
                      "--base", sha, "--evidence", str(evidence), "--area", "records",
                      "--reason", "records changed"])):
                self.assertEqual(verify.main(), 0)
            self.assertEqual([call.args[2] for call in run.call_args_list], ["records"])
            manifest = json.loads((evidence / "manifest.json").read_text())
            self.assertEqual(manifest["areas"], ["records"])
            self.assertEqual(manifest["reason"], "records changed")

    def test_low_changed_coverage_is_not_runtime_failure(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            sha = "a" * 40
            coverage = {"areas": {"qa": {"result": "MEASURED", "covered": 1,
                                        "executable": 2}},
                        "qa_trace": {"exit_code": 0}}
            with (mock.patch.object(verify, "preflight", return_value=(sha, sha, sha, evidence)),
                  mock.patch.object(verify, "git", side_effect=[str(evidence), sha, ""]),
                  mock.patch.object(verify, "tool_versions",
                                    return_value={name: "1.2.3" for name in verify.TOOLS}),
                  mock.patch.object(verify, "run_check", return_value={"result": "PASS"}),
                  mock.patch.object(verify, "collect_changed_coverage", return_value=coverage),
                  mock.patch.object(verify.sys, "stdout", new_callable=io.StringIO) as output,
                  mock.patch.object(verify.sys, "argv", ["verify", "--candidate", sha,
                       "--base", sha, "--evidence", str(evidence), "--area", "qa",
                       "--reason", "QA changed"])):
                self.assertEqual(verify.main(), 0)
                self.assertIn("coverage: BELOW_THRESHOLD", output.getvalue())
                self.assertIn("below-threshold=qa", output.getvalue())
                self.assertIn("not acceptance", output.getvalue())
            manifest = json.loads((evidence / "manifest.json").read_text())
            self.assertEqual(manifest["result"], "PASS")
            self.assertEqual(manifest["coverage_assessment"]["status"], "BELOW_THRESHOLD")
            self.assertEqual(manifest["coverage_assessment"]["below_threshold_areas"], ["qa"])

    def test_helper_failure_is_recorded_and_secrets_not_logged(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            context = {"QA_CANDIDATE": "candidate", "QA_BASE": "base", "QA_MERGE_BASE": "merge"}
            result = subprocess.CompletedProcess([], 9, stdout=b"password=secret")
            with mock.patch.object(verify.subprocess, "run", return_value=result) as run:
                status = verify.run_check(evidence, evidence, "mobile-test", context)
            self.assertEqual(status["exit_code"], 9)
            self.assertEqual(status["result"], "FAIL")
            self.assertNotIn("password=secret", (evidence / status["log"]).read_text())
            self.assertEqual(run.call_args.kwargs["env"]["QA_EVIDENCE"],
                             str(evidence / "mobile-test"))
            self.assertEqual(run.call_args.kwargs["env"]["QA_BASE"], "base")

    def test_records_summary_does_not_leak_output(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            result = subprocess.CompletedProcess([], 0, stdout=b"password=secret\nRan 1 test in 0.01s\n")
            with mock.patch.object(verify.subprocess, "run", return_value=result):
                status = verify.run_check(evidence, evidence, "records", {})
            summary = (evidence / status["summary"]).read_text()
            self.assertNotIn("password=secret", summary)
            self.assertEqual([step["name"] for step in json.loads(summary)["steps"]], ["records"])

    def test_start_failure_and_symlink_fail_closed(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            with mock.patch.object(verify.subprocess, "run", side_effect=OSError):
                status = verify.run_check(evidence, evidence, "records", {})
            self.assertEqual(status["result"], "FAIL")
            (evidence / "unsafe").symlink_to(evidence / "records")
            with self.assertRaisesRegex(ValueError, "symlink"):
                verify.artifact_manifest(evidence)

    def test_zero_exit_without_helper_evidence_is_failure(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            with mock.patch.object(verify.subprocess, "run",
                                   return_value=subprocess.CompletedProcess([], 0)):
                status = verify.run_check(evidence, evidence, "mobile-build", {})
            self.assertFalse(status["evidence_present"])
            self.assertEqual(status["result"], "FAIL")

    def test_collect_coverage_records_failed_trace_and_drops_partial_counts(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            (evidence / "qa-trace.dat").write_bytes(b"incomplete")
            with (mock.patch.object(verify.subprocess, "run",
                                    return_value=subprocess.CompletedProcess([], 1)),
                  mock.patch.object(verify.mobile_changed_coverage, "report",
                                    return_value={"areas": {}})):
                result = verify.collect_changed_coverage(evidence, evidence, "base", "candidate")
            self.assertEqual(result["qa_trace"]["exit_code"], 1)
            self.assertFalse((evidence / "qa-trace.dat").exists())
            self.assertTrue((evidence / "changed-coverage.json").is_file())

    def test_trace_keeps_counts_without_writing_cover_files(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            root = Path(tmp) / "checkout"
            qa = root / "tools/qa"
            qa.mkdir(parents=True)
            evidence = Path(tmp) / "evidence"
            evidence.mkdir()
            (qa / "sample.py").write_text("def answer():\n    return 42\n")
            (qa / "test_sample.py").write_text(
                "import sys, unittest\n"
                "from pathlib import Path\n"
                "sys.path.insert(0, str(Path(__file__).parent))\n"
                "import sample\n"
                "class SampleTest(unittest.TestCase):\n"
                "    def test_answer(self): self.assertEqual(sample.answer(), 42)\n"
            )
            with mock.patch.object(verify.mobile_changed_coverage, "report",
                                   return_value={"areas": {}}):
                result = verify.collect_changed_coverage(root, evidence, "base", "candidate")
            self.assertEqual(result["qa_trace"]["exit_code"], 0)
            with (evidence / "qa-trace.dat").open("rb") as stream:
                counts, _, _ = pickle.load(stream)
            self.assertTrue(any(Path(filename).name == "sample.py" and count > 0
                                for (filename, _), count in counts.items()))
            self.assertEqual(list(root.rglob("*.cover")), [])
            self.assertTrue(list((evidence / "qa-trace-reports").glob("*.cover")))
            command = result["qa_trace"]["command"]
            self.assertIn("<evidence>/qa-trace.dat", command)
            self.assertIn("<evidence>/qa-trace-reports", command)
            self.assertNotIn(str(evidence), " ".join(command))

    def test_unknown_coverage_remains_visible_when_checks_pass(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            sha = "a" * 40
            versions = dict.fromkeys(verify.TOOLS, "1.2.3")
            versions.update({"flutter": "3.47.1", "java": "21.0.1",
                             "node": "22.18.0", "compose": "docker-compose 5.8.1"})
            coverage = {"areas": {"qa": {"result": "UNKNOWN"}}, "qa_trace": {"exit_code": 0}}
            with (mock.patch.object(verify, "preflight", return_value=(sha, sha, sha, evidence)),
                  mock.patch.object(verify, "git", side_effect=[str(evidence), sha, ""]),
                  mock.patch.object(verify, "tool_versions", return_value=versions),
                  mock.patch.object(verify, "run_check", return_value={"result": "PASS"}),
                  mock.patch.object(verify, "collect_changed_coverage", return_value=coverage),
                  mock.patch.object(verify.sys, "stdout", new_callable=io.StringIO) as output,
                  mock.patch.object(verify.sys, "argv", ["verify", "--candidate", sha,
                       "--base", sha, "--evidence", str(evidence), "--area", "qa",
                       "--reason", "QA changed"])):
                self.assertEqual(verify.main(), 0)
                self.assertIn("coverage: UNKNOWN", output.getvalue())
                self.assertIn("unknown-areas=qa", output.getvalue())
                self.assertIn("not acceptance", output.getvalue())
            manifest = json.loads((evidence / "manifest.json").read_text())
            self.assertEqual(manifest["result"], "PASS")
            self.assertEqual(manifest["coverage_assessment"]["status"], "UNKNOWN")
            self.assertEqual(manifest["changed_coverage"]["areas"]["qa"]["result"], "UNKNOWN")
            self.assertEqual(len(manifest["checks"]), 1)
            self.assertTrue(all(item["result"] == "PASS" for item in manifest["checks"].values()))

    def test_failed_trace_is_visible_without_changing_runtime_result(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            sha = "a" * 40
            coverage = {"areas": {}, "qa_trace": {"exit_code": 1}}
            with (mock.patch.object(verify, "preflight", return_value=(sha, sha, sha, evidence)),
                  mock.patch.object(verify, "git", side_effect=[str(evidence), sha, ""]),
                  mock.patch.object(verify, "tool_versions",
                                    return_value={name: "1.2.3" for name in verify.TOOLS}),
                  mock.patch.object(verify, "run_check", return_value={"result": "PASS"}),
                  mock.patch.object(verify, "collect_changed_coverage", return_value=coverage),
                  mock.patch.object(verify.sys, "stdout", new_callable=io.StringIO) as output,
                  mock.patch.object(verify.sys, "argv", ["verify", "--candidate", sha,
                       "--base", sha, "--evidence", str(evidence), "--area", "qa",
                       "--reason", "QA changed"])):
                self.assertEqual(verify.main(), 0)
                self.assertIn("coverage: UNKNOWN", output.getvalue())
                self.assertIn("qa-trace-exit=1", output.getvalue())
            manifest = json.loads((evidence / "manifest.json").read_text())
            self.assertEqual(manifest["result"], "PASS")
            self.assertEqual(manifest["coverage_assessment"]["qa_trace_exit_code"], 1)
            self.assertEqual(manifest["coverage_assessment"]["status"], "UNKNOWN")
            self.assertEqual(verify.coverage_assessment(
                {"areas": {}, "qa_trace": {"exit_code": None}})["status"], "UNKNOWN")

    def test_coverage_collection_error_is_recorded_as_unknown(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            sha = "a" * 40
            with (mock.patch.object(verify, "preflight", return_value=(sha, sha, sha, evidence)),
                  mock.patch.object(verify, "git", side_effect=[str(evidence), sha, ""]),
                  mock.patch.object(verify, "tool_versions",
                                    return_value={name: "1.2.3" for name in verify.TOOLS}),
                  mock.patch.object(verify, "run_check", return_value={"result": "PASS"}),
                  mock.patch.object(verify, "collect_changed_coverage", side_effect=OSError("private")),
                  mock.patch.object(verify.sys, "argv", ["verify", "--candidate", sha,
                       "--base", sha, "--evidence", str(evidence), "--area", "qa",
                       "--reason", "QA changed"])):
                self.assertEqual(verify.main(), 0)
            manifest = json.loads((evidence / "manifest.json").read_text())
            self.assertEqual(manifest["coverage_assessment"]["collection_error"], "OSError")
            self.assertEqual(manifest["coverage_assessment"]["status"], "UNKNOWN")
            self.assertNotIn("private", json.dumps(manifest))

    def test_manifest_inventory_hash(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            (evidence / "result").write_bytes(b"abc")
            result = verify.artifact_manifest(evidence)
            self.assertEqual(result[0]["sha256"],
                             "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

    def test_failed_check_never_returns_pass(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            sha = "a" * 40
            versions = dict.fromkeys(verify.TOOLS, "1.2.3")
            versions.update({"flutter": "3.47.1", "java": "21.0.1", "node": "22.18.0"})
            versions["compose"] = "docker-compose 5.8.1"
            statuses = iter([{"result": "FAIL"}] + [{"result": "PASS"}] * 7)
            with (mock.patch.object(verify, "preflight", return_value=(sha, sha, sha, evidence)),
                  mock.patch.object(verify, "git", side_effect=[str(evidence), sha, ""]),
                  mock.patch.object(verify, "tool_versions", return_value=versions),
                  mock.patch.object(verify, "run_check", side_effect=lambda *a: next(statuses)),
                  mock.patch.object(verify, "collect_changed_coverage",
                                    return_value={"areas": {}, "qa_trace": {"exit_code": 0}}),
                  mock.patch.object(verify.sys, "argv", ["verify", "--candidate", sha,
                       "--base", sha, "--evidence", str(evidence), "--area", "qa",
                       "--reason", "QA changed"])):
                self.assertEqual(verify.main(), 1)
            manifest = json.loads((evidence / "manifest.json").read_text())
            self.assertEqual(manifest["result"], "FAIL")
            self.assertEqual(len(manifest["checks"]), 1)

    def test_area_and_reason_are_required(self):
        with (mock.patch.object(verify.sys, "argv", ["verify", "--candidate", "a",
              "--base", "b", "--evidence", "e"]),
              self.assertRaises(SystemExit) as error):
            verify.main()
        self.assertEqual(error.exception.code, 2)

    def test_preflight_rejects_wrong_head_and_dirty_checkout(self):
        sha = "a" * 40
        root = Path("/example/checkout")
        with mock.patch.object(verify, "full_commit", return_value=sha):
            with mock.patch.object(verify, "git", return_value="b" * 40):
                with self.assertRaisesRegex(ValueError, "HEAD differs"):
                    verify.preflight(root, sha, sha, Path("/example/evidence"))
            with (mock.patch.object(verify, "git", side_effect=[sha, " M changed"]),
                  mock.patch.object(verify.subprocess, "run",
                                    return_value=subprocess.CompletedProcess([], 1))):
                with self.assertRaisesRegex(ValueError, "not clean"):
                    verify.preflight(root, sha, sha, Path("/example/evidence"))

    def test_postrun_failure_writes_incomplete_manifest(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as tmp:
            evidence = Path(tmp)
            sha = "a" * 40
            with (mock.patch.object(verify, "preflight", return_value=(sha, sha, sha, evidence)),
                  mock.patch.object(verify, "git", side_effect=[str(evidence), sha, ""]),
                  mock.patch.object(verify, "tool_versions", return_value={}),
                  mock.patch.object(verify, "run_check", return_value={"result": "PASS"}),
                  mock.patch.object(verify, "collect_changed_coverage",
                                    return_value={"areas": {}}),
                  mock.patch.object(verify.mobile_changed_coverage, "report",
                                    return_value={"areas": {}}),
                  mock.patch.object(verify, "artifact_manifest", side_effect=ValueError("symlink")),
                  mock.patch.object(verify.sys, "argv", ["verify", "--candidate", sha,
                       "--base", sha, "--evidence", str(evidence), "--area", "records",
                       "--reason", "records changed"])):
                self.assertEqual(verify.main(), 1)
            self.assertEqual(json.loads((evidence / "manifest.json").read_text())["result"],
                             "INCOMPLETE")


if __name__ == "__main__":
    unittest.main()
