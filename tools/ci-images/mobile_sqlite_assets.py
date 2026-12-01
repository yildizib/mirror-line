"""Fetch or install only sqlite3 hook dependency files, never hook outputs."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import urllib.request


ASSETS = (
    "libsqlite3.x64.linux.so",
    "libsqlite3.arm.android.so",
    "libsqlite3.arm64.android.so",
    "libsqlite3.x64.android.so",
)
RELEASE = "sqlite3-3.9.2"
QUALITY_STEPS = (
    "Collect mobile-quality tooling coverage",
    "Run all mobile tests with coverage",
    "Enforce successful tests, zero skips, and coverage at least 80%",
    "Enforce mobile-quality tooling coverage at least 80%",
)
STEP_SHA256 = (
    "cfcd353ac88126f4a7237452d37a038605555cb34a17f4cf5d3041285eb93d7d",
    "7b63d531619201e18ca93c38010dab314ef6f70fdc7cd8e203dd0263f7dafb97",
    "1fe63d371b1c22894361884d82c33e11e64e57c4e260bf0cb9c325550bfb4569",
    "04450194c4da41d08104db61b60ef5dd7b9a2deababd4191324e71399392ec0c",
)
PARSE_YAML = r"""
require 'psych'
require 'json'
document = Psych.parse_stream(STDIN.read)
check = lambda do |node|
  if node.is_a?(Psych::Nodes::Mapping)
    keys = node.children.each_slice(2).map(&:first)
    raise 'non-scalar mapping key' unless keys.all? { |k| k.is_a?(Psych::Nodes::Scalar) }
    names = keys.map(&:value)
    raise 'duplicate YAML key' unless names.uniq.length == names.length
  end
  node.children&.each { |child| check.call(child) }
end
check.call(document)
STDOUT.write(JSON.generate(Psych.safe_load(document.to_yaml, aliases: false)))
"""


def workflow_steps(path):
    try:
        result = subprocess.run(
            ["ruby", "-e", PARSE_YAML], input=path.read_bytes(),
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True,
        )
        workflow = json.loads(result.stdout)
        job = workflow["jobs"]["mobile-test"]
        selected = [step for step in job["steps"]
                    if isinstance(step, dict) and step.get("name") in QUALITY_STEPS]
        if [step["name"] for step in selected] != list(QUALITY_STEPS):
            raise ValueError("missing, duplicate, or reordered reviewed QA steps")
        for step, expected in zip(selected, STEP_SHA256):
            canonical = json.dumps(step, sort_keys=True, separators=(",", ":"))
            if hashlib.sha256(canonical.encode()).hexdigest() != expected:
                raise ValueError(f"modified reviewed QA step: {step['name']}")
        return [step["run"] for step in selected]
    except (subprocess.CalledProcessError, KeyError, TypeError, json.JSONDecodeError) as error:
        raise ValueError("invalid reviewed mobile QA workflow") from error


def run_quality(workflow, project):
    for name, script in zip(QUALITY_STEPS, workflow_steps(workflow)):
        print(f"Running reviewed CI step: {name}", flush=True)
        subprocess.run(["bash", "-eo", "pipefail", "-c", script],
                       cwd=project, check=True)


def hashes(source):
    text = source.read_text(encoding="utf-8")
    if f"releaseTag = '{RELEASE}'" not in text:
        raise ValueError("unexpected sqlite3 release")
    matches = re.findall(r"'([^']+)': '([0-9a-f]{64})'", text)
    result = dict(matches)
    if len(matches) != len(result) or any(name not in result for name in ASSETS):
        raise ValueError("incomplete or ambiguous upstream SQLite hashes")
    return {name: result[name] for name in ASSETS}


def verify(path, expected):
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != expected:
        raise ValueError(f"SQLite checksum mismatch: {path.name}")


def fetch(source, target):
    expected = hashes(source)
    target.mkdir(parents=True, exist_ok=True)
    for name, digest in expected.items():
        path = target / name
        url = f"https://github.com/simolus3/sqlite3.dart/releases/download/{RELEASE}/{name}"
        with urllib.request.urlopen(url, timeout=120) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError(f"SQLite checksum mismatch: {name}")
        path.write_bytes(data)


def seed(source, assets, project):
    for name, digest in hashes(source).items():
        src = assets / name
        verify(src, digest)
        destination = (
            project / ".dart_tool/hooks_runner/shared/sqlite3"
            / f"download-{digest[:8]}" / "libsqlite3.so"
        )
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, destination)
        verify(destination, digest)
        print(f"SQLite dependency seeded and SHA-256 verified: {name} {digest}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("fetch", "seed", "quality"))
    parser.add_argument("--hashes", type=Path)
    parser.add_argument("--assets", type=Path)
    parser.add_argument("--project", type=Path)
    parser.add_argument("--workflow", type=Path)
    args = parser.parse_args()
    if args.mode == "quality":
        if args.workflow is None or args.project is None:
            parser.error("quality requires --workflow and --project")
        run_quality(args.workflow, args.project)
        return
    if args.hashes is None or args.assets is None:
        parser.error("fetch and seed require --hashes and --assets")
    if args.mode == "fetch":
        fetch(args.hashes, args.assets)
    else:
        if args.project is None:
            parser.error("seed requires --project")
        seed(args.hashes, args.assets, args.project)


if __name__ == "__main__":
    main()
