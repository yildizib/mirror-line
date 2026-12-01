"""Tests for source-free contexts and immutable image references."""

import importlib.util
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError

HERE = Path(__file__).resolve().parent


def load(name):
    spec = importlib.util.spec_from_file_location(name, HERE / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


context = load("prepare_context")
references = load("references")
sys.path.insert(0, str(HERE))
guard = load("guard_tag")


class SharedPolicyTest(unittest.TestCase):
    def test_exact_reference_and_validation(self):
        entry = {
            "image": "ghcr.io/yildizib/mirror-line-ci-server",
            "version": "v1.2.3",
            "digest": "sha256:" + "a" * 64,
        }
        self.assertEqual(
            references.reference(entry, "server"),
            f"{entry['image']}:v1.2.3@{entry['digest']}",
        )
        for key, bad in (
            ("image", "ghcr.io/other/mirror-line-ci-server"),
            ("version", "v01.2.3"),
            ("digest", None),
            ("digest", "sha256:" + "A" * 64),
        ):
            with self.subTest(key=key, bad=bad):
                with self.assertRaises(ValueError):
                    references.reference({**entry, key: bad}, "server")

    def test_context_contains_only_allowlisted_files_and_rejects_reuse(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "root"
            for kind in context.INPUTS:
                expected = {
                    *context.COMMON, *context.INPUTS[kind],
                    f"tools/ci-images/Dockerfile.{kind}",
                }
                for name in expected:
                    path = root / name
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text("metadata")
                source = root / "apps/server/src/secret.java"
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_text("source")
                output = Path(directory) / kind
                context.prepare(root, kind, output)
                actual = {
                    str(path.relative_to(output))
                    for path in output.rglob("*") if path.is_file()
                }
                self.assertEqual(actual, expected)
                with self.assertRaises(ValueError):
                    context.prepare(root, kind, output)

    def test_context_rejects_symlinked_inputs(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "root"
            for name in (*context.COMMON, *context.INPUTS["server"],
                         "tools/ci-images/Dockerfile.server"):
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("metadata")
            file = root / context.COMMON[0]
            file.unlink()
            file.symlink_to(root / context.COMMON[1])
            with self.assertRaises(ValueError):
                context.prepare(root, "server", Path(directory) / "out")

    def test_guard_only_accepts_authenticated_absence(self):
        image = "ghcr.io/yildizib/mirror-line-ci-server"
        class Response:
            def __init__(self, value):
                self.value = value

            def __enter__(self):
                return io.BytesIO(json.dumps({"token": self.value}).encode())

            def __exit__(self, *args):
                pass

        def error(code, body):
            return HTTPError("https://ghcr.io", code, "failure", {},
                             io.BytesIO(body))

        with patch.dict("os.environ", GHCR_USER="user", GHCR_TOKEN="secret"):
            for status, body, allowed in (
                (404, b'{"errors":[{"code":"MANIFEST_UNKNOWN"}]}', True),
                (404, b'{"errors":[{"code":"NAME_UNKNOWN"}]}', True),
                (404, b'{"errors":[{"code":"DENIED"}]}', False),
                (404, b'{"errors":[{"code":"MANIFEST_UNKNOWN"},{"code":"DENIED"}]}', False),
                (404, b'not json', False),
                (401, b'{"errors":[{"code":"UNAUTHORIZED"}]}', False),
                (403, b'{"errors":[{"code":"DENIED"}]}', False),
                (500, b'{}', False),
            ):
                with self.subTest(status=status, body=body):
                    with patch.object(guard.urllib.request, "urlopen",
                                      side_effect=[Response("opaque-token"), error(status, body)]) as request:
                        if allowed:
                            guard.ensure_absent(image, "v1.2.3")
                        else:
                            with self.assertRaises((ValueError, HTTPError)):
                                guard.ensure_absent(image, "v1.2.3")
                        self.assertEqual(
                            request.call_args_list[1].args[0].get_header("Authorization"),
                            "Bearer opaque-token",
                        )
            with patch.object(guard.urllib.request, "urlopen",
                              side_effect=[Response("opaque-token"), Response("")]):
                with self.assertRaises(ValueError):
                    guard.ensure_absent(image, "v1.2.3")
            with patch.object(guard.urllib.request, "urlopen",
                              return_value=Response("")):
                with self.assertRaises(ValueError):
                    guard.ensure_absent(image, "v1.2.3")


if __name__ == "__main__":
    unittest.main()
