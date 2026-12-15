# V1-300 — Primary account and session flows

[Issue #300](https://github.com/yildizib/mirror-line/issues/300) ·
[Roadmap](../../plan.md) · [Quality profile](../../quality-profile.md) ·
[Architecture](../../architecture/adr/0001-feature-boundaries.md) ·
[Trust and delivery](../../architecture/adr/0002-trust-and-delivery.md)

Deliver the first Android Primary account flow backed by the Kotlin server.
V1 decisions 001–028 define the behavior. Source and Companion pairing
are separate Phase 3 work.

| Criterion | Expected outcome | Evidence |
| --- | --- | --- |
| K1 | Registration and email verification enforce password policy and OTP lifetime, attempt and resend limits | Working agent: domain tests, isolated PostgreSQL/mail integration, Android registration path |
| K2 | A verified Primary signs in with opaque device tokens; rotation and revocation are atomic. Invalid or revoked credentials fail closed | Working agent: server integration and Android session-flow tests |
| K3 | Password reset, account security settings, deletion and recovery preserve or revoke access according to V1 decisions | Working agent: isolation, failure-path, and Android behavior tests |

Use synthetic local accounts and no production mail or credentials. Physical
checks resume when working feature flows exist.
