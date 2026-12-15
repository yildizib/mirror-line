# V1-300 tasks

| ID | Owner | Criterion | Dependency | Output | Status |
| --- | --- | --- | --- | --- | --- |
| V1-300/T1 | Working agent | K1–K3 | — | Phase plan and feature dependency boundaries | Completed |
| V1-300/T2 | Working agent | K1 | T1 | Pure Kotlin registration and verification rules | Completed — [targeted policy evidence](delivery-record.md#targeted-evidence) |
| V1-300/T2a | Working agent | K0 | T2 | 2A: Map flows, build the Compose theme, shared controls and navigation; exercise welcome, registration, verification, login, empty home and error states on an emulator with test data | Completed — [emulator evidence](delivery-record.md#2a-android-emulator-evidence) |
| V1-300/T3 | Working agent | K1 | T2a | 2B: Connect Android registration and verification to the API, minimal PostgreSQL migrations, Argon2id and transactional OTP outbox with local mail; test expiry, resend and failures | Next |
| V1-300/T4 | Working agent | K2 | T3 | 2B: Verify first login from Android to the local server, opaque device token issuance, invalid credentials and arrival at the unpaired home screen | Waiting |
| V1-300/T4a | Working agent | K2 | T4 | 2C: Verify Android session restoration, renewal, atomic rotation, logout, revocation and rejection of revoked tokens | Waiting |
| V1-300/T5 | Working agent | K3 | T4a | 2C: Verify password reset, security settings, deletion and account recovery on Android and server | Waiting |
| V1-300/T6 | Working agent | K0–K3 | T5 | Fixed candidate verification, acceptance, PR, merge, and cleanup | Waiting |
