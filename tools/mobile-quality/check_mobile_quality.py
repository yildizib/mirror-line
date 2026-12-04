#!/usr/bin/env python3
"""Fail-closed mobile gate: successful complete run, zero skips, >=80% LCOV."""

import argparse
import json
from pathlib import Path
import hashlib
import sys


def check_tests(text):
    if not text.strip():
        raise ValueError("Test report is empty")
    started = set()
    finished = set()
    visible = 0
    done = None
    for line in text.splitlines():
        # Flutter separates concurrent suite output with blank lines even in
        # machine mode. They carry no event and cannot mask an outcome.
        if not line.strip():
            continue
        event = json.loads(line)
        # `flutter test --machine` relays Dart tool-service notifications as
        # JSON lists (for example test.startedProcess). They are not test
        # protocol events and contain no pass/fail/skip information.
        if isinstance(event, list):
            if not all(
                isinstance(item, dict) and isinstance(item.get("event"), str)
                for item in event
            ):
                raise ValueError("Invalid machine tool notification")
            continue
        if not isinstance(event, dict):
            raise ValueError("Invalid machine event")
        kind = event.get("type")
        if done is not None and kind in {"testStart", "testDone", "done"}:
            raise ValueError("Test events appeared after run completion")
        if kind == "testStart":
            test = event["test"]
            identifier = test["id"]
            if identifier in started:
                raise ValueError("Duplicate test start")
            started.add(identifier)
            if test.get("metadata", {}).get("skip") is True:
                raise ValueError("Skipped test declared")
        elif kind == "testDone":
            identifier = event["testID"]
            if identifier not in started or identifier in finished:
                raise ValueError("Unmatched or repeated test completion")
            if event.get("skipped") is not False:
                raise ValueError("Skipped or unspecified test completion")
            if event.get("result") != "success":
                raise ValueError("A test did not succeed")
            finished.add(identifier)
            visible += event.get("hidden") is False
        elif kind == "error":
            raise ValueError("Test runner reported an error")
        elif kind == "done":
            if done is not None or event.get("success") is not True:
                raise ValueError("Test run did not complete successfully")
            done = event
    if done is None or not visible or not started or started != finished:
        raise ValueError("Incomplete test run or no executable tests")
    return {"passed": visible, "skipped": 0}


def check_coverage(text):
    files = {}
    current = None
    for line in text.splitlines():
        if line.startswith("SF:"):
            if current is not None:
                raise ValueError("Unterminated coverage record")
            current = line[3:].replace("\\", "/")
            if not current:
                raise ValueError("Empty coverage source")
            files.setdefault(current, {})
        elif line.startswith("DA:"):
            if current is None:
                raise ValueError("Line coverage has no source")
            values = line[3:].split(",")
            number, count = int(values[0]), int(values[1])
            if number <= 0 or count < 0:
                raise ValueError("Invalid line coverage")
            files[current][number] = max(files[current].get(number, 0), count)
        elif line == "end_of_record":
            if current is None:
                raise ValueError("Unexpected coverage terminator")
            current = None
    if current is not None:
        raise ValueError("Truncated coverage report")
    total = sum(len(lines) for lines in files.values())
    hit = sum(count > 0 for lines in files.values() for count in lines.values())
    if not total:
        raise ValueError("Coverage report has no measured lines")
    result = {"hit": hit, "total": total, "percent": 100 * hit / total}
    result["passes"] = hit * 5 >= total * 4  # Exact 80.00% passes.
    return result, files


def _empty_source_evidence(evidence_path, root, expected):
    if evidence_path is None:
        return set()
    document = json.loads(evidence_path.read_text())
    if (
        document.get("schema") != 1
        or document.get("producer") != "analyzer_ast_zero_executable_v1"
        or not isinstance(document.get("sources"), list)
    ):
        raise ValueError("Invalid empty-source evidence")
    proven = set()
    allowed_kinds = {
        "typedef_only",
        "abstract_interface",
        "abstract_final_constant_container",
        "plain_enum",
    }
    for entry in document["sources"]:
        if not isinstance(entry, dict) or set(entry) != {
            "path", "sha256", "kind", "executable_ranges"
        }:
            raise ValueError("Invalid empty-source evidence entry")
        path = root / entry["path"]
        resolved = path.resolve()
        if resolved not in expected or entry["kind"] not in allowed_kinds:
            raise ValueError("Empty-source evidence names an invalid source")
        if entry["executable_ranges"] != []:
            raise ValueError("Empty-source evidence must prove zero executable ranges")
        digest = hashlib.sha256(resolved.read_bytes()).hexdigest()
        if digest != entry["sha256"]:
            raise ValueError("Empty-source evidence hash is stale")
        if resolved in proven:
            raise ValueError("Duplicate empty-source evidence")
        proven.add(resolved)
    return proven


