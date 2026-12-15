# V1-300 delivery record

## Current handoff note

2026-12-15 — 3/8 tasks complete. The work branch is
`feature/300-primary-account-sessions`, based on Phase 1 merge `7756eda`.
The Pure Kotlin policies and debug-only Android account walkthrough are in
place. T3 (2B) is in progress: the Pure Kotlin registration and OTP checks
passed. Connect the screens to the local server through the presentation
boundary in ADR 0003. First login follows in T4. No PR is open.

## Targeted evidence

- T3: `ktlintCheck`, `detekt`, `:apps:server:account-core:test`,
  `:apps:server:account-core:koverVerify` and the Kover XML report passed.
  Nine tests passed with no failures, errors or skips; Kover measured 70/70
  lines in account-core. The fixture verifies the registration transitions,
  not PostgreSQL atomicity, real mail or live Android behavior.
- T3: registration and verification now use a lifecycle-aware route and
  ViewModel with an injected Pure Kotlin client contract. `ktlintCheck`,
  `detekt`, and `:apps:android:connectedDebugAndroidTest` passed; the API 37
  emulator regression still passes with the debug test adapter.

- The password policy accepts both approved separators and rejects short
  passwords, missing required character groups, and unsupported characters.
- `ktlintCheck`, `detekt`, and the account-core targeted test and Kover
  checks passed. Six tests passed with no failures or skips; 18/18
  account-core executable lines were covered.
- The verification policy covers ASCII code format, exact expiry and resend
  boundaries, failure limit, and rolling issuance limit. The persistence
  adapter must atomically preserve failed attempts across resend, invalidate
  replaced codes, and enqueue the email. That flow remains open under T3.

## 2A Android emulator evidence

- Solo local verification on a separate API 37 AVD. The app debug build,
  `ktlintCheck`, and `detekt` passed.
- `ANDROID_SERIAL=emulator-5560 ./gradlew --no-daemon ktlintCheck detekt :apps:android:assembleDebug :apps:android:connectedDebugAndroidTest`:
  one UI test passed with zero failures, errors, or skips. The test traverses
  welcome, blank registration validation and retry, wrong verification code
  and retry, first sign-in, unpaired home, and return to welcome.
- The test dependencies use Espresso 3.8.0-alpha04 and Runner 1.8.0-alpha04
  because Espresso 3.7 calls an input API removed in API 37. This exception
  applies only to instrumented tests. JVM Kover does not measure these UI
  lines. K1–K3 and clean-candidate delivery checks remain open.

## Final acceptance

Pending K0–K3 on a fixed candidate.
