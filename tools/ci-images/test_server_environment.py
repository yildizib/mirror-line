"""Guard the source-free server environment's narrow build contract."""

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


class ServerEnvironmentTest(unittest.TestCase):
    def test_server_image_copies_only_explicit_metadata(self):
        dockerfile = (ROOT / "tools/ci-images/Dockerfile.server").read_text()
        copies = [
            line.strip()
            for line in dockerfile.splitlines()
            if line.strip().startswith("COPY ")
        ]
        self.assertEqual(
            copies,
            [
                "COPY apps/server/build.gradle.kts apps/server/settings.gradle.kts "
                "apps/server/gradle.properties apps/server/gradlew ./",
                "COPY apps/server/gradle/wrapper/gradle-wrapper.jar "
                "apps/server/gradle/wrapper/gradle-wrapper.properties gradle/wrapper/",
                "COPY tools/ci-images/resolve-dependencies.gradle "
                "/opt/resolve-dependencies.gradle",
                "COPY --from=dependencies /opt/gradle-home/caches/modules-2 "
                "/opt/gradle-home/caches/modules-2",
                "COPY --from=dependencies /opt/gradle-home/wrapper "
                "/opt/gradle-home/wrapper",
            ],
        )

    def test_server_image_only_runs_dependency_resolution(self):
        dockerfile = (ROOT / "tools/ci-images/Dockerfile.server").read_text()
        instructions = dockerfile.replace("\\\n", " ").splitlines()
        gradle_commands = [line.strip() for line in instructions if "./gradlew" in line]
        self.assertEqual(len(gradle_commands), 1)
        self.assertRegex(gradle_commands[0], r"\bciResolveDependencies\s*$")
        self.assertNotRegex(gradle_commands[0], r"(?:^|\s)(clean|build|test|check)(?:\s|$)")
        self.assertIn('JAVA_OPTS="-Xmx64m -XX:MaxMetaspaceSize=128m', gradle_commands[0])
        self.assertIn("-Dorg.gradle.jvmargs=-Xmx384m -XX:MaxMetaspaceSize=256m", gradle_commands[0])
        self.assertIn("--no-parallel --max-workers=1", gradle_commands[0])
        self.assertIn("ENV GRADLE_USER_HOME=/opt/gradle-home", dockerfile)

    def test_shared_resolver_has_no_application_task_dependencies(self):
        resolver = (ROOT / "tools/ci-images/resolve-dependencies.gradle").read_text()
        self.assertIn('tasks.register("ciResolveDependencies")', resolver)
        self.assertIn("rootProject.allprojects", resolver)
        self.assertIn("project.buildscript.configurations", resolver)
        self.assertIn("project.configurations", resolver)
        self.assertIn("instanceof ModuleComponentIdentifier", resolver)
        self.assertIn("config.incoming.artifactView", resolver)
        self.assertIn("selectedConfiguration(it.name)", resolver)
        for configuration in (
            "CompileClasspath", "RuntimeClasspath", "ktlint",
            "jacocoAgent", "jacocoAnt", "lintClassPath",
            "coreLibraryDesugaring",
        ):
            self.assertIn(configuration, resolver)
        self.assertNotIn("lenient = true", resolver)
        self.assertNotIn(".resolve()", resolver)
        self.assertNotIn("catch (", resolver)
        self.assertIsNone(re.search(r"\b(dependsOn|finalizedBy)\b", resolver))


if __name__ == "__main__":
    unittest.main()
