"""Validate parsed cache configuration and its restricted boolean expressions."""

import ast
import json
from pathlib import Path
import re
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
TRUSTED = (
    "github.event_name == 'push' && "
    "(github.ref == 'refs/heads/develop' || github.ref == 'refs/heads/main')"
)
READ_ONLY = (
    "github.event_name != 'push' || "
    "(github.ref != 'refs/heads/develop' && github.ref != 'refs/heads/main')"
)


def yaml_file(path):
    result = subprocess.run(
        ["ruby", "-rpsych", "-rjson", "-e",
         "puts JSON.generate(Psych.safe_load(File.read(ARGV[0])))", str(ROOT / path)],
        check=True, capture_output=True, text=True,
    )
    return json.loads(result.stdout)


def evaluate_expression(expression, variables):
    """Interpret the actual expression's limited equality/boolean subset.

    This is not a GitHub Actions emulator. It deliberately rejects unsupported
    syntax; actionlint and hosted runs remain necessary for platform semantics.
    """
    assert expression.startswith("${{") and expression.endswith("}}")
    body = expression[3:-2].strip()
    tokens = re.compile(r"\b(?:github\.(?:event_name|ref)|steps\.[\w-]+\.outputs\.cache-hit)\b")
    body = tokens.sub(lambda match: repr(variables[match.group()]), body)
    body = body.replace("&&", " and ").replace("||", " or ")

    def interpret(node):
        if isinstance(node, ast.Expression):
            return interpret(node.body)
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            return node.value
        if isinstance(node, ast.BoolOp):
            values = [interpret(value) for value in node.values]
            if isinstance(node.op, ast.And):
                return all(values)
            if isinstance(node.op, ast.Or):
                return any(values)
        if isinstance(node, ast.Compare) and len(node.ops) == 1:
            left = interpret(node.left)
            right = interpret(node.comparators[0])
            if isinstance(node.ops[0], ast.Eq):
                return left == right
            if isinstance(node.ops[0], ast.NotEq):
                return left != right
        raise ValueError(f"unsupported expression: {ast.dump(node)}")

    return interpret(ast.parse(body, mode="eval"))


