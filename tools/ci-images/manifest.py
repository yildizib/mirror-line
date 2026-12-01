"""Fingerprint dependency inputs and record a resolved Pub lock as evidence.

This inventory is a prerequisite, not proof that an image is complete or
offline-safe. The resolved lock remains an artifact, never a tracked lockfile.
"""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]


def inputs(root, kind):
    """Enumerate build definitions, including newly introduced Gradle files."""
    prefix = "apps/mobile/android/" if kind == "mobile" else "apps/server/"
    tracked = subprocess.check_output(
        ["git", "ls-files", "-z"], cwd=root
    ).decode().split("\0")
    names = ("gradle.properties", "gradle-wrapper.properties", "gradle-wrapper.jar")
    files = [
        path for path in tracked
        if (path == "apps/mobile/pubspec.yaml" and kind == "mobile")
        or (path.startswith(prefix) and (
            path.endswith((".gradle", ".gradle.kts", ".versions.toml"))
            or Path(path).name in names))
    ]
    if any(not (root / path).is_file() for path in files):
        raise ValueError("a tracked dependency input is missing")
    return sorted(set(files))


def fingerprint(root, kind):
    paths = inputs(root, kind)
    if not paths:
        raise ValueError(f"no tracked {kind} dependency inputs")
    return {path: hashlib.sha256((root / path).read_bytes()).hexdigest()
            for path in paths}


def manifest(root, kind, source, lock=None):
    if not re_full_sha(source):
        raise ValueError("source must be a full 40-character commit SHA")
    data = {"schema": 1, "kind": kind, "source_sha": source,
            "inputs": fingerprint(root, kind)}
    if kind == "mobile":
        if lock is None or not lock.is_file():
            raise ValueError("mobile inventory requires a resolved pubspec.lock")
        data["resolved_pub_lock_sha256"] = hashlib.sha256(lock.read_bytes()).hexdigest()
    return data


def re_full_sha(value):
    return len(value) == 40 and all(c in "0123456789abcdef" for c in value)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("create", "check"))
    parser.add_argument("--kind", required=True, choices=("mobile", "server"))
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--source-sha")
    parser.add_argument("--lock", type=Path)
    args = parser.parse_args()
    try:
        if args.mode == "create":
            actual = subprocess.check_output(
                ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
            ).strip()
            if args.source_sha != actual:
                raise ValueError("reviewed source SHA does not match checked-out HEAD")
            args.manifest.write_text(json.dumps(
                manifest(ROOT, args.kind, actual, args.lock), indent=2
            ) + "\n")
        else:
            data = json.loads(args.manifest.read_text())
            if data.get("schema") != 1 or data.get("kind") != args.kind:
                raise ValueError("manifest schema or kind mismatch")
            if data.get("inputs") != fingerprint(ROOT, args.kind):
                raise ValueError("dependency inputs differ from candidate manifest")
            if args.kind == "mobile":
                if args.lock is None or hashlib.sha256(args.lock.read_bytes()).hexdigest() != data.get("resolved_pub_lock_sha256"):
                    raise ValueError("resolved Pub lock does not match candidate manifest")
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        print(f"dependency inventory: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
