# V1-296 delivery record

## Current handoff note

2026-12-15 — 1/5 leaf tasks complete. The empty `develop` base is `d45974a`;
`47c37fe` contains the legacy reference. The work branch is
`chore/296-v1-baseline`. Next: verify the combined bootstrap and local
quality gate on an exact clean candidate. No PR is open.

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

Pending an exact candidate and evidence for K1–K3.
