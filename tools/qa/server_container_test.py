import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import sys
import unittest
from unittest import mock
sys.path.insert(0, str(Path(__file__).parent))

os.environ.setdefault("QA_EVIDENCE", "/unused")
spec = importlib.util.spec_from_file_location(
    "server_container", Path(__file__).with_name("server_container.py")
)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ContainerHelperTest(unittest.TestCase):
    def test_stopped_container_is_disk_only(self):
        outputs = ["mirrorlineqa-stopped\texited\n", "", "", ""]
        with mock.patch.object(module, "run", side_effect=outputs):
            remaining = module.resources()
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            module.check_remaining(remaining)
        self.assertIn("mirrorlineqa-stopped", stderr.getvalue())

    def test_running_container_is_live(self):
        outputs = ["mirrorlineqa-running\trunning\n", "", "", ""]
        with mock.patch.object(module, "run", side_effect=outputs):
            remaining = module.resources()
        with self.assertRaisesRegex(RuntimeError, "mirrorlineqa-running"):
            module.check_remaining(remaining)

    def test_disk_only_remainders_warn_without_failure(self):
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            module.check_remaining({("image", "mirrorline-recovery-qa-image"),
                                    ("volume", "mirrorlineqa-volume")})
        self.assertIn("WARN", stderr.getvalue())

    def test_container_and_network_remainders_fail(self):
        for kind in ("container", "network"):
            with self.subTest(kind=kind), self.assertRaisesRegex(RuntimeError, "container/network"):
                module.check_remaining({(kind, "mirrorlineqa-active")})

    def test_build_timeout_bounds(self):
        for value in ("0", "299", "3601", "not-a-number"):
            with self.subTest(value=value), mock.patch.dict(os.environ, {"QA_CONTAINER_BUILD_TIMEOUT": value}):
                with self.assertRaises(RuntimeError):
                    module.build_timeout()
        with mock.patch.dict(os.environ, {"QA_CONTAINER_BUILD_TIMEOUT": "2400"}):
            self.assertEqual(module.build_timeout(), 2400)

    def test_progress_does_not_disclose_build_output(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            module.run([sys.executable, "-c",
                        "print('Step 2/9 : secret'); print('Downloading secret')"], progress=True)
        self.assertIn("BUILD step 2/9", out.getvalue())
        self.assertIn("BUILD download activity", out.getvalue())
        self.assertNotIn("secret", out.getvalue())

    def test_real_smoke_sequence_with_synthetic_mail(self):
        base = "http://127.0.0.1:1234"
        mail = "http://127.0.0.1:4321"
        captured = {}

        def request(url, payload=None):
            if url.endswith("/register"):
                captured["email"] = payload["email"]
                return 202, b""
            if url.endswith("/api/v1/messages"):
                return 200, json.dumps({"messages": [
                    {"ID": "a", "To": [{"Address": captured["email"]}]},
                    {"ID": "b", "To": [{"Address": captured["email"]}]},
                ]}).encode()
            if url.startswith(mail + "/api/v1/message/"):
                path = "verify-email" if url.endswith("/a") else "reset-password"
                return 200, json.dumps({"Text": base + "/v1/auth/" + path + "#token"}).encode()
            if url.endswith("/verify-email"):
                return (200, b"verification-form") if payload is None else (204, b"")
            if url.endswith("/reset-password"):
                return (200, b"reset-form") if payload is None else (204, b"")
            if url.endswith("/forgot-password"):
                return 202, b""
            if url.endswith("/login"):
                return 200, b'{"enrollment":{"userId":"synthetic"}}'
            if "/terms?locale=" in url:
                locale = url[-2:]
                title = "Terms and Conditions" if locale == "en" else "Kullanım Koşulları"
                return 200, json.dumps({"version": 1, "locale": locale,
                                        "title": title, "body": "fixture"}).encode()
            return 200, b""

        with mock.patch.object(module, "request", side_effect=request):
            module.smoke(1234, 4321)

    def test_failed_subprocess_does_not_print_secrets(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            with self.assertRaisesRegex(RuntimeError, "output suppressed"):
                module.run([sys.executable, "-c", "import sys; print('secret'); sys.exit(4)"])
        self.assertNotIn("secret", out.getvalue())

    def test_timeout_is_failure(self):
        with self.assertRaisesRegex(RuntimeError, "timed out"):
            module.run([sys.executable, "-c", "import time; time.sleep(10)"], timeout=0.1)

    def test_image_cleanup_failure_is_diagnostic(self):
        with mock.patch.object(module, "main"), \
             mock.patch.object(module, "image_created", True), \
             mock.patch.object(module, "run", side_effect=RuntimeError("cleanup")), \
             mock.patch.object(Path, "unlink"), \
             mock.patch.object(Path, "write_text") as write:
            self.assertEqual(module.cli(), 0)
            write.assert_called_once()

    def test_main_failure_still_removes_created_image(self):
        with mock.patch.object(module, "main", side_effect=RuntimeError("failed")), \
             mock.patch.object(module, "image_created", True), \
             mock.patch.object(module, "run") as run, \
             mock.patch.object(Path, "unlink"), \
             mock.patch.object(Path, "write_text") as write:
            self.assertEqual(module.cli(), 1)
            run.assert_called_once_with(["docker", "image", "rm", module.image], 60)
            write.assert_not_called()


if __name__ == "__main__":
    unittest.main()
