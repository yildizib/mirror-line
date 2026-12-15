# V1-300 tasks

| ID | Owner | Criterion | Dependency | Output | Status |
| --- | --- | --- | --- | --- | --- |
| V1-300/T1 | Working agent | K1–K3 | — | Phase plan and feature dependency boundaries | Completed |
| V1-300/T2 | Working agent | K1 | T1 | Pure Kotlin registration and verification rules | Completed — [targeted policy evidence](delivery-record.md#targeted-evidence) |
| V1-300/T3 | Working agent | K1 | T2 | PostgreSQL persistence, OTP outbox, HTTP API, and Android registration path | Waiting |
| V1-300/T4 | Working agent | K2 | T3 | Login, device session rotation and revocation, and Android session handling | Waiting |
| V1-300/T5 | Working agent | K3 | T4 | Recovery, security settings, and lifecycle checks | Waiting |
| V1-300/T6 | Working agent | K1–K3 | T5 | Fixed candidate verification, acceptance, PR, merge, and cleanup | Waiting |
