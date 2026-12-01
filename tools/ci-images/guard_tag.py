"""Fail closed unless GHCR explicitly says a semantic version tag is absent."""

import base64
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

from references import VERSION


def ensure_absent(image, version):
    if not re.fullmatch(r"ghcr\.io/[a-z0-9_.-]+/[a-z0-9_.-]+", image):
        raise ValueError("expected GHCR image")
    if not re.fullmatch(VERSION, version):
        raise ValueError("version must be vMAJOR.MINOR.PATCH")
    repository = image.removeprefix("ghcr.io/")
    auth = base64.b64encode(
        f"{os.environ['GHCR_USER']}:{os.environ['GHCR_TOKEN']}".encode()
    ).decode()
    query = urllib.parse.urlencode({
        "service": "ghcr.io", "scope": f"repository:{repository}:pull,push",
    })
    request = urllib.request.Request(
        f"https://ghcr.io/token?{query}", headers={"Authorization": f"Basic {auth}"}
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        token = json.load(response)["token"]
    if not isinstance(token, str) or not token:
        raise ValueError("GHCR returned an empty bearer token")
    request = urllib.request.Request(
        f"https://ghcr.io/v2/{repository}/manifests/{version}",
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.oci.image.index.v1+json, "
                      "application/vnd.docker.distribution.manifest.list.v2+json, "
                      "application/vnd.oci.image.manifest.v1+json, "
                      "application/vnd.docker.distribution.manifest.v2+json",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=30):
            pass
    except urllib.error.HTTPError as error:
        if error.code == 404:
            try:
                body = json.load(error)
                errors = body["errors"]
                if (isinstance(errors, list) and errors and
                        all(isinstance(item, dict) and
                            item.get("code") in ("MANIFEST_UNKNOWN", "NAME_UNKNOWN")
                            for item in errors)):
                    return
            except (ValueError, KeyError, TypeError):
                pass
        raise
    raise ValueError(f"refusing to overwrite existing tag: {image}:{version}")


if __name__ == "__main__":
    ensure_absent(*sys.argv[1:])
