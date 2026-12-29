# MirrorLine V1 quality profile

Source: V1 decision record 001–201, in particular decisions 190–199.

| Check | Requirement | Status |
| --- | --- | --- |
| Kotlin lint and analysis | Gradle ktlint and Detekt | `./gradlew ktlintCheck detekt` |
| Architecture | Server ArchUnit and KMP static boundary checks; violations fail the build | Server rule runs with `:apps:server:test`; shared KMP code compiles through the Android build. Add dependency rules with the first core feature modules |
| Tests | Unit, integration, architecture, selected Cucumber-JVM BDD, critical E2E, and physical-device tests where applicable | `:apps:server:test` runs the bootstrap smoke and architecture checks; product scenarios are pending the relevant features |
| Coverage | JVM Kover: domain 95%, application 90%, security/crypto integration 95%, infrastructure 80%, presentation 80%, overall 80%; exclude generated code | `tools/qa/verify` runs server, account-core and shared pairing-core checks with separate XML reports. These reports do not measure UI or native targets. Client coverage is report-only for now; see [Client coverage exception](#client-coverage-exception-ui-restore). |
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

## Minimum coverage

User decision, 2026-12-16: where no coverage threshold exists, the minimum is
80% of lines. This covers the server, the shared modules, the mobile client and
the Android host. The layer targets in the table above stay and apply to the
client too: domain 95%, application 90%, security and crypto integration 95%,
infrastructure 80%. Presentation rises from 70% to 80%, by user decision on
2026-12-16.

- New and changed code: at least 80% of executable production lines from now
  on. Where no tool measures a target, list the lines with the test that runs
  each one, and state that the figure is a hand count.
- Whole module: the client and the Android host reach 80% before UI-07
  acceptance. Until then the measured share must not fall.
- A percentage does not replace tests of security, failure paths and data
  preservation. Do not add trivial tests or exclude code to reach the number.

## Client coverage exception (UI-RESTORE)
This is a temporary exception for UI-RESTORE. No existing threshold changes.
- Scope: client coverage is reported only. `tools/qa/verify` writes
  `client-coverage.xml` for `apps/client` and sets no minimum for it.
- Measured baseline, on the commit that adds this section: lines 80 of 1225
  (6.5%), branches 45 of 757 (5.9%), methods 32 of 305, classes 22 of 167.
- Measured code: the JVM desktop target only, with the 35 desktop tests as the
  only execution source. Android and iOS targets are not measured, and neither
  are Android instrumented tests or Compose rendering.
- Exclusions beyond generated code: `io.github.yildizib.mirrorline.client.designsystem.*`
  (visual components and theme, which have no business rules), `@Composable`
  functions (screen rendering, which only UI tests exercise), and
  `*ComposableSingletons*` (compiler-generated wrappers). The generated Compose
  resource accessors under `io.github.yildizib.mirrorline.client.resources.*`
  are excluded as generated code.
- The 80% minimum for the whole client applies from UI-07 at the latest. The
  exception then ends. Measurement of Android and Compose code is still to be
  set up.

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

## Model decisions

Repository `yildizib/mirror-line`, work `UI-RESTORE`. Basic Memory project
`main`, folder `Projects/yildizib/mirror-line`, note `model-secimi.md`.
The user's 2026-12-16 delegation authorizes the proposed Pi execution PO
profile and no more than two simultaneous specialists. The active Pi model
and effort were verified before the same PO confirmed execution ownership.
OpenCode specialist profiles retain the 2026-12-12 approval.

| Stage / role | Client | Model | Effort |
| --- | --- | --- | --- |
| Initial planning and execution PO | Pi | `openai-codex/gpt-6.2-sol` | medium |
| Architect | OpenCode | `openai/gpt-6.2-sol` | medium |
| Developer, Reviewer, Tester, QA | OpenCode | `openai/gpt-6.1-terra` | low |

No specialist model migration to Pi is assumed. Provider cost is unverified.

### UI-RESTORE delegated execution

User instruction, 2026-12-16; it replaces the table above for this work. The
main agent is Product Owner, with at most four simultaneous subagents, of
which at most two are QA.

| Role | Model | Effort |
| --- | --- | --- |
| Architect, Reviewer | `claude-agent/sonnet` | medium |
| Developer, Tester, QA | `claude-agent/haiku` | medium |

## Shared tools

UI-RESTORE/UI-01.2a Developer preparation was reported on 2026-12-16 for
`/Users/yildizib/Projects/Personal/mirror-line` at `73d5120`. Local data
exclusions, Serena, Context Mode, RTK measurements, Beads, Basic Memory
and the offline ccusage command were verified by the Developer. See the
[dated report and fallbacks](refactor/shared-tools-preparation.md). This is
root/session preparation evidence, not a candidate test. Recheck changed
session or worktree paths before use.

## Accepted exception: fake FCM source

`tools/qa/fake-fcm/FakeFcm.java` is one test-only file of about 745 lines in one class with nested types, above the 300-line class limit. The method `simulated` takes seven parameters, above the five-parameter limit. The JDK source launcher runs one file, and the fake's design requires that single file. Reconsider this exception if the file grows further or a second file becomes necessary.
