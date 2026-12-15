# V1-300 tasks

| ID | Owner | Criterion | Dependency | Output | Status |
| --- | --- | --- | --- | --- | --- |
| V1-300/T1 | Working agent | K1–K3 | — | Phase plan and feature dependency boundaries | Completed |
| V1-300/T2 | Working agent | K1 | T1 | Pure Kotlin registration and verification rules | Completed — [targeted policy evidence](delivery-record.md#targeted-evidence) |
| V1-300/T2a | Working agent | K0 | T2 | 2A: Map flows, build the Compose theme, shared controls and navigation; exercise welcome, registration, verification, login, empty home and error states on an emulator with test data | Completed — [emulator evidence](delivery-record.md#2a-android-emulator-evidence) |
| V1-300/T3 | Working agent | K1 | T2a | 2B: Wire live registration and verification through feature ViewModel state, a Pure Kotlin application boundary, an API adapter, and local PostgreSQL and mail | Completed — [integration evidence](delivery-record.md#2b-registration-evidence) |
| V1-300/T4 | Working agent | K2 | T3 | 2B: Extend the same presentation boundary to first login; verify opaque device token issuance, invalid credentials and arrival at the unpaired home screen | Completed — [first-login evidence](delivery-record.md#2b-first-login-evidence) |
| V1-300/T4a | Working agent | K2 | T4 | 2C: Verify Android session restoration, renewal, atomic rotation, logout, revocation and rejection of revoked tokens | Completed — [session evidence](delivery-record.md#2c-session-evidence) |
| V1-300/T5 | Working agent | K3 | T4a | 2C: Verify password reset, security settings, deletion and account recovery on Android and server | Completed — [account security evidence](delivery-record.md#2c-account-security-evidence) |
| V1-300/T6 | Working agent | K0–K3 | T5 | Fixed candidate verification, acceptance, PR, merge, and cleanup | Completed — [PR #301](https://github.com/yildizib/mirror-line/pull/301) |

### T3 checkpoints

1. Verify the Pure Kotlin registration and OTP use cases, including rejected
   passwords, expiry and retry limits. Define the minimal API outcomes needed
   by the Android registration and verification screens.
2. Put live registration and verification behind feature ViewModel state per
   [ADR 0003](../../architecture/adr/0003-compose-presentation.md). Reuse the
   Compose screens and test loading, failure and retry with a test adapter.
3. Wire the local API, Argon2id, minimal PostgreSQL migrations and the
   transactional OTP outbox. Verify persistence and mail failure paths with
   isolated fixtures, then run the live flow on the emulator to close K1.

Apply the presentation structure to the screens touched by each live slice.
Keep the 2A walkthrough as regression evidence and avoid a standalone
architecture refactor before T3.
