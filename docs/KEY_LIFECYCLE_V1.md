# Key lifecycle v1 (#127)

## Public contract

All routes require an active, device-bound bearer session. Unknown JSON fields
(including private-key fields) are rejected. No endpoint accepts a private key.
Public keys and signatures are canonical unpadded base64url, respectively 32 and
64 bytes. IDs are canonical UUIDs. Timestamps are UTC ISO-8601 with `Z`.

| Route | Purpose |
|---|---|
| `GET /v1/keys` | Own public versions, due time, rotations, recovery state |
| `GET /v1/keys/peers/{deviceId}` | Same-account actively paired peer's public versions |
| `POST /v1/key-rotations` | Submit `{proposal, oldSignature, newSignature}` |
| `GET /v1/key-rotations/{rotationId}` | Owner/required peer reads proofs and ACK state |
| `POST /v1/key-rotations/{rotationId}/acknowledgements` | Signed peer ACK |

`proposal` has exactly:

```json
{
  "protocolVersion": 1,
  "rotationId": "<client-generated UUIDv4>",
  "userId": "<user UUID>",
  "deviceId": "<rotating device UUID>",
  "previousKeyVersion": 1,
  "nextKeyVersion": 2,
  "signingPublicKey": "<new Ed25519 public key>",
  "encryptionPublicKey": "<new X25519 public key>",
  "reason": "SCHEDULED"
}
```

Reasons are `SCHEDULED`, `MANUAL`, and `EMERGENCY`. Both keypairs must change.
`nextKeyVersion` must equal `previousKeyVersion + 1`. Both signatures cover:

`UTF8("mirrorline.key-rotation.v1") || 0x00 || RFC8785(proposal)`.

The rotation UUID is the durable idempotency identifier. An exact replay
returns current state; a different request cannot replace the original.
Requests are serialized per account/device; one pending rotation is permitted.
The server validates low-order X25519 rejection as well as both Ed25519 proofs.
Public material is immutable in PostgreSQL once registered.

An ACK request has `peerKeyVersion`, `nextKeyVersion`, `trustConfirmed`, and
`signature`. Its signature uses the same domain separator over:

```json
{
  "operation": "acknowledge",
  "protocolVersion": 1,
  "rotationId": "<rotation UUID>",
  "proposalDigest": "<base64url SHA256 of proposal signing bytes>",
  "userId": "<rotating user UUID>",
  "deviceId": "<rotating device UUID>",
  "peerDeviceId": "<acknowledging device UUID>",
  "peerKeyVersion": 1,
  "nextKeyVersion": 2,
  "trustConfirmed": false
}
```

Only the peer's currently ACTIVE signing key may ACK. A stale version, unrelated
peer, different transcript, or revoked device cannot ACK. Exact ACK retries are
idempotent; a late ACK authenticates only its named rotation.

The independently generated Node vector is
`protocol-fixtures/key-rotation-v1.json`; Kotlin and Dart verify the same bytes,
both continuity proofs, and the ACK. Rebuild with
`node tools/generate-key-rotation-fixture.mjs`. Fixed seeds in that generator
are test-only and never production keys.

## Time and membership

* Rotation is due at active version `activatedAt + 90 days`, inclusive.
  Scheduled requests before that instant fail; manual rotation need not wait.
* Required peers are snapshotted from ACTIVE pairings and ACTIVE devices.
  Revoked/unpaired peers become **waived**, never falsely acknowledged.
  Peers paired later establish trust through their new pairing ceremony.
* All non-waived ACKs (including an empty peer set) activate immediately.
  Otherwise activation is effective at the 24-hour deadline.
* A minute-level server sweep advances persisted state. Every lifecycle API also
  advances it transactionally; a late worker uses the original deadline, never
  a later time, so downtime cannot extend the overlap.
* Normal old versions become RETIRING for verification/decryption only, ending
  exactly at `activatedAt + 14 days`. Only ACTIVE keys sign new traffic.
* Terminal RETIRED/REVOKED versions cannot become ACTIVE again. No version
  downgrade or public-key replacement at an existing version is allowed.

## Recovery policy

