# MirrorLine V1 quality profile

Source: V1 decision record 001–201, in particular decisions 190–199.

| Check | Requirement | Status |
| --- | --- | --- |
| Kotlin lint and analysis | Gradle ktlint and Detekt | `./gradlew ktlintCheck detekt` |
| Architecture | Server ArchUnit and KMP static boundary checks; violations fail the build | Server rule runs with `:apps:server:test`; shared KMP code compiles through the Android build. Add dependency rules with the first core feature modules |
| Tests | Unit, integration, architecture, selected Cucumber-JVM BDD, critical E2E, and physical-device tests where applicable | `:apps:server:test` runs the bootstrap smoke and architecture checks; product scenarios are pending the relevant features |
| Coverage | JVM Kover: domain 95%, application 90%, security/crypto integration 95%, infrastructure 80%, presentation 70%, overall 80%; exclude generated code | `tools/qa/verify` runs server, account-core and shared pairing-core checks with separate XML reports. These reports do not measure UI or native targets. |
| Builds | Build the active Android client and server and record toolchain and artifact evidence | `:apps:android:assembleDebug :apps:server:bootJar` |

Gherkin and step definitions use English; steps delegate to actual behavior.
Critical behavior needs tests regardless of percentage. JVM, simulator, and
fixture results do not provide physical-device or production acceptance.
Use emulator and isolated integration evidence for local feature
acceptance. Complete locally reproducible security, performance,
operations and release-rehearsal checks before starting the
[final external validation group](tasks.md#final-external-validation).
For Android push, test the provider boundary with fake FCM and the client
wake path with the isolated TLS fixture.
Record physical-device, live-provider and VPS evidence separately; local
acceptance cannot satisfy those release requirements.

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

Run from a clean detached checkout of the candidate:

```sh
tools/qa/verify --candidate <full-sha> --base <full-sha> --evidence <new-directory-outside-checkout>
```

The gate records commands and exit codes for the bootstrap checks. Record any
unmeasured changed executable lines and their reason separately. A feature
with additional applicable checks requires corresponding evidence before
acceptance.

The current Android-first scope defers iPhone, iPad, iOS simulator, and
macOS/Desktop build and device verification. Existing targets remain dormant
while the Android and server slices advance.
