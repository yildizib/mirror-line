"""Map changed production lines to existing coverage evidence, without guessing."""

import dis
import pickle
from pathlib import Path
import re
import subprocess
import types
import xml.etree.ElementTree as ET


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args])


def changed_lines(root, base, candidate):
    names = git(root, "diff", "--no-renames", "--name-only", "-z", base, candidate)
    result = {}
    for name in names.decode("utf-8").split("\0"):
        if not name:
            continue
        diff = git(root, "diff", "--no-ext-diff", "--no-renames", "--unified=0",
                   base, candidate, "--", name).decode("utf-8")
        lines = set()
        position = None
        for line in diff.splitlines():
            header = re.match(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@", line)
            if header:
                position = int(header.group(1))
            elif position is not None and line.startswith("+"):
                lines.add(position)
                position += 1
            elif position is not None and line.startswith(" "):
                position += 1
        result[name] = sorted(lines)
    return result


def lcov(path, root):
    result = {}
    if not path.is_file():
        return result
    current = None
    for line in path.read_text().splitlines():
        if line.startswith("SF:"):
            source = line[3:]
            source_path = Path(source)
            if source_path.is_absolute():
                try:
                    source = source_path.relative_to(root / "apps/mobile").as_posix()
                except ValueError:
                    current = None
                    continue
            source = source.removeprefix("./")
            current = source if source.startswith("apps/mobile/") else "apps/mobile/" + source
            result.setdefault(current, {})
        elif current and line.startswith("DA:"):
            number, count, *_ = line[3:].split(",")
            result[current][int(number)] = int(count) > 0
    return result


def jacoco(path):
    result = {}
    if not path.is_file():
        return result
    for package in ET.parse(path).getroot().findall("package"):
        for source in package.findall("sourcefile"):
            suffix = package.get("name", "") + "/" + source.get("name", "")
            result[suffix] = {
                int(line.get("nr")): int(line.get("ci", "0")) > 0
                for line in source.findall("line")
            }
    return result


def executable_lines(code):
    lines = {number for _, number in dis.findlinestarts(code)}
    for value in code.co_consts:
        if isinstance(value, types.CodeType):
            lines.update(executable_lines(value))
    return lines


def trace_counts(path, root):
    if not path.is_file():
        return {}
    with path.open("rb") as stream:
        counts, _, _ = pickle.load(stream)
    result = {}
    for (filename, line), count in counts.items():
        try:
            relative = Path(filename).resolve().relative_to(root).as_posix()
        except ValueError:
            continue
        result.setdefault(relative, {})[line] = count > 0
    return result


def report(root, evidence, base, candidate):
    changes = changed_lines(root, base, candidate)
    reports = {
        "mobile": lcov(evidence / "mobile-test/coverage/lcov.info", root),
        "server": jacoco(evidence / "server-build/reports/jacoco/test/jacocoTestReport.xml"),
        "qa": trace_counts(evidence / "qa-trace.dat", root),
    }
    areas = {name: {"files": [], "covered": 0, "executable": 0,
                    "result": "N/A", "reason": "No changed production files"}
             for name in (*reports, "other")}
    for name, lines in changes.items():
        if name.startswith("apps/mobile/lib/") and name.endswith(".dart"):
            area, coverage = "mobile", reports["mobile"].get(name)
        elif name.startswith("apps/server/src/main/") and name.endswith((".kt", ".java")):
            area = "server"
            matches = [data for suffix, data in reports["server"].items()
                       if name.endswith("/" + suffix)]
            coverage = matches[0] if len(matches) == 1 else None
        elif name.startswith("tools/qa/") and not (
            Path(name).name.startswith("test_") or Path(name).name.endswith("_test.py")
        ):
            area = "qa"
            coverage = reports["qa"].get(name)
            if coverage is not None and (name.endswith(".py") or name.endswith("/verify")):
                source = (root / name).read_text()
                executable = executable_lines(compile(source, name, "exec"))
                coverage = {line: coverage.get(line, False) for line in executable}
        elif (name.startswith(("apps/mobile/android/app/src/main/", "apps/mobile/ios/Runner/",
                               "apps/server/src/main/", "tools/", "infra/"))
              and Path(name).suffix in (".py", ".sh", ".dart", ".kt", ".java", ".swift",
                                        ".js", ".ts", ".sql")
              and not (Path(name).name.startswith("test_")
                       or Path(name).name.endswith(("_test.py", "_test.dart", ".test.ts", ".test.js")))):
            area, coverage = "other", None
        else:
            continue
        item = {"path": name, "changed_lines": lines}
        target = areas[area]
        target["files"].append(item)
        if not lines:
            item.update(result="N/A", reason="No added or modified candidate lines")
        elif coverage is None:
            item.update(result="UNKNOWN", reason="No unambiguous line coverage report")
        else:
            measured = sorted(set(lines) & set(coverage))
            covered = sum(bool(coverage[line]) for line in measured)
            unmatched = sorted(set(lines) - set(coverage))
            unknown = []
            if area != "qa" and unmatched:
                source_path = root / name
                source_lines = source_path.read_text().splitlines() if source_path.is_file() else []
                for number in unmatched:
                    text = source_lines[number - 1].strip() if number <= len(source_lines) else "?"
                    if text and not text.startswith(("//", "/*", "*")) and text not in ("{", "}", "};"):
                        unknown.append(number)
            item.update(result="UNKNOWN" if unknown else "MEASURED" if measured else "N/A",
                        covered=covered,
                        executable=len(measured), executable_lines=measured,
                        covered_lines=[line for line in measured if coverage[line]],
                        uncovered_lines=[line for line in measured if not coverage[line]],
                        unmapped_changed_lines=unknown)
            if unknown:
                item["reason"] = "Changed source lines have no coverage points and cannot be classified"
            elif not measured:
                item["reason"] = "Changed lines have no executable coverage points"
            target["covered"] += covered
            target["executable"] += len(measured)
    for area in areas.values():
        if area["files"]:
            if any(item["result"] == "UNKNOWN" for item in area["files"]):
                area.update(result="UNKNOWN", reason="At least one changed file is unmeasured")
            elif area["executable"]:
                area.update(result="MEASURED", reason=None)
            else:
                area.update(result="N/A", reason="No changed executable lines")
    return {"candidate": candidate, "merge_base": base, "areas": areas}
