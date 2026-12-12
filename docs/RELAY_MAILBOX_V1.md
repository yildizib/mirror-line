# Relay mailbox v1

All mailbox requests require an active device bearer session. The server
authorizes same-account, active paired devices and registered key versions.
It verifies the protocol-v1 signature over the opaque envelope before storage;
it does not decrypt the payload.

| Method | Path | Result |
| --- | --- | --- |
| POST | `/v1/mailbox/envelopes` | `200` with `envelopeId`, `acceptedAt`, `expiresAt`, `idempotent` |
| GET | `/v1/mailbox/envelopes?limit=50&cursor=...` | `200` with `envelopes` and `nextCursor` |
| POST | `/v1/mailbox/envelopes/{envelopeId}/ack` | `204`, including repeated acknowledgements |

Admission accepts the signed envelope object directly, using the protocol-v1
field names and canonical signature rules. The request is bounded to 16 KiB.
The ciphertext is bounded to 8 KiB. IDs in the mailbox API are canonical UUIDs.
Acceptance timestamps are database-assigned UTC instants. New records expire
exactly 168 hours later. An identical retry under current admission policy
returns the original receipt; a different signed envelope for the same sender
and message ID returns `ENVELOPE_REPLAYED`.

Each pull entry includes `envelopeId`, `acceptedAt`, `expiresAt`, and the
original signed `envelope` object. Pages contain at most 50 entries so they fit
the mobile HTTP response bound. The cursor is an opaque, authenticated position
bound to the recipient account and device; it is not an acknowledgement.
Start each new scan without a cursor. Follow `nextCursor` until it is null,
then start the next scan from the beginning. This permits unacknowledged or
temporarily withheld messages to be returned on a later scan.

Pull excludes expired, purged, revoked, unpaired and currently recovery-blocked
traffic. Historical retiring key versions are eligible within their verification
overlap. The receiver must independently verify signature, identities, key trust,
expiry and ciphertext authentication before dispatching plaintext. It must
durably process the envelope and replay record before ACK.

ACK addresses the server-issued envelope ID, not the sender message ID. Only the
recipient may acknowledge it. ACK purges ciphertext, nonce, signature and
associated data and retains the digest tombstone. Unacknowledged expired records
are excluded from delivery; scheduled physical retention cleanup is T9 (#130).

Recipients reject duplicate sender-scoped message IDs, conflicting persisted
digest/tombstones, unsupported protocol versions and failed signature or
AES-GCM authentication before application dispatch. Accepted replay records
persist for eight days; signed `createdAt` is not a strict ordering or
uniqueness requirement and must not reject legitimate offline or out-of-order
delivery. An offline outbox retry preserves its exact signed bytes and ID.
For a non-transactional handler, persist a dispatch claim before invoking it
and completion before ACK. An interrupted or failed handler after claiming
remains uncertain and must not be automatically invoked again. A completed
replay may retry ACK without invoking the handler. An invalid cursor restarts
scanning without deleting replay records. Redelivery of an accepted
sender/device message ID returns the idempotent replay outcome and does not
dispatch again.

Mobile T8 exposes the transport facade; the durable cryptographic receive and
outbox integration belongs to T11 (#133).

Cursor integrity uses the existing configured server HMAC secret with a
mailbox-specific domain. Rotation of that secret invalidates old cursors; clients
can restart their scan after `MAILBOX_CURSOR_INVALID`.
