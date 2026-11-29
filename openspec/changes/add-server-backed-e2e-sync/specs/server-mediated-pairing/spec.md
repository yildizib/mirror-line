## ADDED Requirements

### Requirement: Pairing is coordinated by the server

The server SHALL create and coordinate pairing transactions. A transaction
shall have the states `created`, `redeemed`, `proofs_verified`,
`comparison_confirmed`, `completed`, `expired`, `cancelled`, `rejected`, and
`failed`. Only the first four are non-terminal.

The version-one endpoint contract SHALL be `POST /v1/pairings`,
`POST /v1/pairings/redeem` for manual code-only redemption,
`POST /v1/pairings/{pairingId}/redeem`, `GET /v1/pairings/{pairingId}`,
`POST /v1/pairings/{pairingId}/proofs`,
`POST /v1/pairings/{pairingId}/comparison-confirmations`, and
`DELETE /v1/pairings/{pairingId}`. State-changing requests SHALL support an
idempotency key and SHALL NOT reopen an expired or terminal transaction.

#### Scenario: A Source redeems a valid Main code
- **WHEN** an eligible Source redeems an active code
- **THEN** the server SHALL transition the transaction from `created` to
  `redeemed`
- **AND** SHALL make the transaction available to both authenticated devices

#### Scenario: A Source manually enters a code without a transaction ID
- **WHEN** an authenticated eligible Source submits a valid ten-character code
  to `POST /v1/pairings/redeem`
- **THEN** the server SHALL resolve the code only within that Source's account
- **AND** SHALL return the transaction ID through the same authorized,
  idempotent redemption flow used for QR transfer
- **AND** SHALL require both proofs and confirmations before activation

#### Scenario: A manually entered code belongs to another account
- **WHEN** a Source submits another account's code or an unknown code
- **THEN** the server SHALL return the same `PAIRING_CODE_INVALID` error
- **AND** SHALL NOT reveal or change the other account's transaction

### Requirement: Pairing codes are short-lived and one-use

A pairing code SHALL be valid for five minutes and SHALL be consumed by its
first successful redemption. It SHALL NOT be reusable after expiry, redemption,
cancellation, or failure.

#### Scenario: A second Source presents a redeemed code
- **WHEN** a second redemption is attempted for a consumed code
- **THEN** the server SHALL reject it with `PAIRING_CODE_USED`
- **AND** SHALL not reveal the first Source's details

### Requirement: Both devices prove and compare the same transaction

Main and Source SHALL submit Ed25519 proofs over the server transaction ID,
fresh server challenge, canonical identities, roles, public-key versions, and
protocol version. Both SHALL explicitly confirm the same human-comparable value
derived from that verified transcript before membership is committed.

The `keyFingerprint` of each canonical identity SHALL be the unpadded
base64url encoding of SHA-256 over the UTF-8 domain
`mirrorline.pairing.v1.keys`, one zero byte, the 32-byte Ed25519 public
key, and the 32-byte X25519 public key, in that order. Each device SHALL
verify its own registered key material and independently derive the
comparison value. A peer directory response alone SHALL NOT establish
initial trust. Local comparison evidence SHALL be persisted before
submitting confirmation, and SHALL establish trust only upon receipt of
the exact completed transcript.

Existing incomplete transactions using the previous signing-only
fingerprint SHALL be cancelled during migration. Completed membership
records are retained, but a signing-only comparison does not authorize
encrypted relay; a fresh verified comparison is required.

#### Scenario: The displayed comparison values differ
- **WHEN** either device reports a comparison mismatch
- **THEN** the server SHALL transition the transaction to `rejected`
- **AND** SHALL not create a pairing or device membership record

### Requirement: Pairing enforces membership limits atomically

Each user SHALL have exactly zero or one Main and no more than five Sources.
The server SHALL check and commit these limits atomically at completion.

#### Scenario: The fifth Source completes while another completion races
- **WHEN** a transaction would exceed five Sources at commit time
- **THEN** the server SHALL complete at most the transaction that obtained the
  final slot
- **AND** SHALL reject every other contender with `DEVICE_LIMIT_REACHED`
