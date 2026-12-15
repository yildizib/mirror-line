# V1-303 delivery record

## Current handoff

2026-12-15 — T1 [pairing contract](pairing-contract.md) complete after [PR #301](https://github.com/yildizib/mirror-line/pull/301)
and its [closeout](https://github.com/yildizib/mirror-line/pull/302).

## T2 — Live QR pairing

2026-12-15 — Local, single-agent verification: `MirrorLine303Source` and
`MirrorLine303Primary` ran the Android debug app on API 37 against isolated
Spring Boot, PostgreSQL and Mailpit. Primary signed in with a verified fixture
account. Source created a live challenge; a crop of its displayed QR was
passed to Primary through Android's image picker. Both screens showed the same
comparison code. After Source confirmation and explicit Primary approval, both
showed “Source linked. No event permissions granted.”

PostgreSQL contained one revision-1 Source record with both Primary signatures,
a Source confirmation signature and a consumed three-minute challenge.
The Source app stored the pinned Primary key and signed authorization in its
Keystore-encrypted authority record. The QR image fixture substituted for
camera input; physical camera verification remains deferred to Phase 11.

The local Gradle gate passed `ktlintCheck`, `detekt`, pairing-core and server
coverage verification, PostgreSQL-backed server tests, and three Android
instrumentation tests on each emulator. The PostgreSQL race test verifies a
single winning claim, rejects tampered offer data and premature or repeated
approval, and checks that precisely one linked record is committed.

## T3 — Manual fallback

2026-12-15 — Local, single-agent verification on the same two API 37
emulators. Primary first submitted a well-formed incorrect code and saw a
rejection. Entering the current Source code in lowercase loaded the same
comparison on both devices. Source confirmation and explicit Primary
approval then showed the linked state with no grants.

`ktlintCheck`, `detekt`, pairing-core and server coverage verification,
PostgreSQL-backed server tests and Android debug assembly passed. Coverage
includes format and ambiguous characters, account attempt exhaustion and
reset, a manual/QR claim race with one winner, and expiry at three minutes.

## T4 — Source consent and role quotas

2026-12-15 — Local, single-agent verification on two API 37 emulators.
A newly linked Source showed all eight Data and Actions controls off.
Enabling View SMS submitted signed consent revision 1. PostgreSQL stored
only `view-sms` and its signature. After a force-stop, the Source reopened
sharing settings and recovered the verified consent; all actions were off.
Disabling View SMS stored an empty grant set at revision 2.

The local Gradle quality gates passed. PostgreSQL-backed tests reject a
wrong credential, tampered permission set and delayed signed change; retrying
the same signed change is idempotent. Pure Kotlin Companion fixtures test
the Source ceiling and denial for stale, expired, suspended and wrong-role
authority. Source and Companion quotas are independently configurable, with
default limits of five per role. The Source cap is evaluated inside approval;
lowering it does not remove existing links.

These controls establish category consent. Collection, actual actions,
per-SIM selection and per-app notification opt-in are exercised in their
respective event phases.

## T5 — Suspend, resume and disconnect

2026-12-15 — Local, single-agent verification on two API 37 emulators.
Canceling Android's device PIN prompt left the selected link active.
Completing the prompt suspended that Source; its next status check locked
sharing controls. PIN-confirmed resume restored the existing link and its
settings. A different device link stayed active throughout.

Primary then removed the selected link while Source was stopped. On restart,
Source verified the signed removal and cleared its pairing seed and encrypted
authority. An unrelated file in the app sandbox remained. The same Android
installation enrolled again with a fresh key and challenge, then initiated
its own disconnect; the unrelated file survived again. PostgreSQL recorded
separate Primary- and Source-initiated removals. Removed links are terminal,
and their signed status is available after the original grant expires.

The local Gradle quality gates passed, including PostgreSQL tests for
wrong-key rejection, suspension, resume, replay rejection, and idempotent
Source-initiated removal. Device PIN was tested on the emulator. Actual
event queuing belongs to Phase 4; the suspended link state already denies
consent updates and event authorization.

## T6 — Trusted Primary transfer and OTP recovery

2026-12-15 — Local, single-agent verification on three API 37 Android
emulators (current Primary, replacement Primary and Source).
The two Primary installations displayed the same transfer comparison.
The current Primary approved through Android's device PIN flow and returned
to signed-out. The replacement signed in and saw the existing Source links.
Source verified the signed transfer and kept its previously authorized
View SMS consent. It then accepted a suspension signed by the replacement.

The old installation next used an email OTP from the isolated Mailpit fixture
to reset the account password. The prior Source failed its status check while
its encrypted authority and key entries remained on disk. The recovered
Primary signed in with the new password and saw no authorized Sources.
A crop of the newly generated Source QR went through the Android picker;
mutual confirmation and Primary approval created a fresh link with all
permissions off.

Local Gradle quality and coverage gates passed. PostgreSQL-backed tests
exercise new-installation denial before transfer, possession-proof rejection,
old access/refresh invalidation, old signing-key rejection, link preservation,
and expiry of the previous authority generation after OTP reset.

## Final acceptance

Pending K1–K5. Record the candidate and base SHAs, repository quality gate,
architecture and coverage results, two-emulator walkthrough and scoped
retentions. Keep durable evidence before removing task-owned resources.
