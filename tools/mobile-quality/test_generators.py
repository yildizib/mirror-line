from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from generate_acceptance_manifest import parse
from generate_all_lib_imports import generate


class GeneratorTest(unittest.TestCase):
    def test_library_harness_imports_every_dart_source_and_requests_evidence(self):
        with TemporaryDirectory() as directory:
            root = Path(directory) / "lib"
            root.mkdir()
            (root / "a.dart").write_text("void a() {}\n")
            (root / "nested").mkdir()
            (root / "nested" / "b.dart").write_text("void b() {}\n")
            output = Path(directory) / "test.dart"
            evidence = Path(directory) / "evidence.json"
            with patch("generate_all_lib_imports.subprocess.run") as run:
                generate(root, output, evidence)
            text = output.read_text()
            self.assertIn("package:mirrorline/a.dart", text)
            self.assertIn("package:mirrorline/nested/b.dart", text)
            self.assertIn("coverage harness loads every mobile library", text)
            self.assertTrue(run.called)
            self.assertIn(str(evidence), run.call_args.args[0])

    def test_library_harness_rejects_missing_or_empty_roots(self):
        with self.assertRaises(ValueError):
            generate("missing", "output.dart")
        with TemporaryDirectory() as directory:
            with self.assertRaises(ValueError):
                generate(directory, Path(directory) / "output.dart")

    def test_acceptance_manifest_requires_exact_screen_and_variant_totals(self):
        with TemporaryDirectory() as directory:
            source = Path(directory) / "screens.md"
            rows = []
            for index in range(96):
                variants = "a,b,c" if index < 60 else "a,b"
                rows.append(f"| S{index} | Name | Detail | {variants} |")
            source.write_text("\n".join(rows))
            manifest = parse(source)
            self.assertEqual(len(manifest), 96)
            self.assertEqual(sum(map(len, manifest.values())), 252)
            source.write_text("| S1 | Name | Detail | a |\n")
            with self.assertRaises(ValueError):
                parse(source)


if __name__ == "__main__":
    unittest.main()
