# Server pairing and API contract

This is a target contract; implementation or physical acceptance must be
established separately. [Product](../MIRRORLINE_PRODUCT.md) ·
[Key lifecycle](../KEY_LIFECYCLE_V1.md) · [Relay](../RELAY_MAILBOX_V1.md)

## Identity and versioned APIs

The server generates UUIDv4 user and device IDs; canonical device identity is
the `(userId, deviceId)` pair. A client-selected device ID is ignored or
rejected. Device-bound session creation and refresh return both server-issued
IDs; an enrollment grant returns the server-issued user ID. Clients do not
supply these response identities and the server does not derive them from a
client-provided token claim.

Product APIs use `/v1` for authentication and sessions, identity and devices,
pairing, key lifecycle, mailbox sync and security audit. Push administration is
internal and not a public client API. Unsupported versions return
`API_VERSION_UNSUPPORTED`, not a reinterpretation as `/v1`.

Persistence uses Flyway and explicit `JdbcTemplate` SQL, with service/facade
transaction boundaries and PostgreSQL constraints enforcing identity, key
version, mailbox, quota and append-only audit invariants; JPA is not used for
these rules.

Errors contain a stable `code`, safe message, correlation ID and optional field
details. The initial codes are `VALIDATION_FAILED`,
`AUTH_INVALID_CREDENTIALS`, `AUTH_SESSION_EXPIRED`, `AUTH_FORBIDDEN`,
`RATE_LIMITED`, `API_VERSION_UNSUPPORTED`, `SERVICE_UNAVAILABLE`,
`DEVICE_NOT_FOUND`, `DEVICE_REVOKED`, `DEVICE_ROLE_CONFLICT`,
`DEVICE_LIMIT_REACHED`, `PAIRING_NOT_FOUND`, `PAIRING_CODE_INVALID`,
`PAIRING_CODE_EXPIRED`, `PAIRING_CODE_USED`, `PAIRING_STATE_INVALID`,
`PAIRING_PROOF_INVALID`, `PAIRING_COMPARISON_MISMATCH`,
`KEY_VERSION_UNSUPPORTED`, `KEY_ROTATION_CONFLICT`, `KEY_ACK_REQUIRED`,
`ENVELOPE_INVALID`, `ENVELOPE_SIGNATURE_INVALID`, `ENVELOPE_EXPIRED`,
`ENVELOPE_REPLAYED`, `MAILBOX_CURSOR_INVALID` and `AUDIT_EVENT_NOT_FOUND`.
Dependency failures use `SERVICE_UNAVAILABLE`, not raw exception text.

## Pairing

The server coordinates `created`, `redeemed`, `proofs_verified`,
`comparison_confirmed`, `completed`, `expired`, `cancelled`, `rejected` and
`failed` states; only the first four are non-terminal. The v1 endpoints are:

- `POST /v1/pairings`
- `POST /v1/pairings/redeem` for manual code-only redemption
- `POST /v1/pairings/{pairingId}/redeem`
- `GET /v1/pairings/{pairingId}`
- `POST /v1/pairings/{pairingId}/proofs`
- `POST /v1/pairings/{pairingId}/comparison-confirmations`
- `DELETE /v1/pairings/{pairingId}`

State-changing requests support idempotency keys and never reopen expired or
terminal transactions. Codes expire after five minutes and are consumed by the
first successful redemption. A second redemption returns `PAIRING_CODE_USED`
without exposing the first Source. Manual ten-character codes are resolved only
within the Source account; unknown and other-account codes both return
`PAIRING_CODE_INVALID`, without disclosing or changing another transaction.
When an eligible Source redeems an active Main code, the server transitions
the transaction from `created` to `redeemed` and makes it available to both
authenticated devices. For manual redemption without a transaction ID, the
server returns that ID through the same authorized, idempotent redemption flow
used for QR transfer; both proofs and confirmations are required before
activation.

Both devices submit Ed25519 proofs binding the transaction ID, fresh server
challenge, canonical identities, roles, public-key versions and protocol
version. Both independently verify their registered keys and confirm the same
human-comparable value before membership is committed. Peer-directory data
alone does not establish trust. The key fingerprint is unpadded base64url of
SHA-256 over UTF-8 `mirrorline.pairing.v1.keys`, one zero byte, the 32-byte
Ed25519 public key and then the 32-byte X25519 public key. Local comparison
evidence is persisted before confirmation and establishes trust only when the
exact completed transcript is received. A mismatch rejects the transaction
without creating membership.

Incomplete transactions using the previous signing-only fingerprint are
cancelled during migration. Completed membership is retained, but its old
signing-only comparison does not authorize encrypted relay: a fresh verified
comparison is required. Each user has at most one Main and five Sources;
completion checks and commits these limits atomically, returning
`DEVICE_LIMIT_REACHED` to a losing contender.