Emergency initiation still requires **both signatures**. It immediately revokes
all older key material, even while the new version awaits ACKs/activation.
There is no emergency old-key overlap. Peers must verify continuity and explicitly
compare the replacement public key out of band; their signed ACK must set
`trustConfirmed=true`. The 24-hour activation timeout does not itself establish
peer trust. Recovery remains required for each unacknowledged active peer.

If the old signing key is missing, cannot sign, or cannot be trusted to establish
continuity, do not upload a replacement under that identity. Revoke the device
using an authenticated managing device/session, register a fresh device with
locally generated keys, and perform the full pairing comparison. If account
access is also lost, recover account access first. Account recovery alone never
restores device key trust.

## Mobile foundation boundary

`features/key_lifecycle/base` owns secure local key material, crypto, HTTP,
and a periodic scheduling adapter. `facade/KeyLifecycleFacade` exposes only
public state and product actions; UI services must depend on that facade.

Enrollment composition installs its existing locally generated keypairs with
`DeviceKeyVault.installRegisteredKeys`; installing over an existing identity
fails atomically. Concurrent installers for the same `(userId, deviceId)` are
serialized: exactly one install succeeds and the other receives
`KEY_ROTATION_CONFLICT`; neither may replace the winner. Session composition
creates one identity-scoped facade and calls:

* `startScheduling(onFailure: ...)` after session/registration readiness;
* `rotateIfDue()` on resume/reconnect, `stopScheduling()` on sign-out;
* `rotate(manual/emergency)`, `synchronize()`, and `state()`;
* `pinComparedPeer(...)` only after pairing comparison;
* `acknowledgePeerRotation(...)` after verifying continuity, with explicit
  `recoveryComparisonConfirmed` for emergency recovery.

Hourly foreground checks supplement resume/reconnect. Suspended/offline devices
rotate when they resume; the server never generates their private keys.
The secure record atomically persists both next-version private keys and the
exact public signed request before sending. Retries/restarts reuse that request.
Identity-scoped serialization covers multiple facade instances in the app isolate.
An unknown server public key, downgrade, missing signing key, or unsigned
replacement fails closed.

### Approved UI/session composition handoff

The UI developer must not construct the vault, gateway, or crypto directly.
The account/session composition root must:

1. Generate both device keypairs locally during fresh device registration.
2. Call `DeviceKeyVault(userId, deviceId).installRegisteredKeys(...)` exactly
   once after registration succeeds, using those same local pairs. On
   `KEY_ROTATION_CONFLICT`, load existing lifecycle state; never replace,
   regenerate, or upload a different keypair.
3. Construct one `KeyLifecycleFacade` per authenticated identity with that
   identity's vault, `HttpKeyLifecycleGateway`, and bearer-token supplier.
4. Register the facade with the UI service as public state/actions only:
   `state`, `synchronize`, `rotate`, `rotateIfDue`, and
   `acknowledgePeerRotation`. The UI service never receives seeds or a vault.
5. Start scheduling only after the bearer session and registration are ready;
   call `rotateIfDue` at foreground resume/reconnect; stop scheduling and
   discard the facade reference on logout/account switch.
6. Invoke `pinComparedPeer` only from the successful pairing-comparison
   completion path. For a peer emergency rotation, invoke
   `acknowledgePeerRotation(..., recoveryComparisonConfirmed: true)` only
   after the user completes the explicit replacement-key comparison.

Before the first durable peer-pin change, `acknowledgePeerRotation` rejects
unknown, failed, or revoked rotation states and malformed/unsupported
transcripts/version succession. A rejected server ACK therefore cannot poison
the local latest peer pin.

### Typed UI-service contract

The UI service receives a `KeyLifecycleFacade` from session composition and
exposes only these typed operations to widgets:

```dart
Future<DeviceKeyLifecycleState> state();
Future<DeviceKeyLifecycleState> synchronize();
Future<DeviceKeyLifecycleState> rotate(KeyRotationReason reason);
Future<DeviceKeyLifecycleState> rotateIfDue();
Future<void> acknowledgePeerRotation(
  String rotationId, {
  bool recoveryComparisonConfirmed = false,
});
```

`DeviceKeyLifecycleState` is the complete renderable state:

* `activeKeyVersion` and public `keys` render active, retiring, pending, and
  revoked versions. Widgets never read a vault.
* `pendingRotationId != null` means an exact signed request is durable and
  awaiting submission or activation. Retry the facade action; do not create a
  second proposal.
