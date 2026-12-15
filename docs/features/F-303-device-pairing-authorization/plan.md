# V1-303 — Android device pairing and authorization

[Issue #303](https://github.com/yildizib/mirror-line/issues/303) ·
[Roadmap](../../plan.md) · [Quality profile](../../quality-profile.md) ·
[Architecture decisions](../../architecture/README.md) ·
[Pairing contract](pairing-contract.md)

Deliver the first usable Android Primary–Source pairing and its authorization
lifecycle. Base the work on V1 decisions 006–028, 041–047 and 110–132, and
[ADR 0002](../../architecture/adr/0002-trust-and-delivery.md). The Android Source
shows the QR; the verified Primary scans and approves. Each device verifies
the binding before treating the signed, versioned authorization as valid.
Before that point, a valid account session or server-issued challenge grants
no sharing or device authority.

Use the existing #300 account/session boundary, Compose feature state and
constructor-wired adapters. Put protocol invariants and authorization
policies in Pure Kotlin; use existing platform/library cryptography via
ports. Persist only public key material on the server. Private keys stay on
the devices. Choose the simplest versioned directory representation that can
reject stale, wrong-account and revoked authority, and document its freshness
and revocation contract before implementing the slice.

## First slice contract

- Reuse the existing verified Primary session and home entry. Add a Source
  role entry and the minimum waiting, scan, review and linked states.
- A challenge is pending until the independently verified device key binding
  and Primary approval are committed together. Bind both device identities,
  account, role and challenge to the confirmation. A duplicate approval
  must never create a second device record.
- A fresh Source QR, matching device confirmations and valid Primary approval
  produce one signed Source record with sharing disabled. A copied QR that
  refers to a modified key, another account, an expired challenge or an
  already-used challenge produces no device record or authority.
- The pairing contract specifies what each side independently observes, how a Source pins
  the Primary trust key despite the Source displaying the QR, and how each
  device detects stale signed records. A server response or a successful
  login alone cannot provide either assurance.

| Criterion | Observable result | Evidence |
| --- | --- | --- |
| K1 | Primary and Source pair via a key-bound, single-use QR with mutual confirmation and explicit Primary approval. The session expires after three minutes. Concurrent claims, tampered keys, reuse and expired sessions cannot authorize a device. | Kotlin boundary tests, PostgreSQL atomicity tests and an Android interaction across two emulator instances. Exercise camera/QR input on the emulator where supported; otherwise identify the input fixture used and keep physical camera verification deferred. |
| K2 | The eight-character manual code uses the same challenge and expiry, limits attempts, and requires both devices to compare a key-derived security code and Primary approval. | Case and format tests, wrong-code/lockout tests and emulator success and rejection paths. |
| K3 | Source permissions and Companion grants start off; data and actions are independent. A grant cannot exceed current Source consent. Role quotas are independent; a lowered limit preserves existing pairings. | Kotlin policy and server authorization tests for allowed, denied, suspended, wrong-role and stale grants; Android Source consent UI. Verify Companion rules with local fixtures. |
| K4 | Either linked party can disconnect; Primary removal requires device authentication. Authority stops at the server immediately and the affected client clears only MirrorLine data and keys after learning of removal. Suspension locks access and preserves the link; it does not queue events for the suspended device. | Emulator and PostgreSQL tests for removal, suspended authority, reconnect, validation on resume and preservation of unrelated records. |
| K5 | Primary replacement requires prior Primary approval for a trusted transfer or the approved email recovery path. Recovery and account lifecycle changes invalidate the appropriate prior device authority. An unverified or logged-out session cannot issue or approve pairings. | Test #300 integration, one-Primary races, loss/recovery, old authority rejection, and preservation versus fresh QR enrollment. |

Use two separate emulator instances for the integrated Primary–Source
scenario; run narrow Kotlin and server checks before opening the second
emulator. Physical tests wait until all in-scope Android V1 screens are
complete and Phase 11 starts. Companion protocol and grant rules
use test fixtures while Desktop and iOS remain suspended. Phase 4 owns
encrypted event delivery, ACK and synchronization. Physical camera,
biometric and OS behavior remain for mature Android validation.