def audit_all_sources(files, source_root, empty_source_evidence=None):
    """Fail closed unless LCOV represents every source inside ``source_root``.

    LCOV uses executable lines, whereas a source absent from LCOV has no
    executable-line measurement at all. Substituting physical source lines
    would create a mixed and misleading percentage, so missing sources make
    collection incomplete instead of contributing an invented denominator.
    """
    root = Path(source_root).resolve()
    if not root.is_dir():
        raise ValueError("Mobile source root is missing")
    expected_paths = sorted(path.resolve() for path in root.rglob("*.dart") if path.is_file())
    expected = {path: path.relative_to(root).as_posix() for path in expected_paths}
    if not expected:
        raise ValueError("Mobile source root has no Dart sources")

    def resolve_source(source):
        raw = Path(source)
        candidates = [raw]
        if not raw.is_absolute():
            candidates += [root.parent / raw, root / raw]
            if source.startswith("lib/"):
                candidates.append(root / source[len("lib/"):])
        for candidate in candidates:
            try:
                resolved = candidate.resolve()
                resolved.relative_to(root)
            except ValueError:
                continue
            if resolved in expected:
                return resolved
        return None

    normalized = {}
    for source, lines in files.items():
        resolved = resolve_source(source)
        if resolved is None:
            continue
        target = normalized.setdefault(resolved, {})
        for line, count in lines.items():
            target[line] = max(target.get(line, 0), count)
    proven_empty = _empty_source_evidence(empty_source_evidence, root, expected)
    missing_paths = sorted(set(expected).difference(normalized).difference(proven_empty))
    missing = [expected[path] for path in missing_paths]
    hit = sum(count > 0 for lines in normalized.values() for count in lines.values())
    measured = sum(len(lines) for lines in normalized.values())
    if not measured:
        raise ValueError("Full source audit has no measured executable lines")
    return {
        "hit": hit,
        "total": measured,
        "percent": 100 * hit / measured,
        "missing_sources": missing,
        "collection_complete": not missing,
        "passes": not missing and hit * 5 >= measured * 4,
    }


def changed_coverage(files, changed, proven_empty=set(), source_root=None):
    results = {}
    for name in changed.splitlines():
        name = name.strip().replace("\\", "/")
        if name.startswith("apps/mobile/"):
            name = name[len("apps/mobile/"):]
        if not name.startswith("lib/") or not name.endswith(".dart"):
            continue
        lines = files.get(name)
        if lines is None:
            lines = next(
                (value for source, value in files.items()
                 if source.endswith("/apps/mobile/" + name)), None
            )
        candidate = Path(name)
        if source_root and not candidate.is_absolute():
            candidate = source_root.parent / name
        if not lines and (candidate.resolve() in proven_empty):
            results[name] = {"status": "empty_executable", "hit": 0, "total": 0}
        elif not lines:
            results[name] = {"status": "unmeasured", "hit": 0, "total": 0}
        else:
            hit = sum(count > 0 for count in lines.values())
            results[name] = {
                "status": "measured", "hit": hit, "total": len(lines),
                "percent": 100 * hit / len(lines),
            }
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tests", required=True, type=Path)
    parser.add_argument("--coverage", required=True, type=Path)
    parser.add_argument("--changed", type=Path)
    parser.add_argument("--source-root", type=Path)
    parser.add_argument("--empty-source-evidence", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        tests = check_tests(args.tests.read_text())
        coverage, files = check_coverage(args.coverage.read_text())
        if args.source_root:
            coverage = audit_all_sources(
                files, args.source_root, args.empty_source_evidence
            )
        proven_empty = (
            _empty_source_evidence(args.empty_source_evidence, args.source_root.resolve(),
                                   {path.resolve() for path in args.source_root.rglob("*.dart")})
            if args.source_root and args.empty_source_evidence else set()
        )
        changed = (
            changed_coverage(
                files,
                args.changed.read_text(),
                proven_empty,
                args.source_root.resolve() if args.source_root else None,
            )
            if args.changed else {}
        )
        report = {"tests": tests, "aggregate": coverage, "changed_files": changed}
        output = json.dumps(report, indent=2)
        print(output)
        if args.output:
            args.output.write_text(output + "\n")
        if not coverage["passes"]:
            raise ValueError("Whole-mobile line coverage must be at least 80%")
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        print(f"Mobile quality gate failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
