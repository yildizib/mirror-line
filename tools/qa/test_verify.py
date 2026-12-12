"""Regression tests for the deliberately fail-closed QA entry point."""

import importlib.machinery
import importlib.util
import subprocess
import unittest
from pathlib import Path
from unittest import mock


LOADER = importlib.machinery.SourceFileLoader(
    "verify", str(Path(__file__).with_name("verify"))
)
SPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)
verify = importlib.util.module_from_spec(SPEC)
LOADER.exec_module(verify)


class VerifyTests(unittest.TestCase):
    def test_abbreviated_candidate_is_rejected(self):
        with mock.patch.object(verify, "git", return_value="a" * 40):
            with self.assertRaisesRegex(ValueError, "full commit"):
                verify.full_commit(Path("."), "aaaa")

    def test_full_candidate_is_accepted(self):
        commit = "a" * 40
        with mock.patch.object(verify, "git", return_value=commit):
            self.assertEqual(verify.full_commit(Path("."), commit), commit)

    def test_all_eight_controls_are_explicitly_incomplete(self):
        self.assertEqual(len(verify.CHECKS), 8)
        self.assertEqual(len(set(verify.CHECKS)), 8)

    def test_complete_input_cannot_yield_pass(self):
        commit = "a" * 40
        project = Path("/example/project")
        root = project / "checkout"
        evidence = project / "evidence"

        def git(_root, *args):
            if args == ("rev-parse", "--show-toplevel"):
                return str(root)
            if args == ("rev-parse", "--path-format=absolute", "--git-common-dir"):
                return str(project / ".git")
            if args[:2] == ("rev-parse", "--verify"):
                return commit
            if args in (("status", "--porcelain", "--untracked-files=all"), ("clean", "-ndx")):
                return ""
            return commit

        with (
            mock.patch.object(verify, "git", side_effect=git),
            mock.patch.object(verify.subprocess, "run", return_value=subprocess.CompletedProcess([], 1)),
            mock.patch.object(Path, "mkdir"),
            mock.patch.object(Path, "write_text") as write,
            mock.patch.object(verify.os, "chmod"),
            mock.patch.object(
                verify.sys,
                "argv",
                ["verify", "--candidate", commit, "--base", commit, "--evidence", str(evidence)],
            ),
        ):
            self.assertEqual(verify.main(), 1)
        self.assertIn('"result": "INCOMPLETE"', write.call_args.args[0])


if __name__ == "__main__":
    unittest.main()