* `recoveryRequired == true` blocks normal trust-sensitive traffic and prompts
  recovery. The UI may call `rotate(KeyRotationReason.emergency)`, but must
  explain that compromised secrets are removed before network I/O and peer
  comparison remains required.
* Manual rotation calls `rotate(KeyRotationReason.manual)`. Scheduled UI
  actions call `rotateIfDue`; they must surface `KEY_ROTATION_NOT_DUE` rather
  than manufacture a manual request.
* A peer emergency ACK requires an explicit replacement-key comparison, then
  `acknowledgePeerRotation(id, recoveryComparisonConfirmed: true)`. Without
  it, the facade fails closed with `KEY_RECOVERY_REQUIRED`.

The UI service maps `KeyLifecycleException.code` only to presentation. It must
not automatically retry `KEY_CONTINUITY_INVALID`, `KEY_VERSION_INVALID`, or
`KEY_RECOVERY_REQUIRED`, and it must never log or expose seeds, signatures, or
raw secure-vault records.

The shared implementation is
`features/key_lifecycle/ui_service/key_lifecycle_controller.dart`.
Session composition wraps the facade in `KeyLifecycleFacadeActions` and gives
the controller to UI composition. Widgets consume `KeyLifecycleUiState` and
call `load`, `refresh`/`pollRefresh`, `rotateManual`, `rotateIfDue`,
`rotateEmergency`, or `acknowledgePeerRotation`. `KeyLifecycleUiPhase` is
explicitly `loading`, `ready`, `pending`, `recovery`, `emergency`, or `failed`;
failures expose only a stable lifecycle code. Dispose the controller with the
session: late and superseded operations are ignored.

`KeyLifecycleUiState.isWorking` is the mutation busy signal. UI composition
must disable manual/emergency rotation and peer-ACK controls while it is true;
the controller also de-duplicates those submissions. Refreshes never supersede
an active mutation, and all public controller actions are no-ops after
disposal.

Retiring signing seeds are deleted on synchronization; retiring agreement seeds
are deleted at overlap expiry. Emergency seeds are deleted before the network
request, and only public proofs remain for retry. Android cloud/device-transfer
backups are excluded; iOS keychain storage is non-synchronizable and
device-local. Hardware erasure guarantees and suspended-device timing require
physical-device validation.

## Audit and stable failures

Lifecycle transitions append through the existing shared audit repository:
`KEY_ROTATION_STARTED`, `KEY_ROTATION_ACKNOWLEDGED`,
`KEY_ROTATION_ACTIVATED`, `KEY_ROTATION_REJECTED`,
`KEY_ROTATION_RECOVERY_REQUIRED`, `KEY_ROTATION_RECOVERY_CONFIRMED`,
`KEY_ROTATION_OVERLAP_ENDED`, and `KEY_ROTATION_EMERGENCY`. A 24-hour
timeout activates a rotation rather than emitting a misleading expiration
event. Events contain user/device identifiers and the rotation UUID as
correlation, never keys, proofs, tokens, or payloads. Rejections are
persisted in the transaction without rolling back safe clock transitions; this avoids
`REQUIRES_NEW` FK-lock contention while holding account/device locks.
`KEY_ROTATION_RECOVERY_CONFIRMED` is emitted only for an EMERGENCY rotation
after a newly accepted ACK with `trustConfirmed=true`; normal rotations never
emit it, even if their ACK carries that flag.

Stable codes include `KEY_VERSION_INVALID`, `KEY_CONTINUITY_INVALID`,
`KEY_ACK_INVALID`, `KEY_ACK_NOT_REQUIRED`, `KEY_RECOVERY_REQUIRED`,
`KEY_ROTATION_NOT_DUE`, `KEY_ROTATION_CONFLICT`, and
`KEY_ROTATION_NOT_FOUND`. Clients must not branch on message text.

## Integration acceptance

This foundation supplies the lifecycle API and mobile state machine. The
approved UI/session composition must wire these facade actions. Relay admission
must check ACTIVE send/receive versions, verification overlap for historical
envelopes, and per-peer emergency recovery before delivering traffic. A
directory response alone is never permission to trust an unsigned replacement.
Physical two-device, independent-network and OS backup/restart acceptance must
be recorded separately from deterministic unit/API tests.