class DependencyCachePolicyTest(unittest.TestCase):
    def setUp(self):
        self.workflow = yaml_file(".github/workflows/ci.yml")
        self.action = yaml_file(".github/actions/flutter-dependencies/action.yml")
        self.steps = self.action["runs"]["steps"]
        self.by_name = {step["name"]: step for step in self.steps}

    def test_cache_paths_keys_and_version_boundaries(self):
        sdk = self.by_name["Restore Flutter SDK"]["with"]
        pub = self.by_name["Restore Pub packages"]["with"]
        setup = self.by_name["Set up Flutter"]["with"]
        self.assertEqual(setup["cache"], "false")
        self.assertEqual(setup["pub-cache"], "false")
        self.assertEqual(setup["flutter-version"], "3.47.1")
        self.assertEqual(setup["cache-path"], sdk["path"])
        self.assertEqual(setup["pub-cache-path"], pub["path"])
        for restored, saved_name in ((sdk, "Save Flutter SDK"),
                                     (pub, "Save Pub packages")):
            saved = self.by_name[saved_name]["with"]
            self.assertEqual(restored["key"], saved["key"])
            self.assertEqual(restored["path"], saved["path"])
        sdk_key = "flutter-sdk-v1-${{ runner.os }}-${{ runner.arch }}-3.47.1"
        pub_prefix = "flutter-pub-v1-${{ runner.os }}-${{ runner.arch }}-3.47.1-"
        self.assertEqual(sdk["key"], sdk_key)
        self.assertNotIn("restore-keys", sdk)
        self.assertEqual(pub["restore-keys"].strip(), pub_prefix)
        self.assertEqual(pub["key"], pub_prefix + "${{ hashFiles('apps/mobile/pubspec.yaml') }}")
        def render(template, os_name, arch, version):
            return (template.replace("${{ runner.os }}", os_name)
                    .replace("${{ runner.arch }}", arch)
                    .replace("3.47.1", version)
                    .replace("${{ hashFiles('apps/mobile/pubspec.yaml') }}", "old-hash"))

        cached = render(pub["key"], "Linux", "X64", "3.47.1")
        for os_name, arch, version, compatible in (
            ("Linux", "X64", "3.47.1", True),
            ("Linux", "ARM64", "3.47.1", False),
            ("Windows", "X64", "3.47.1", False),
            ("Linux", "X64", "3.47.2", False),
        ):
            prefix = render(pub["restore-keys"].strip(), os_name, arch, version)
            self.assertEqual(cached.startswith(prefix), compatible)

    def test_restore_setup_unconditional_resolution_then_save(self):
        names = [step["name"] for step in self.steps]
        self.assertEqual(names, ["Restore Flutter SDK", "Restore Pub packages",
                                 "Set up Flutter", "Resolve Pub dependencies",
                                 "Save Flutter SDK", "Save Pub packages"])
        for name in names[:4]:
            self.assertNotIn("if", self.by_name[name])
        pub_get = self.by_name["Resolve Pub dependencies"]
        self.assertEqual(pub_get["run"], "flutter pub get")
        self.assertEqual(pub_get["working-directory"], "apps/mobile")
        for job_name in ("mobile-analyze", "mobile-test", "mobile-build"):
            steps = self.workflow["jobs"][job_name]["steps"]
            self.assertEqual(sum(step.get("uses") == "./.github/actions/flutter-dependencies"
                                 for step in steps), 1)
            self.assertTrue(any("PUB_CACHE=$RUNNER_TEMP/mirrorline-pub-cache"
                                in step.get("run", "") for step in steps))

    def test_actual_save_and_gradle_predicates(self):
        cases = [
            ("push", "refs/heads/develop", True),
            ("push", "refs/heads/main", True),
            ("push", "refs/heads/feature", False),
            ("push", "refs/tags/v1", False),
            ("pull_request", "refs/pull/1/merge", False),
            ("pull_request", "refs/heads/develop", False),
            ("pull_request_target", "refs/heads/main", False),
            ("workflow_dispatch", "refs/heads/main", False),
            ("schedule", "refs/heads/main", False),
        ]
        for name, cache_id in (("Save Flutter SDK", "flutter-cache"),
                               ("Save Pub packages", "pub-cache")):
            expression = self.by_name[name]["if"]
            self.assertEqual(expression,
                "${{ " + TRUSTED + f" && steps.{cache_id}.outputs.cache-hit != 'true' " + "}}")
            for event, ref, trusted in cases:
                for hit in ("true", "false", ""):
                    variables = {"github.event_name": event, "github.ref": ref,
                                 f"steps.{cache_id}.outputs.cache-hit": hit}
                    self.assertEqual(evaluate_expression(expression, variables),
                                     trusted and hit != "true", (event, ref, hit))
        for job_name in ("mobile-build", "server"):
            steps = self.workflow["jobs"][job_name]["steps"]
            gradle = [step for step in steps
                      if step.get("uses") == "gradle/actions/setup-gradle@v4"]
            self.assertEqual(len(gradle), 1)
            policy = gradle[0]["with"]["cache-read-only"]
            self.assertEqual(policy, "${{ " + READ_ONLY + " }}")
            for event, ref, trusted in cases:
                self.assertEqual(evaluate_expression(policy, {
                    "github.event_name": event, "github.ref": ref}), not trusted)
            self.assertIn("caches/build-cache-1",
                          gradle[0]["with"]["gradle-home-cache-excludes"].splitlines())
            self.assertTrue(any("GRADLE_USER_HOME=$RUNNER_TEMP/" in step.get("run", "")
                                for step in steps))
            self.assertFalse(any(step.get("with", {}).get("cache") == "gradle"
                                 for step in steps))
        self.assertIn("./gradlew clean build --no-build-cache",
                      [s.get("run") for s in self.workflow["jobs"]["server"]["steps"]])


if __name__ == "__main__":
    unittest.main()
