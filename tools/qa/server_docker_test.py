import os
import contextlib
import io
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent))
import server_docker


class DockerBoundaryTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.path = Path("tools/qa/.server-docker-test.sock")
        cls.sock = socket.socket(socket.AF_UNIX)
        cls.sock.bind(str(cls.path))
        cls.endpoint = "unix://" + str(cls.path.absolute())

    @classmethod
    def tearDownClass(cls):
        cls.sock.close()
        cls.path.unlink()

    def metadata(self, *args, **kwargs):
        self.assertEqual(args[0][:2], ["docker", "context"])
        self.assertNotIn("DOCKER_HOST", kwargs["env"])
        self.assertNotIn("DOCKER_CONTEXT", kwargs["env"])
        value = "colima" if args[0][2] == "show" else self.endpoint
        return subprocess.CompletedProcess(args[0], 0, value)

    def test_context_is_resolved_and_pinned(self):
        with mock.patch.object(server_docker.subprocess, "run", side_effect=self.metadata):
            env = server_docker.bind({"DOCKER_HOST": self.endpoint})
        self.assertEqual(env["DOCKER_HOST"], self.endpoint)
        self.assertNotIn("DOCKER_CONTEXT", env)
        self.assertEqual(env["TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE"], "/var/run/docker.sock")
        self.assertEqual(env["TESTCONTAINERS_DOCKER_CLIENT_STRATEGY"], server_docker.STRATEGY)

    def test_explicit_context_is_pinned(self):
        with mock.patch.object(server_docker.subprocess, "run", side_effect=self.metadata):
            env = server_docker.bind({"DOCKER_CONTEXT": "desktop-linux"})
        self.assertNotIn("DOCKER_CONTEXT", env)
        self.assertEqual(env["DOCKER_HOST"], self.endpoint)

    def test_remote_host_rejected_without_connection(self):
        for endpoint in ("tcp://192.0.2.1:2375", "ssh://remote", "unix:relative"):
            with self.subTest(endpoint=endpoint), mock.patch.object(
                server_docker.subprocess, "run", side_effect=self.metadata
            ):
                with self.assertRaises(ValueError):
                    server_docker.bind({"DOCKER_HOST": endpoint})

    def test_remote_context_rejected_even_with_local_host(self):
        def remote(*args, **kwargs):
            return subprocess.CompletedProcess(args[0], 0, "ssh://remote")
        with mock.patch.object(server_docker.subprocess, "run", side_effect=remote):
            with self.assertRaises(ValueError):
                server_docker.bind({"DOCKER_CONTEXT": "remote", "DOCKER_HOST": self.endpoint})

    def test_two_local_endpoints_conflict(self):
        other = self.path.with_name(self.path.name + ".other")
        with socket.socket(socket.AF_UNIX) as sock:
            sock.bind(str(other))
            try:
                with mock.patch.object(server_docker.subprocess, "run", side_effect=self.metadata):
                    with self.assertRaisesRegex(ValueError, "conflicts"):
                        server_docker.bind({"DOCKER_HOST": "unix://" + str(other.absolute())})
            finally:
                other.unlink()

    def test_cli_emits_quoted_exports_and_unsets_context(self):
        output = io.StringIO()
        with mock.patch.object(server_docker, "bind", return_value={
            "DOCKER_HOST": self.endpoint,
            "TESTCONTAINERS_DOCKER_CLIENT_STRATEGY": server_docker.STRATEGY,
        }), contextlib.redirect_stdout(output):
            self.assertEqual(server_docker.main(), 0)
        self.assertIn("export DOCKER_HOST=", output.getvalue())
        self.assertIn("unset DOCKER_CONTEXT", output.getvalue())

    def test_cli_metadata_failure_is_closed(self):
        output = io.StringIO()
        with mock.patch.object(server_docker, "bind", side_effect=ValueError("invalid")), \
             contextlib.redirect_stderr(output):
            self.assertEqual(server_docker.main(), 1)
        self.assertIn("Docker local boundary", output.getvalue())

    def test_testcontainers_overrides_rejected_before_docker(self):
        for key, value in (("TESTCONTAINERS_HOST_OVERRIDE", "remote"),
                           ("TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE", "/other"),
                           ("TESTCONTAINERS_DOCKER_CLIENT_STRATEGY", "other"),
                           ("DOCKER_TLS_VERIFY", "1"),
                           ("JAVA_TOOL_OPTIONS", "-Ddocker.host=tcp://remote:2375")):
            with self.subTest(key=key), mock.patch.object(server_docker.subprocess, "run") as run:
                with self.assertRaises(ValueError):
                    server_docker.bind({key: value})
                run.assert_not_called()

    def test_invalid_unix_urls_and_regular_file_rejected(self):
        for endpoint in ("unix://host/path", "unix:///%2fsock", "unix://" + str(Path(__file__).absolute()),
                         "unix:relative", "tcp://127.0.0.1:2375"):
            with self.subTest(endpoint=endpoint):
                with self.assertRaises(ValueError):
                    server_docker.local_endpoint(endpoint)

    def test_all_entrypoints_reject_remote_before_docker_work(self):
        head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
        with tempfile.TemporaryDirectory(dir="tools/qa", prefix=".boundary-test-") as directory:
            directory = Path(directory).absolute()
            calls = directory / "unexpected"
            docker = directory / "docker"
            docker.write_text(
                "#!/bin/sh\ncase \"$1 $2\" in\n"
                "'context show') echo remote;;\n"
                "'context inspect') echo 'tcp://192.0.2.1:2375';;\n"
                f"*) echo unexpected >> '{calls}'; exit 99;;\nesac\n"
            )
            docker.chmod(0o755)
            java = directory / "java"
            java.write_text("#!/bin/sh\necho 'openjdk version \"21.0.1\"' >&2\n")
            java.chmod(0o755)
            env = os.environ.copy()
            for key in ("DOCKER_HOST", "DOCKER_CONTEXT", "DOCKER_TLS_VERIFY",
                        "DOCKER_CERT_PATH", "TESTCONTAINERS_HOST_OVERRIDE",
                        "TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE",
                        "TESTCONTAINERS_DOCKER_CLIENT_STRATEGY"):
                env.pop(key, None)
            env.update({"PATH": str(directory) + os.pathsep + env["PATH"],
                        "QA_CANDIDATE": head, "QA_BASE": head, "QA_MERGE_BASE": head,
                        "QA_EVIDENCE": str(directory)})
            for command in (["bash", "tools/qa/server.sh", "server-build"],
                            ["bash", "tools/qa/server.sh", "infrastructure"],
                            ["bash", "tools/qa/server.sh", "server-container"],
                            ["bash", "tools/qa/server_infrastructure.sh"],
                            ["bash", "tools/qa/server_container.sh"]):
                with self.subTest(command=command):
                    result = subprocess.run(command, env=env, capture_output=True, timeout=20)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertFalse(calls.exists(), "Docker work started before boundary rejection")


if __name__ == "__main__":
    unittest.main()
