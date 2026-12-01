#!/usr/bin/python3
"""Handle Flutter's Gradle wrapper archive; delegate all other tar operations."""
import os
from pathlib import PurePosixPath
import sys
import tarfile

args = sys.argv[1:]
if (len(args) == 4 and args[0] == "-xzf" and args[2] == "-C"
        and PurePosixPath(args[1]).name == "gradle-wrapper.tgz"):
    expected = {
        "gradle": "dir",
        "gradle/wrapper": "dir",
        "gradle/wrapper/gradle-wrapper.properties": "file",
        "gradle/wrapper/gradle-wrapper.jar": "file",
        "gradlew": "file",
        "gradlew.bat": "file",
        "NOTICE": "file",
    }
    with tarfile.open(args[1], "r:gz") as archive:
        members = archive.getmembers()
        actual = {
            member.name.rstrip("/"): "dir" if member.isdir() else "file"
            for member in members if member.isdir() or member.isfile()
        }
        if len(actual) != len(members) or actual != expected:
            raise ValueError("unexpected Flutter Gradle wrapper archive contents")
        archive.extractall(args[3], members=members, filter="data")
else:
    os.execv("/usr/bin/tar", ["/usr/bin/tar", *args])
