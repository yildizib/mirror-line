# V1-300 — Primary account and session flows

[Issue #300](https://github.com/yildizib/mirror-line/issues/300) ·
[Roadmap](../../plan.md) · [Quality profile](../../quality-profile.md) ·
[Architecture](../../architecture/README.md) ·
[Trust and delivery](../../architecture/adr/0002-trust-and-delivery.md)

Deliver the first Android Primary account flow backed by the Kotlin server.
V1 decisions 001–028 define the behavior. Source and Companion pairing
are separate Phase 3 work.

1. **2A — Android first.** Demonstrate navigation and account states with
   test data before adding persistence or mail. This is a UI milestone only.
2. **2B — First live flow.** Connect those screens to the local server for
   registration, email verification and first login. Add only the schema,
   password hashing, transactional OTP delivery and API needed by this flow.
   Apply [ADR 0003](../../architecture/adr/0003-compose-presentation.md) to
   the screens that go live: keep Compose rendering separate from the
   ViewModel and call application ports through injected adapters.
3. **2C — Account lifecycle.** Complete session and account controls before
   pairing. Test each increment and verify the integrated candidate at the end.

| Criterion | Expected outcome | Evidence |
| --- | --- | --- |
| K0 | Welcome, registration, verification, login and the unpaired home screen are navigable; loading, validation, error and retry states are visible | Android emulator walkthrough and UI tests with synthetic data |
| K1 | Registration and email verification enforce password policy and OTP lifetime, attempt and resend limits | Working agent: domain tests, isolated PostgreSQL/mail integration, Android registration path |
| K2 | A verified Primary signs in with opaque device tokens; rotation and revocation are atomic. Invalid or revoked credentials fail closed | Working agent: server integration and Android session-flow tests |
| K3 | Password reset, account security settings, deletion and recovery preserve or revoke access according to V1 decisions | Working agent: isolation, failure-path, and Android behavior tests |

Use synthetic accounts and local mail. No physical device is required for
Phase 2. Test data cannot satisfy K1–K3 or authenticate a real session.
