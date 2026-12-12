"""Shared Android dry-run version validation."""

import re
import sys


def valid_release_version(value):
    match = re.fullmatch(
        r"v?(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"
        r"(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+[0-9]+)?",
        value,
    )
    if not match:
        return False
    prerelease = match.group(1)
    return not prerelease or all(
        not (part.isdigit() and len(part) > 1 and part.startswith("0"))
        for part in prerelease.split(".")
    )


if __name__ == "__main__":
    sys.exit(0 if len(sys.argv) == 2 and valid_release_version(sys.argv[1]) else 1)
