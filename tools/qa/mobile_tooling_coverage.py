"""Apply the CI coverage gate to all owned mobile-quality production tools."""

import json
import re
import sys
from pathlib import Path


def main():
    coverage, tooling_root = map(Path, sys.argv[1:])
    reports = list((coverage / "tooling-python-trace").glob("*.cover"))
    python_counts = {}
    for source in tooling_root.glob("*.py"):
        if source.name.startswith("test_"):
            continue
        suffix = source.stem + ".cover"
        matches = [p for p in reports if p.name == suffix or p.name.endswith("." + suffix)]
        if len(matches) != 1:
            raise SystemExit(f"missing or ambiguous trace report: {source.name}")
        markers = [
            m for line in matches[0].read_text().splitlines()
            if (m := re.match(r"^(?:\s*(\d+):|(>>>>>>))", line))
        ]
        if not markers:
            raise SystemExit(f"empty trace report: {source.name}")
        python_counts[source.name] = (sum(m.group(1) is not None for m in markers), len(markers))

    report = json.loads((coverage / "tooling-collector-vm-source-report.json").read_text())
    dart_counts = {}
    for source in tooling_root.glob("*.dart"):
        if source.name.endswith("_test.dart"):
            continue
        needle = f"/tools/mobile-quality/{source.name}"
        index = next(
            (i for i, script in enumerate(report["scripts"]) if script["uri"].endswith(needle)),
            None,
        )
        if index is None:
            raise SystemExit(f"unmeasured Dart tooling source: {source.name}")
        ranges = [r.get("coverage", {}) for r in report["ranges"] if r.get("scriptIndex") == index]
        hit = sum(len(r.get("hits", [])) for r in ranges)
        total = hit + sum(len(r.get("misses", [])) for r in ranges)
        if not total:
            raise SystemExit(f"Dart tooling source has no coverage points: {source.name}")
        dart_counts[source.name] = (hit, total)
    if not python_counts or not dart_counts:
        raise SystemExit("missing Python or Dart production tooling sources")
    counts = list(python_counts.values()) + list(dart_counts.values())
    hit, total = sum(x[0] for x in counts), sum(x[1] for x in counts)
    result = {
        "scope": "complete owned production tools/mobile-quality sources; separate from apps/mobile/lib coverage",
        "python": python_counts,
        "dart": dart_counts,
        "aggregate": {"hit": hit, "total": total, "percent": hit * 100 / total, "threshold": 80},
    }
    (coverage / "tooling-coverage-summary.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    if hit * 100 < total * 80:
        raise SystemExit("mobile-quality tooling coverage is below 80%")


if __name__ == "__main__":
    main()
