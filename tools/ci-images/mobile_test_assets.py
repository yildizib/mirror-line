"""Small host-independent tests; no Flutter install or network required."""

import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import tarfile
import io
import unittest
from unittest import mock

import mobile_sqlite_assets as assets


class SQLiteDependencyFilesTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(
            prefix="mobile-test-", dir=Path(__file__).parent
        )
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.release = "sqlite3-3.9.2"
        self.assets_root = self.root / "assets"
        self.asset_dir = self.assets_root / self.release
        self.assets_root.mkdir()
        self.asset_dir.mkdir()
        self.entries = {}
        for name in assets.ASSETS:
            data = name.encode()
            (self.asset_dir / name).write_bytes(data)
            self.entries[name] = hashlib.sha256(data).hexdigest()
        self.hash_file = self.root / "upstream.dart"
        self.write_hashes()

    def write_hashes(self, release="sqlite3-3.9.2"):
        entries = "\n".join(
            f"'{name}': '{digest}'," for name, digest in self.entries.items()
        )
        self.hash_file.write_text(f"const releaseTag = '{release}';\n{entries}")

    def test_seeds_only_hash_verified_shared_dependency_files(self):
        project = self.root / "project"
        assets.seed(self.hash_file, self.assets_root, project)
        files = sorted(p for p in project.rglob("*") if p.is_file())
        self.assertEqual(len(files), len(assets.ASSETS))
        for name, digest in self.entries.items():
            path = (
                project / ".dart_tool/hooks_runner/shared/sqlite3"
                / f"download-{digest[:8]}" / "libsqlite3.so"
            )
            self.assertEqual(path.read_bytes(), name.encode())
        self.assertFalse((project / "build").exists())

    def test_rejects_tampered_dependency(self):
        (self.asset_dir / assets.ASSETS[0]).write_bytes(b"tampered")
        with self.assertRaisesRegex(ValueError, "checksum mismatch"):
            assets.seed(self.hash_file, self.assets_root, self.root / "project")

    def test_rejects_changed_release_and_incomplete_hashes(self):
        self.write_hashes("../unsafe")
        with self.assertRaisesRegex(ValueError, "missing or ambiguous"):
            assets.hashes(self.hash_file)
        self.entries.pop(assets.ASSETS[0])
        self.write_hashes()
        with self.assertRaisesRegex(ValueError, "incomplete"):
            assets.hashes(self.hash_file)

    def test_rejects_duplicate_upstream_entries(self):
        with self.hash_file.open("a") as file:
            name = assets.ASSETS[0]
            file.write(f"\n'{name}': '{self.entries[name]}',")
        with self.assertRaisesRegex(ValueError, "ambiguous"):
            assets.hashes(self.hash_file)

    def test_changed_release_uses_network_fallback_without_seeding_stale_files(self):
        self.write_hashes("sqlite3-4.0.0")
        project = self.root / "project"
        assets.seed(self.hash_file, self.assets_root, project)
        self.assertFalse(project.exists())

    def test_finds_resolved_package_from_package_config(self):
        package = self.root / "sqlite3"
        package.mkdir()
        project = self.root / "project"
        config = project / ".dart_tool"
        config.mkdir(parents=True)
        import json
        (config / "package_config.json").write_text(json.dumps({
            "packages": [{"name": "sqlite3", "rootUri": package.as_uri() + "/"}]
        }))
        self.assertEqual(
            assets.resolved_package(project),
            package,
        )

    def test_uncached_version_with_missing_hash_metadata_falls_back(self):
        package = self.root / "new-sqlite"
        package.mkdir()
        (package / "pubspec.yaml").write_text("name: sqlite3\nversion: 4.0.0\n")
        project = self.root / "project"
        config = project / ".dart_tool"
        config.mkdir(parents=True)
        import json
        (config / "package_config.json").write_text(json.dumps({
            "packages": [{"name": "sqlite3", "rootUri": package.as_uri() + "/"}]
        }))
        result = subprocess.run(
            ["python3", str(Path(assets.__file__)), "seed",
             "--project", str(project), "--assets", str(self.assets_root)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("sqlite3-4.0.0", result.stdout)
        self.assertFalse((project / ".dart_tool/hooks_runner").exists())

    def test_cached_version_rejects_corrupt_asset_through_cli(self):
        package = self.root / "sqlite"
        source = package / "lib/src/hook/asset_hashes.dart"
        source.parent.mkdir(parents=True)
        source.write_bytes(self.hash_file.read_bytes())
        (package / "pubspec.yaml").write_text("name: sqlite3\nversion: 3.9.2\n")
        project = self.root / "project"
        config = project / ".dart_tool"
        config.mkdir(parents=True)
        import json
        (config / "package_config.json").write_text(json.dumps({
            "packages": [{"name": "sqlite3", "rootUri": package.as_uri() + "/"}]
        }))
        (self.asset_dir / assets.ASSETS[0]).write_bytes(b"corrupt")
        result = subprocess.run(
            ["python3", str(Path(assets.__file__)), "seed",
             "--project", str(project), "--assets", str(self.assets_root)],
            capture_output=True, text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("checksum mismatch", result.stderr)

    def test_pubspec_normalizer_preserves_dependencies_and_removes_assets(self):
        manifest = self.root / "pubspec.yaml"
        manifest.write_text(
            "name: example\ndependencies:\n  example: ^1.0.0\n"
            "flutter:\n  generate: true\n  fonts:\n    - family: Foo\n"
            "  uses-material-design: true\n"
        )
        subprocess.run(
            ["ruby", str(Path(__file__).parent / "mobile_prepare_pubspec.rb"), str(manifest)],
            check=True,
        )
        normalized = manifest.read_text()
        self.assertIn("example: \"^1.0.0\"", normalized)
        self.assertIn("uses-material-design: true", normalized)
        self.assertNotIn("generate:", normalized)
        self.assertNotIn("fonts:", normalized)


class MobileImagePolicyTest(unittest.TestCase):
    def test_flutter_wrapper_tar_rejects_unexpected_members(self):
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as directory:
            archive = Path(directory) / "gradle-wrapper.tgz"
            with tarfile.open(archive, "w:gz") as tar:
                info = tarfile.TarInfo("../escape")
                info.size = 1
                tar.addfile(info, io.BytesIO(b"x"))
            result = subprocess.run(
                ["python3", str(Path(__file__).parent / "mobile_tar.py"),
                 "-xzf", str(archive), "-C", directory],
                capture_output=True,
            )
            self.assertNotEqual(result.returncode, 0)

    def test_android_platform_uses_official_api_37_package_id(self):
        dockerfile = (Path(__file__).parent / "Dockerfile.mobile").read_text()
        self.assertIn('"platforms;android-37.0"', dockerfile)
        self.assertNotIn('"platforms;android-37"', dockerfile)
        self.assertIn('"ndk;28.2.13676358"', dockerfile)
        self.assertIn('"build-tools;37.0.0"', dockerfile)

    def test_dependency_resolution_bounds_gradle_resources(self):
        dockerfile = (Path(__file__).parent / "Dockerfile.mobile").read_text()
        self.assertIn('GRADLE_OPTS="-Xmx128m" ./gradlew', dockerfile)
        self.assertIn("--max-workers=1", dockerfile)
        self.assertIn("-Dorg.gradle.jvmargs=-Xmx512m", dockerfile)
        self.assertIn("-XX:MaxMetaspaceSize=256m", dockerfile)
        self.assertIn("-XX:ReservedCodeCacheSize=128m", dockerfile)
        self.assertIn("-Pkotlin.compiler.execution.strategy=in-process", dockerfile)

    def test_candidate_resolves_metadata_without_application_builds(self):
        dockerfile = (Path(__file__).parent / "Dockerfile.mobile").read_text()
        dependencies, final = dockerfile.split("\nFROM toolchain\n", 1)
        for command in (
            "flutter test",
            "flutter build",
            "flutter analyze",
            "dart analyze",
        ):
            self.assertNotIn(command, dockerfile)
        self.assertIn("COPY apps/mobile/pubspec.yaml ./", dependencies)
        self.assertNotIn("COPY apps/mobile/ ./", dependencies)
        self.assertIn("flutter pub get --no-example", dependencies)
        self.assertIn("ciResolveDependencies", dependencies)
        self.assertNotIn("COPY --from=dependencies /dependencies", final)
        self.assertNotIn("hooks_runner", final)
        self.assertIn("COPY --from=dependencies /opt/pub-cache /opt/pub-cache", final)
        self.assertIn("COPY --from=dependencies /opt/sqlite-assets /opt/sqlite-assets", final)

    def test_network_open_proof_preserves_product_checks(self):
        script = (Path(__file__).parent / "mobile_offline_proof.sh").read_text()
        self.assertIn("flutter pub get\n", script)
        self.assertNotIn("flutter pub get --offline", script)
        self.assertNotIn("gradle.startParameter.offline", script)
        self.assertIn("for mode in debug release; do", script)
        self.assertIn('flutter build apk "--$mode" --no-pub --dart-define-from-file=config/production.json', script)
        self.assertIn("dart format --set-exit-if-changed lib/ test/", script)
        self.assertIn("flutter analyze --no-pub", script)
        self.assertIn("set -euo pipefail", script)

    def test_reviewed_ci_steps_include_all_coverage_gates(self):
        workflow = Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml"
        steps = assets.workflow_steps(workflow)
        self.assertEqual(len(steps), 4)
        self.assertIn("collect_empty_source_evidence_test.dart", steps[0])
        self.assertIn("--test-randomize-ordering-seed random", steps[1])
        self.assertIn("check_mobile_quality.py", steps[2])
        self.assertIn("--changed coverage/changed-files.txt", steps[2])
        self.assertIn("tooling-coverage-summary.json", steps[3])
        self.assertIn("hit * 100 < total * 80", steps[3])

    def test_workflow_mutation_rejected_before_execution(self):
        original = (Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml").read_text()
        mutations = (
            original.replace("mkdir -p coverage/tooling-python-trace-interim", "echo changed", 1),
            original.replace("      - name: " + assets.QUALITY_STEPS[0],
                             "      - name: removed", 1),
            original.replace("      - name: " + assets.QUALITY_STEPS[0],
                             "      - name: " + assets.QUALITY_STEPS[0] + "\n        run: echo duplicate\n      - name: " + assets.QUALITY_STEPS[0], 1),
            original.replace("      - name: " + assets.QUALITY_STEPS[0],
                             "      - name: " + assets.QUALITY_STEPS[0] + "\n        continue-on-error: true", 1),
        )
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as directory:
            workflow = Path(directory) / "ci.yml"
            for text in mutations:
                with self.subTest(text=text[:100]):
                    workflow.write_text(text)
                    with self.assertRaises(ValueError):
                        assets.workflow_steps(workflow)

    def test_unrelated_server_change_does_not_invalidate_mobile_contract(self):
        original = (Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml").read_text()
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as directory:
            workflow = Path(directory) / "ci.yml"
            self.assertIn("  server:\n", original)
            workflow.write_text(original.replace("  server:\n", "  server:\n    # unrelated server edit\n", 1))
            self.assertEqual(len(assets.workflow_steps(workflow)), 4)

    def test_each_reviewed_gate_is_executed_in_order_and_failures_propagate(self):
        workflow = Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml"
        reviewed = assets.workflow_steps(workflow)
        with mock.patch.object(assets, "workflow_steps", return_value=reviewed), \
             mock.patch.object(assets.subprocess, "run") as run:
            assets.run_quality(workflow, Path("."))
        self.assertEqual(run.call_count, 4)
        self.assertTrue(all(call.kwargs["check"] for call in run.call_args_list))

    def test_preflight_checks_reviewed_source_full_history_and_ruby(self):
        script = (Path(__file__).parent / "mobile_offline_proof.sh").read_text()
        dockerfile = (Path(__file__).parent / "Dockerfile.mobile").read_text()
        for required in ("--is-shallow-repository", 'git rev-parse HEAD',
                         'git merge-base --is-ancestor "$BASE_SHA" HEAD',
                         'git status --porcelain', 'ruby -rpsych -rjson',
                         'git-common-dir', 'SOURCE_SHA', 'RUNNER_TEMP'):
            self.assertIn(required, script)
        self.assertIn("python3 ruby libglu1-mesa", dockerfile)

    def test_preflight_rejects_mismatched_source_and_shallow_history(self):
        script = Path(__file__).parent / "mobile_offline_proof.sh"
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as directory:
            root = Path(directory)
            repo = root / "repo"
            repo.mkdir()
            env = dict(os.environ, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null")
            subprocess.run(["git", "init", "-q", str(repo)], check=True, env=env)
            (repo / "tracked").write_text("content")
            subprocess.run(["git", "-C", str(repo), "add", "tracked"], check=True, env=env)
            subprocess.run(["git", "-C", str(repo), "-c", "user.name=Test",
                            "-c", "user.email=test@example.invalid", "commit",
                            "-qm", "initial"], check=True, env=env)
            sha = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"],
                                          env=env, text=True).strip()
            bin_dir = root / "bin"
            bin_dir.mkdir()
            uname = bin_dir / "uname"
            uname.write_text("#!/bin/sh\nprintf 'x86_64\\n'\n")
            uname.chmod(0o755)
            env["PATH"] = str(bin_dir) + os.pathsep + env["PATH"]
            env.update(SOURCE_SHA="0" * 40, BASE_SHA=sha, RUNNER_TEMP=str(root))
            mismatch = subprocess.run(["bash", str(script.resolve())], cwd=repo, env=env)
            self.assertNotEqual(mismatch.returncode, 0)
            clone = root / "shallow"
            subprocess.run(["git", "clone", "-q", "--depth=1", repo.as_uri(), str(clone)],
                           check=True, env=env)
            env["SOURCE_SHA"] = sha
            shallow = subprocess.run(["bash", str(script.resolve())], cwd=clone, env=env)
            self.assertNotEqual(shallow.returncode, 0)


if __name__ == "__main__":
    unittest.main()
