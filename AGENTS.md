# MirrorLine engineering workflow

## Issues, branches and review

- Track work in GitHub Issues and repository work records. Create a feature,
  fix, chore, hotfix or release branch; never commit directly to `develop` or
  `main`. Commit subjects start with `#ID:` and an imperative description.
- Use one issue, one branch, multiple task commits and one PR for a multi-task
  feature. Feature and fix PRs target `develop`; release PRs target `main`.
- Preserve unrelated changes and stage only intended files. Do not publish,
  merge, release or change production without applicable user authorization.
- Before push or PR, the same exact candidate must pass independent review,
  testing, the complete local gate, QA and product acceptance, in the order in
  [ADR-0002](docs/architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md).
  A missing or failed check blocks push and PR. The PR head must match the
  accepted candidate; revalidate after candidate or target base changes.
- The user reviews and merges PRs. Do not force-merge to bypass validation.

## Local verification and release

Run `tools/qa/verify` from the repository root with an explicit candidate,
comparison base and evidence directory as documented by that tool. It runs
all eight required controls; individual checks are diagnostic and do not
constitute a complete PASS. Save the candidate, base, environment, commands,
results and coverage evidence. See [quality profile](docs/quality-profile.md)
and [ADR-0002](docs/architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md).

The `release-dry-run` mode validates and builds the Android release locally
without tags, upload, deployment or release publication. A debug-signed APK is
not suitable for distribution. Signing and publication require separate
authorization. Keep real credentials and secrets out of the repository,
command history and evidence. `pubspec.lock` is not committed.

## Architecture

- Preserve Base → Facade → Service → UI service → UI boundaries.
  UI cannot access base services directly; UI services must not access
  listeners, sockets or other base services directly. Facades can access base
  services and expose capabilities to higher layers. Follow the detailed
  [layer contract](docs/refactor/plan.md#layer-contract).
- The mobile product targets Android and iOS only, Android first. Android
  call, SMS and notification capture capabilities must not be assumed on iOS.
  The web scaffold is not a supported product target. Host-side SQLite FFI
  tests do not imply desktop runtime support.

## Testing and preservation

- Test changes and failure paths, add regression tests for fixes and cover
  new behavior. Do not treat a software test, simulator, local Compose or
  fixture as physical-device or production acceptance.
- For mobile use Flutter `3.47.1`, Dart formatting, fatal-info analysis,
  Flutter analysis, all tests, Android debug and release builds and Java 21
  Android JVM tests as specified in the local gate. Server validation uses
  Java 21, Gradle, PostgreSQL/Flyway Testcontainers and a non-root container.
  Infrastructure validation uses synthetic values and isolated local resources.
- Maintain the established coverage gates and report changed executable lines
  as covered/total and percentage; explain unmeasured code or a zero
  denominator. Do not include generated artifacts or credentials in commits.
- Do not access or modify paths outside the project folder.

## Repository work records

Use [the roadmap](docs/plan.md), [main work list](docs/tasks.md) and each
work's `plan.md`, `tasks.md` and `teslim-kaydi.md`. Run
`python3 tools/qa/validate_records.py` and
`python3 -m unittest discover -s tools/qa -p 'test_validate_records.py'`
for focused record checks. These alone do not replace the complete local gate.
