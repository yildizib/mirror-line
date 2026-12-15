# MirrorLine V1 quality profile

Source: V1 decision record 001–201, in particular decisions 190–199.

| Check | Requirement | Status |
| --- | --- | --- |
| Kotlin lint and analysis | Gradle ktlint and Detekt | Gradle wiring pending in #296 |
| Architecture | Server ArchUnit and KMP static boundary checks; violations fail the build | Wiring pending |
| Tests | Unit, integration, architecture, selected Cucumber-JVM BDD, critical E2E, and physical-device tests where applicable | Commands pending the relevant modules |
| Coverage | JVM Kover: domain 95%, application 90%, security/crypto integration 95%, infrastructure 80%, presentation 70%, overall 80%; exclude generated code | Measurement wiring pending |
| Builds | Build the affected targets and record toolchain and artifact evidence | Commands pending bootstrap |

Gherkin and step definitions use English; steps delegate to actual behavior.
Critical behavior needs tests regardless of percentage. JVM, simulator, and
fixture results do not provide physical-device or production acceptance.

Decision 195 defaults: 40 lines per function, 300 per class, five function
parameters, seven constructor parameters, nesting depth three, cyclomatic
complexity ten, cognitive complexity fifteen, and 120 characters per line.
Document justified DTO, data class, Compose, and test exceptions.

## Local acceptance

Record the candidate SHA, base SHA, applicable checks, environment, commands,
results, and evidence. Review, test, assess quality, and accept the same
candidate before push or PR. With one agent, report review and verification
as self-performed. Revalidate if the candidate or target base changes.
Do not add GitHub Actions or bypass missing mandatory checks.

For the documentation-only baseline, check relative Markdown links, phase and
task IDs, `git diff --check`, and the exact candidate tree. Executable coverage
and application builds are inapplicable to this baseline. This does not
validate a future KMP or server application candidate.
