"""Publish only explicitly selected source-free CI environments."""

import os
from pathlib import Path
import re
import subprocess

from guard_tag import ensure_absent
from references import VERSION


def run(*command):
    subprocess.run(command, check=True)


def main():
    selection = os.environ["SELECTION"]
    version = os.environ["VERSION"]
    if selection not in ("server", "mobile", "both"):
        raise ValueError("expected server, mobile or both")
    if not re.fullmatch(VERSION, version):
        raise ValueError("expected vMAJOR.MINOR.PATCH")
    kinds = ("server", "mobile") if selection == "both" else (selection,)
    images = {kind: f"ghcr.io/yildizib/mirror-line-ci-{kind}" for kind in kinds}
    for image in images.values():
        ensure_absent(image, version)
    results = Path(os.environ["RUNNER_TEMP"]) / "ci-image-results"
    results.mkdir()
    for kind, image in images.items():
        reference = f"{image}:{version}"
        context = Path(os.environ["RUNNER_TEMP"]) / f"ci-context-{kind}"
        run("python3", "tools/ci-images/prepare_context.py", kind, str(context))
        run("docker", "build", "--platform", "linux/amd64", "-f",
            str(context / f"tools/ci-images/Dockerfile.{kind}"), "-t",
            reference, str(context))
        ensure_absent(image, version)
        run("docker", "push", reference)
        digest = subprocess.check_output(
            ["docker", "buildx", "imagetools", "inspect", reference,
             "--format", "{{.Manifest.Digest}}"], text=True,
        ).strip()
        if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
            raise ValueError("registry returned invalid digest")
        result = f"{reference}@{digest}"
        (results / f"{kind}.txt").write_text(result + "\n")
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(f"`{result}`\n\n")


if __name__ == "__main__":
    main()
