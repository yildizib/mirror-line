#!/usr/bin/env python3
"""Generate the exact approved mobile acceptance manifest from Stitch Markdown."""

import json
from pathlib import Path
import re
import sys


ID = re.compile(r"^[A-Z]+\d+$")


def parse(markdown):
    manifest = {}
    for line in Path(markdown).read_text().splitlines():
        cells = [cell.strip() for cell in line.split("|")[1:-1]]
        if not cells or not ID.fullmatch(cells[0]):
            continue
        # Four-column screen tables carry variants in their last cell. The
        # shared X01–X08 table intentionally has only ID/name/variants;
        # settings tables with three columns have the implicit default state.
        variants = cells[-1] if len(cells) >= 4 or cells[0].startswith("X") else "default"
        manifest[cells[0]] = [value.strip() for value in variants.split(",")]
    if len(manifest) != 96 or sum(map(len, manifest.values())) != 252:
        raise ValueError(
            f"Unexpected approved manifest: {len(manifest)} IDs, "
            f"{sum(map(len, manifest.values()))} states"
        )
    return manifest


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: generate_acceptance_manifest.py <markdown> <output>")
    destination = Path(sys.argv[2])
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(parse(sys.argv[1]), indent=2) + "\n")
