# V1-296 delivery record

## Current handoff note

2026-12-15 — 3/5 leaf tasks complete. The empty `develop` base is `d45974a`;
`47c37fe` contains the legacy reference. The work branch is
`chore/296-v1-baseline`. Next: rerun the local gate on the delivery-record
commit and attach the fixed candidate evidence to the PR.

## Baseline evidence

- The roadmap has 13 linked phases and the work record has five unique task IDs.
- The target base has zero tracked files; its parent contains 908 legacy paths.
- Record checks were performed by the working agent.
- The first bootstrap run built the desktop Kotlin sources and the Spring Boot
  JAR and ran the server context test. Android metadata validation failed:
  Compose dependencies required compile SDK 37. Both Android modules now
  compile against SDK 37; the retry includes iOS simulator compilation.
- The first integrated quality run could not select a ktlint dependency variant.
  The CLI now selects the shadowed runtime artifact explicitly.
- A disposable fixture verified that the local gate records commands, exit
  codes, coverage evidence, and artifact hashes, and refuses dirty inputs.
  The fixture does not provide application build or acceptance evidence.
- The integrated development run built the Android APK and server JAR,
  compiled desktop and iOS simulator sources, and passed both server tests.
  Kover measured 2/2 executable server lines. ktlint and Detekt findings
  were corrected; these results precede the final candidate run.

## Final acceptance

The final candidate, gate result, merge, and cleanup disposition are recorded
in [issue #296](https://github.com/yildizib/mirror-line/issues/296) and its
linked PR. No physical-device or production acceptance is in scope.

## Integrated evidence

The working agent reviewed and verified `ec4d9592bbfa2d2ac7eaea06d4127c56e7126325`
against `d45974a36b3717dcf15bd0f15e2e048b9b8549ce` in a clean detached checkout.
The gate reported PASS and the source tree remained clean.

- K1: record links and candidate whitespace passed.
- K2: the base contains zero tracked paths; its parent has 908 legacy paths.
- K3: Java 21, Gradle 9.7.1, ktlint, Detekt, Android debug APK, desktop and
  iOS arm64 simulator compilation, Spring Boot JAR, and two server tests passed.
  Server JVM line coverage was 2/2 (100%). The server Kover report does not
  measure client entry points or the Python verification tool.
- Manifest SHA-256:
  `a8d64ee807502e9a96f98535bd86a8e7560697f4bb08b9bfed0bb36844be6c28`.
