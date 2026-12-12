import tempfile
from pathlib import Path
import unittest

from validate_records import validate


class RecordValidationTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.write("docs/plan.md", "# Roadmap\n")
        self.write("docs/tasks.md", "# Work\n| F-1 — Example |\n")
        self.folder = "docs/features/F-1-example"
        self.write(f"{self.folder}/plan.md", "# Plan\n\n## K1\n")
        self.write(f"{self.folder}/tasks.md", "| F-1/T1 | K1 | — | Pending |\n")
        self.write(f"{self.folder}/teslim-kaydi.md", "# Evidence\n\nPENDING\n")

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def test_valid(self):
        self.assertEqual([], validate(self.root))

    def test_duplicate_work(self):
        self.write("docs/fixes/F-1-duplicate/plan.md", "# Plan\n\n## K1\n")
        self.write("docs/fixes/F-1-duplicate/tasks.md", "| F-1/T2 | K1 | — |\n")
        self.write("docs/fixes/F-1-duplicate/teslim-kaydi.md", "PENDING\n")
        self.assertTrue(any("duplicate work ID F-1" in e for e in validate(self.root)))

    def test_undefined_criterion_and_dependency(self):
        self.write(f"{self.folder}/tasks.md", "| F-1/T1 | K9 | F-1/T9 |\n")
        errors = "\n".join(validate(self.root))
        self.assertIn("undefined K9", errors)
        self.assertIn("undefined dependency F-1/T9", errors)

    def test_criterion_range_checks_intermediate_targets(self):
        self.write(f"{self.folder}/plan.md", "# Plan\n\n## K1\n\n## K3\n")
        self.write(f"{self.folder}/tasks.md", "| F-1/T1 | K1–K3 | — |\n")
        self.assertTrue(any("undefined K2" in e for e in validate(self.root)))

    def test_task_needs_criterion(self):
        self.write(f"{self.folder}/tasks.md", "| F-1/T1 | — | — |\n")
        self.assertTrue(any("no acceptance criterion" in e for e in validate(self.root)))

    def test_column_order_is_taken_from_header(self):
        self.write(f"{self.folder}/tasks.md", "| Kimlik | Sorumlu | Kriter | Bağımlılık |\n| F-1/T1 | Dev | K1 | — |\n")
        self.assertEqual([], validate(self.root))

    def test_broken_section(self):
        self.write("docs/plan.md", "[plan](features/F-1-example/plan.md#missing)\n")
        self.assertTrue(any("broken section" in e for e in validate(self.root)))

    def test_broken_evidence_file(self):
        self.write(f"{self.folder}/teslim-kaydi.md", "[evidence](missing.md)\n")
        self.assertTrue(any("broken link" in e for e in validate(self.root)))

    def test_duplicate_task(self):
        self.write(f"{self.folder}/tasks.md", "| F-1/T1 | K1 | — |\n| F-1/T1 | K1 | — |\n")
        self.assertTrue(any("duplicate task ID" in e for e in validate(self.root)))

    def test_duplicate_criterion(self):
        self.write(f"{self.folder}/plan.md", "# Plan\n\n## K1\n\n## K1\n")
        self.assertTrue(any("duplicate acceptance criterion" in e for e in validate(self.root)))

    def test_missing_record_and_unlisted_work(self):
        (self.root / self.folder / "teslim-kaydi.md").unlink()
        self.write("docs/tasks.md", "# No work\n")
        errors = "\n".join(validate(self.root))
        self.assertIn("missing teslim-kaydi.md", errors)
        self.assertIn("missing work ID F-1", errors)

    def test_wrong_owner_and_undefined_work(self):
        self.write(f"{self.folder}/tasks.md", "| F-2/T1 | K1 | — |\n")
        self.write("docs/tasks.md", "| F-1 — Example |\n| F-2 — Other |\n")
        errors = "\n".join(validate(self.root))
        self.assertIn("belongs to another work", errors)
        self.assertIn("undefined work ID F-2", errors)

    def test_duplicate_listed_work_and_missing_criteria(self):
        self.write("docs/tasks.md", "| F-1 — Example |\n| F-1 — Duplicate |\n")
        self.write(f"{self.folder}/plan.md", "# Plan\n")
        errors = "\n".join(validate(self.root))
        self.assertIn("duplicate work ID F-1", errors)
        self.assertIn("no acceptance criteria", errors)

    def test_internal_anchors_and_external_link(self):
        self.write("docs/plan.md", "# Title\n# Title\n[second](#title-1)\n[external](https://example.org/missing)\n")
        self.assertEqual([], validate(self.root))

    def test_link_cannot_escape_root(self):
        self.write("docs/plan.md", "[escape](../../outside.md)\n")
        self.assertTrue(any("broken link" in e for e in validate(self.root)))


if __name__ == "__main__":
    unittest.main()
