# ADR 0002 — Trust and delivery boundaries

Status: accepted V1 design decisions; implementation and physical validation
are tracked by the [roadmap](../../plan.md).

Source: [V1 decision record 001–201](memory://main/projects/yildizib/mirror-line/mirror-line-v1-ana-karar-kaydi-001-201).

## Trust and authorization

- The Primary establishes trust and signs each enrolled device record.
  Initial pairing verifies the Primary trust key through QR and mutual
  confirmation. A server claim alone cannot authorize a device or key change.
- A Source authorizes data and actions separately and may withdraw access.
  Downstream grants cannot exceed the Source's current grant. Check role,
  device, grant, and validity before use. Stale, revoked, or mismatched
  records fail closed.
- Device sessions use opaque tokens with server-side revocation. Keep tokens
  out of logs and retain only token hashes on the server. Recovery revokes
  existing authority according to the account and recovery decisions.

## Transport and processing

- Use JSON and HTTPS/WSS. FCM carries only a sync signal (decision 033).
  Fetch encrypted envelopes over HTTPS. Primary decrypts and re-encrypts
  only for authorized recipients; server storage does not see plaintext.
- Use the agreed HPKE and Ed25519 boundaries. Verify original signed bytes
  against the authorized device directory; do not trust a key supplied only
  by the message or reserialize it for verification.
- With a durable inbox/outbox, atomically persist acceptance and replay state.
  ACK follows signature verification, decryption, and a successful local
  commit. If ACK is lost, ACK the same `messageId` without repeating effects.
  Server receipt and device ACK are separate from an action's result.
- Use `operationId` for action idempotency. If an external result is
  uncertain, query the previous operation's status rather than automatically
  sending again. Do not queue commands for later execution when Source is
  offline. Drop expired, unauthorized, or inconsistent data.

## Local data and evidence

Keep client history in the approved encrypted store with data-preserving
migrations and platform-managed keys. Wrong-key, revocation, and migration
failures must preserve existing encrypted data. Never include credentials,
plaintext message content, or private keys in logs or QA evidence.

Validate revoked and wrong-device requests, tampered envelopes, duplicate
delivery before and after restart, ACK loss, and uncertain action outcomes
in the implementing slices. Physical background evidence is separate from
these deterministic checks.
