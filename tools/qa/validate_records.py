#!/usr/bin/env python3
"""Validate repository work records and their local Markdown links offline."""

from pathlib import Path
import re
import sys
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[2]
WORK_ID = re.compile(r"^(?:F|FIX)-\d+$")
TASK_ID = re.compile(r"(?:F|FIX)-\d+/T\d+")
CRITERION = re.compile(r"\bK\d+\b")
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")


def criterion_references(value):
    result = set(CRITERION.findall(value))
    for start, end in re.findall(r"\bK(\d+)\s*[–-]\s*K(\d+)\b", value):
        result.update(f"K{number}" for number in range(int(start), int(end) + 1))
    return result


def separator_row(cells):
    return bool(cells) and all(re.fullmatch(r":?-{3,}:?", cell) for cell in cells)


def anchors(text):
    result = set()
    counts = {}
    for heading in re.findall(r"^#{1,6}\s+(.+?)\s*#*\s*$", text, re.M):
        heading = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", heading)
        heading = re.sub(r"[^\w\- ]", "", heading.lower(), flags=re.UNICODE)
        slug = heading.replace(" ", "-")
        count = counts.get(slug, 0)
        counts[slug] = count + 1
        result.add(slug if count == 0 else f"{slug}-{count}")
    return result


def validate(root):
    root = Path(root).resolve()
    errors = []
    records = {}
    tasks = {}
    dependencies = []
    managed = [root / "docs" / "plan.md", root / "docs" / "tasks.md"]
    managed.extend(sorted((root / "docs" / "contracts").glob("*.md")))

    def error(path, message):
        errors.append(f"{path.relative_to(root)}: {message}")

    for category in ("features", "fixes"):
        parent = root / "docs" / category
        if not parent.exists():
            continue
        for folder in sorted(p for p in parent.iterdir() if p.is_dir()):
            ident = folder.name.split("-", 2)
            ident = "-".join(ident[:2])
            if not WORK_ID.fullmatch(ident):
                continue
            if ident in records:
                error(folder, f"duplicate work ID {ident}")
            records[ident] = folder
            for name in ("plan.md", "tasks.md", "teslim-kaydi.md"):
                path = folder / name
                if not path.is_file():
                    error(folder, f"missing {name}")
                else:
                    managed.append(path)
            plan = folder / "plan.md"
            task_file = folder / "tasks.md"
            if not plan.is_file() or not task_file.is_file():
                continue
            definitions = re.findall(
                r"^\s*(?:\|\s*(K\d+)\s*\||[-*]\s+\*\*(K\d+):?\*\*|#{1,6}\s+(K\d+)\b)",
                plan.read_text(),
                re.M,
            )
            defined = [next(value for value in row if value) for row in definitions]
            criteria = set(defined)
            if not criteria:
                error(plan, "no acceptance criteria")
            if len(criteria) != len(defined):
                error(plan, "duplicate acceptance criterion")
            criterion_index, dependency_index = 1, 2
            managed_table = False
            for line in task_file.read_text().splitlines():
                cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
                if not line.startswith("|") or not cells:
                    managed_table = False
                    continue
                if "Kriter" in cells and "Bağımlılık" in cells:
                    criterion_index = cells.index("Kriter")
                    dependency_index = cells.index("Bağımlılık")
                    managed_table = True
                    continue
                if separator_row(cells):
                    continue
                match = TASK_ID.fullmatch(cells[0])
                if not match:
                    if not managed_table and not cells[0].startswith(("F-", "FIX-")):
                        continue
                    task = cells[0]
                    error(task_file, f"invalid task ID {task}")
                else:
                    task = match.group()
                    if not task.startswith(ident + "/"):
                        error(task_file, f"task {task} belongs to another work")
                    if task in tasks:
                        error(task_file, f"duplicate task ID {task}")
                    tasks[task] = task_file
                criteria_cell = cells[criterion_index] if len(cells) > criterion_index else ""
                references = criterion_references(criteria_cell)
                if not references:
                    error(task_file, f"{task} has no acceptance criterion")
                for criterion in references:
                    if criterion not in criteria:
                        error(task_file, f"{task} references undefined {criterion}")
                dependency_cell = cells[dependency_index] if len(cells) > dependency_index else ""
                for dependency in re.findall(r"(?:(?:F|FIX)-\d+/)?T\d+", dependency_cell):
                    dependencies.append((task_file, task, dependency if "/" in dependency else f"{ident}/{dependency}"))
    for path, task, dependency in dependencies:
        if dependency not in tasks:
            error(path, f"{task} references undefined dependency {dependency}")
    work_list = root / "docs" / "tasks.md"
    if work_list.is_file():
        listed = []
        managed_table = False
        for line in work_list.read_text().splitlines():
            if not line.startswith("|"):
                managed_table = False
                continue
            cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
            if cells[0] in ("İş", "İş Kimliği", "Kimlik", "Ana iş"):
                managed_table = True
                continue
            if separator_row(cells):
                continue
            if not managed_table and not cells[0].startswith(("F-", "FIX-")):
                continue
            match = re.match(r"^((?:F|FIX)-\d+)(?:\s*(?:—|-)|$)", cells[0])
            if not match:
                error(work_list, f"invalid work ID {cells[0].split()[0] if cells[0] else '(empty)'}")
                continue
            ident = match.group(1)
            listed.append(ident)
            if ident in records:
                targets = set()
                for raw in LINK.findall(line):
                    parsed = urlsplit(raw)
                    if not parsed.scheme and not parsed.netloc:
                        targets.add((work_list.parent / unquote(parsed.path)).resolve())
                for name in ("plan.md", "tasks.md", "teslim-kaydi.md"):
                    expected = (records[ident] / name).resolve()
                    if expected not in targets:
                        error(work_list, f"{ident} missing canonical link {expected.relative_to(root)}")
        for ident in set(listed):
            if listed.count(ident) > 1:
                error(work_list, f"duplicate work ID {ident}")
            if ident not in records:
                error(work_list, f"undefined work ID {ident}")
        for ident in records:
            if ident not in listed:
                error(work_list, f"missing work ID {ident}")
    for path in managed:
        if not path.is_file():
            error(path, "missing managed document")
            continue
        for raw in LINK.findall(path.read_text()):
            parsed = urlsplit(raw)
            if parsed.scheme or parsed.netloc:
                continue
            target = (path.parent / unquote(parsed.path)).resolve() if parsed.path else path
            if not target.is_relative_to(root) or not target.exists():
                error(path, f"broken link {raw}")
            elif parsed.fragment and target.is_file():
                if unquote(parsed.fragment) not in anchors(target.read_text()):
                    error(path, f"broken section {raw}")
    return errors


def main():
    errors = validate(ROOT)
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("Records validation PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
