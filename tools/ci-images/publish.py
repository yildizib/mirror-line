"""Build and publish source-free CI environments from this local checkout."""

import argparse
import fcntl
from pathlib import Path
import re
import subprocess
import tempfile

from guard_tag import ensure_absent, published_digest
from references import VERSION

ROOT = Path(__file__).resolve().parents[2]
WORKSPACE = ROOT / ".ci-image-workspace"


def run(*command):
    subprocess.run(command, check=True)


def publish(action, selection, version):
    if selection not in ("server", "mobile", "both"):
        raise ValueError("expected server, mobile or both")
    if action not in ("build", "push"):
        raise ValueError("expected build or push")
    if not re.fullmatch(VERSION, version):
        raise ValueError("expected vMAJOR.MINOR.PATCH")
    kinds = ("server", "mobile") if selection == "both" else (selection,)
    images = {kind: f"ghcr.io/yildizib/mirror-line-ci-{kind}" for kind in kinds}
    WORKSPACE.mkdir(exist_ok=True)
    with (WORKSPACE / "publish.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if action == "build":
            with tempfile.TemporaryDirectory(prefix="ci-context-", dir=WORKSPACE) as temp:
                for kind, image in images.items():
                    reference = f"{image}:{version}"
                    context = Path(temp) / kind
                    run("python3", str(ROOT / "tools/ci-images/prepare_context.py"),
                        kind, str(context))
                    run("docker", "build", "--platform", "linux/amd64", "-f",
                        str(context / f"tools/ci-images/Dockerfile.{kind}"), "-t",
                        reference, str(context))
            return
        results = WORKSPACE / "published" / version
        results.mkdir(parents=True, exist_ok=True)
        for kind in kinds:
            if (results / f"{kind}.txt").exists():
                raise ValueError(f"local publication evidence already exists for {kind}")
        for image in images.values():
            reference = f"{image}:{version}"
            platform = subprocess.check_output(
                ["docker", "image", "inspect", reference, "--format",
                 "{{.Os}}/{{.Architecture}}"], text=True,
            ).strip()
            if platform != "linux/amd64":
                raise ValueError(f"expected local linux/amd64 image: {reference}")
            ensure_absent(image, version)
        for kind, image in images.items():
            reference = f"{image}:{version}"
            ensure_absent(image, version)
            run("docker", "push", reference)
            digest = published_digest(image, version)
            result = f"{reference}@{digest}"
            (results / f"{kind}.txt").write_text(result + "\n")
            print(result, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "push"))
    parser.add_argument("selection", choices=("server", "mobile", "both"))
    parser.add_argument("version", help="new vMAJOR.MINOR.PATCH")
    args = parser.parse_args()
    publish(args.action, args.selection, args.version)


if __name__ == "__main__":
    main()
