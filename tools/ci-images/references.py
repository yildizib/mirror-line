"""Print reviewed, versioned image references for GitHub job outputs."""

import json
from pathlib import Path
import re

VERSION = r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"


def reference(entry, kind=None):
    if not re.fullmatch(VERSION, entry["version"]):
        raise ValueError("image version must be vMAJOR.MINOR.PATCH")
    if not re.fullmatch(r"ghcr\.io/[a-z0-9_.-]+/[a-z0-9_.-]+", entry["image"]):
        raise ValueError("expected an explicit GHCR image")
    if kind is not None and entry["image"] != f"ghcr.io/yildizib/mirror-line-ci-{kind}":
        raise ValueError(f"unexpected image for {kind}")
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", entry.get("digest") or ""):
        raise ValueError(
            "CI image is not published/pinned: manually publish CI environments, "
            "then record its real digest in .github/ci-images.json"
        )
    return f"{entry['image']}:{entry['version']}@{entry['digest']}"


if __name__ == "__main__":
    config = json.loads(Path(".github/ci-images.json").read_text())
    for kind in ("server", "mobile"):
        print(f"{kind}={reference(config[kind], kind)}")
