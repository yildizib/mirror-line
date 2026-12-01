"""Create an empty, explicitly allowlisted dependency-only Docker context."""

import argparse
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[2]
COMMON = (
    "apps/server/gradlew",
    "apps/server/gradle/wrapper/gradle-wrapper.jar",
    "tools/ci-images/resolve-dependencies.gradle",
)
INPUTS = {
    "server": (
        "apps/server/build.gradle.kts",
        "apps/server/settings.gradle.kts",
        "apps/server/gradle.properties",
        "apps/server/gradle/wrapper/gradle-wrapper.properties",
    ),
    "mobile": (
        "apps/mobile/pubspec.yaml",
        "apps/mobile/android/build.gradle.kts",
        "apps/mobile/android/settings.gradle.kts",
        "apps/mobile/android/gradle.properties",
        "apps/mobile/android/gradle/wrapper/gradle-wrapper.properties",
        "apps/mobile/android/app/build.gradle.kts",
        "tools/ci-images/mobile_sqlite_assets.py",
        "tools/ci-images/mobile_prepare_pubspec.rb",
        "tools/ci-images/mobile_tar.py",
    ),
}


def prepare(root, kind, destination):
    paths = (*COMMON, *INPUTS[kind], f"tools/ci-images/Dockerfile.{kind}")
    # Refuse reuse: a stale source tree must never become part of an image layer.
    if destination.exists():
        raise ValueError("context must not already exist")
    for name in paths:
        source = root / name
        if source.is_symlink() or not source.is_file():
            raise ValueError(f"missing or symlinked input: {name}")
        if source.resolve() != root.resolve() / name:
            raise ValueError(f"symlinked parent of input: {name}")
    destination.mkdir(parents=True)
    for name in paths:
        target = destination / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(root / name, target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=INPUTS)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    prepare(ROOT, args.kind, args.destination)
