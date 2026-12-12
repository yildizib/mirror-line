import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path.cwd()
SCRIPT = ROOT / "tools/qa/server_gradle.sh"


class GradleIsolationTest(unittest.TestCase):
    def test_isolated_home_and_existing_gradle_cache_reach_jvm(self):
        with tempfile.TemporaryDirectory(dir="tools/qa", prefix=".gradle-home-test-") as tmp:
            root = Path(tmp).absolute()
            fake_home = root / "host home"
            fake_home.mkdir()
            (fake_home / ".testcontainers.properties").write_text(
                "tc.host=tcp\\://192.0.2.1\\:2375\n"
            )
            evidence = root / "evidence with spaces"
            evidence.mkdir()
            (root / "Probe.java").write_text(
                "import java.nio.file.*; import java.util.*;\n"
                "class Probe { public static void main(String[] args) throws Exception {\n"
                "Properties p = new Properties();\n"
                "Path f = Path.of(System.getProperty(\"user.home\"), \".testcontainers.properties\");\n"
                "if (Files.exists(f)) try (var in = Files.newInputStream(f)) { p.load(in); }\n"
                "System.out.println(p.getProperty(\"tc.host\", \"absent\"));\n"
                "} }\n"
            )
            gradle = root / "gradlew"
            gradle.write_text(
                "#!/bin/sh\n"
                "printf '%s\\n' \"$GRADLE_USER_HOME\" > gradle-cache.txt\n"
                "printf '%s\\n' \"$@\" > arguments.txt\n"
                "java -XshowSettings:properties -version 2> java-properties.txt\n"
                "java Probe.java > probe.txt\n"
            )
            gradle.chmod(0o755)
            env = os.environ.copy()
            env.update({"HOME": str(fake_home), "QA_EVIDENCE": str(evidence),
                        "GRADLE_USER_HOME": str(root / "existing-gradle-cache")})
            baseline = subprocess.check_output(
                ["java", "-Duser.home=" + str(fake_home), "Probe.java"],
                cwd=root, env=env, text=True, timeout=30,
            )
            self.assertEqual(baseline.strip(), "tcp://192.0.2.1:2375")
            subprocess.run(["bash", str(SCRIPT)], cwd=root, env=env, check=True, timeout=30)
            java_homes = list(evidence.glob("testcontainers-home.*"))
            self.assertEqual(len(java_homes), 1)
            java_home = java_homes[0]
            self.assertFalse((java_home / ".testcontainers.properties").exists())
            properties = (root / "java-properties.txt").read_text()
            self.assertIn("user.home = " + str(java_home), properties)
            self.assertNotIn("user.home = " + str(fake_home), properties)
            self.assertEqual((root / "probe.txt").read_text().strip(), "absent")
            self.assertEqual((root / "gradle-cache.txt").read_text().strip(),
                             str(root / "existing-gradle-cache"))
            self.assertIn("-Duser.home=" + str(java_home), (root / "arguments.txt").read_text())
            init = (java_home / "test-home.init.gradle").read_text()
            self.assertIn("org.gradle.api.tasks.testing.Test", init)
            self.assertIn("systemProperty 'user.home'", init)
            self.assertIn("QA_TESTCONTAINERS_HOME", init)


if __name__ == "__main__":
    unittest.main()
