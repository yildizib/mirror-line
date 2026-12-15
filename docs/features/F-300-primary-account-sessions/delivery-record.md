# V1-300 delivery record

## Current handoff note

2026-12-15 — 8/8 tasks complete. [PR #301](https://github.com/yildizib/mirror-line/pull/301)
merged into `develop`; [issue #300](https://github.com/yildizib/mirror-line/issues/300)
is closed. Continue with the [Phase 3 pairing work](../../tasks.md#phase-3).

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

## 2B registration evidence

- Solo local verification: `ktlintCheck`, `detekt`, the Android debug build
  and API 37 emulator test passed. Server tests ran using Testcontainers via
  the active Colima socket: five PostgreSQL/SMTP integration tests and two
  architecture tests passed. These cover duplicate registration, Argon2id
  storage, one-time verification, resend, expiry, mail retry and rate limits.
- `:apps:server:koverVerify` passed: 191/196 server lines, 127/130
  infrastructure, 62/64 server presentation and 23/23 OTP cryptography.
  The nine account-core tests and 70/70 covered lines remain separate evidence.
- Live emulator walkthrough on API 37 against isolated PostgreSQL 17 and
  Mailpit: launched the debug activity with `--ez local_registration true`,
  created a synthetic account, received the queued code, rejected an invalid
  code and verified after retry. PostgreSQL confirmed the verified state,
  one failed attempt, cleared digest and no pending mail. The debug-only
  cleartext policy is limited to the emulator host alias.
- This evidence covers K1. It does not cover first login, device session
  lifecycle, recovery, production delivery or physical devices.

## 2B first-login evidence

- Solo local verification: ktlint, Detekt, Android debug build, API 37
  instrumentation, and the server Boot archive passed. Account-core:
  13 tests and 114/114 Kover lines. Server: six integration and two
  architecture tests; 299/307 Kover lines. No failures, errors or skips.
- Server integration rejected an unverified account, enforced a retry delay,
  returned opaque credentials for the verified account, and required
  approval for another installation. Signing in again on the same
  installation replaced the stored credential hashes.
- A verified synthetic account signed in from Android on API 37 against the
  running local server and reached **No devices paired yet**. PostgreSQL held
  two distinct hashes with the expected access and refresh lifetimes.
  Android keeps this session only in memory at this checkpoint. Restoration,
  refresh, logout and immediate server-side revocation remain in T4a.

## 2C session evidence

- Solo verification passed: ktlint, Detekt, server archive, API 37
  instrumentation, nine server tests and sixteen account-core tests.
  Kover measured 346/356 server lines and 142/142 account-core lines.
- In PostgreSQL integration, two concurrent refresh requests for the same
  expired-access session returned one success and one unauthorized response.
  Logout revoked the new pair and the API rejected its subsequent use.
- On the API 37 emulator against the local server, a verified synthetic user
  signed in and reached the unpaired home. After stopping and restarting the
  app, the encrypted session restored successfully. Signing out returned
  to welcome; a second restart remained signed out.

## 2C account security core evidence

- Pure Kotlin policies and confirmation transitions cover the required
  current-password and email proofs, password reset versus password change,
  deletion, and the 30-day recovery boundary.
- ktlint, Detekt and account-core Kover verification passed: 22 tests, zero
  failures or skips, and 205/205 measured lines. The confirmation store
  is a test fixture at this checkpoint; PostgreSQL, OTP delivery, HTTP and
  Android verification for K3 are still outstanding.

## 2C account security evidence

- Solo local verification passed ktlint, Detekt, server Boot archive and the
  API 37 instrumentation test. Testcontainers PostgreSQL and local SMTP:
  11 integration tests and two ArchUnit rules passed. The rules now import
  the actual Domain and Application packages and require matching classes.
  The shared integration test class has a size exception to keep one
  isolated PostgreSQL/SMTP fixture for the live account scenarios.
- Kover measured 619/642 server lines (402/418 infrastructure, 215/222 server
  presentation) and 206/206 account-core lines across 22 unit tests.
- API tests proved action/recipient-scoped codes, replay rejection, session
  revocation, email changes with alerts to both addresses and deletion at
  the 30-day boundary. Enrollment and real device grants belong to Phase 3;
  the account tests verify server session authority only.
- Live Android API 37 walkthrough against local PostgreSQL and Mailpit:
  password reset rejected a wrong code, accepted the delivered code and
  permitted login with the replacement password. Authenticated deletion
  signed out the app. A fresh recovery code and the current password
  restored sign-in. No physical or production environment was used.

## Final acceptance

K0–K3 accepted by the working agent. `tools/qa/verify` passed in a clean
detached checkout of `acf2e619bc5a02a4faaf08d9e150400d82d4759c`, based on
`7756eda14af91d7d3f8ac38c19ae5d49a62f5184`. The API 37 instrumentation test
also passed on that checkout. The PR preserves commands, results, coverage
and live walkthrough evidence. Merge `56fdd12e2a6530ee8e0e3a24a410f625130f6d83`
matches the verified tree. Physical and production validation remain
outside Phase 2.

The implementation branch, detached verification worktree, isolated
PostgreSQL and Mailpit fixtures, temporary AVD, and task build and QA outputs
were removed after the PR preserved the evidence. Shared caches, repository
metadata, and unrelated resources were retained.
