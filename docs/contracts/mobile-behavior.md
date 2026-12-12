# Mobile behavior and data preservation

These are product requirements, not proof that a candidate has passed them.
The legacy transport requirements below apply only while that transport remains
supported; its removal is tracked by [F-198](../features/F-198-server-cutover/plan.md).

## Mobile boundaries

- Settings accesses native operations through a UI-facing controller or
  facade, not direct telephony channels. Each section subscribes only to the
  connection fields it renders.
- UI screens do not call KeyStore, PermissionService, InstalledAppsChannel,
  NotificationService or native channels directly; testable feature
  controllers/gateways and production adapters provide those capabilities.
  Architecture tests cover those boundaries and fake settings, permission and
  installed-app behavior.
- `CallEvent` and `SmsMessage` remain locale-independent; presentation
  services or mappers own localization and status formatting. `Peer` does not
  depend on a concrete crypto manager; verification code generation is
  injectable.
- Facades depend on transport and routing ports, not concrete UI services.
  Refactoring preserves socket payloads, queue/retry semantics, JSON
  persistence, database schema and pairing/connection success and failure.
  Whole-application five-layer enforcement remains open in
  [F-253](../features/F-253-mobile-layers/plan.md).
- While supported, legacy LAN/VPN is owned by sync and exposed as
  `LegacyLanTransportAdapter`; its wire payload, encryption, pairing,
  reconnect and offline-queue behavior remain compatible. Previously paired
  devices must reconnect and exchange existing message types without re-pairing.
  Architecture regressions must be reported by tests or static checks; the
  existing tests and debug APK build are required before claiming completion.

## Calls, SMS and feeds

- All call views must replace ringing with the latest terminal state for the
  same call without reopening, retaining only one current record. Reject is
  available only while that call is ringing.
- All SMS views must replace optimistic sending with the latest reported
  outgoing status without reopening, including when status arrives during
  optimistic creation; persisted status must agree. An existing thread
  remains open during initial load and closes only after an empty result is
  confirmed.
- Refresh reconciles the recent window against its authoritative result,
  removes deleted calls, SMS and notifications from the visible Home feed,
  preserves already loaded older pages, removes empty groups, and remains
  correctly sorted without duplicate records or groups when repeated.

## Protected local storage

- Persisted sensitive call, SMS, notification and offline-queue content must
  be encrypted. The local key is separate from the peer network key and is
  not stored in SQLite. Protected fields are decrypted before application
  models reach facades, providers or UI.
- SMS body, address and contact name; call number and contact name; and
  notification application name, title and text cannot be readable plaintext
  in SQLite. Generate a cryptographically secure local key on first use and
  keep it in Android Keystore-backed secure storage; peer network keys are not
  stored as readable SQLite plaintext. Successful reads display original
  human-readable values. Decryption failures expose a controlled unavailable
  state, never ciphertext as user content.
- Existing plaintext records must migrate without losing readable user data
  when the key is available. The resumable migration runs before normal
  production database use, resumes from its durable checkpoint and is safe to
  retry without duplicates. If the key is unavailable, report a controlled
  failure without irreversibly deleting the only recoverable copy.
- Queue payloads are encrypted before SQLite persistence, decrypted only for
  delivery and re-encrypted for network transport.

## Legacy connection and pairing

- While legacy transport exists, temporary QR pairing and listeners are
  isolated from normal peer transport. Outbound reconnect uses a client-capable
  connection, never replaces an active listener and retries with a bounded
  positive delay. A failed connection is a failed attempt.
- Automatic reconnect or subnet discovery requires a completed remote peer,
  a nonzero port and a non-local address. Pending work is cancelled or
  invalidated when pairing starts, completes or resets, or the network changes.
- Reject self-peer identities and empty, invalid, loopback or local endpoints;
  never persist an unvalidated remote endpoint. Local identity and key
  material must not be mixed with the stored remote peer. Endpoint recovery
  requires expected-identity and authentication checks.
- QR-authorized bootstrap may precede paired identity but is not authenticated
  normal transport; an already paired connection with incomplete identity
  fails closed. Initialize transaction state before each request or response,
  validate writes and use the pending expected remote identity for ACK checks.
  Socket callbacks belong to the socket instance that created them.
- Present only the completed remote peer; never render encrypted ciphertext as
  a device name. Diagnostics distinguish the pairing stages and failures
  without revealing secrets. The socket manager owns its active subscription
  and cancels it on disconnect and dispose.
- Peer metadata and ciphertext are authenticated; both peers prove possession
  of the expected Ed25519 key. Reject old-session and duplicate messages and
  bound frame, JSON, payload, queue, retry and retention resources. Pairing
  binds peer identity, role and key, verifies the identity-derived comparison,
  and persists the peer only after mutual confirmation and acknowledgement.

### Legacy behavior cases

- A scanned QR with the local device's peer identity is rejected without
  creating or replacing a peer row.
- During a pending pairing request or ACK, do not start normal reconnect or
  fallback discovery. Reset or timeout returns to clean unpaired state. A role
  setup record is not a remote peer; completion persists and presents the
  *other* device's identity, address, role and key on each device.
- Discovery creates and persists a missing local self ID before broadcasting;
  broadcasting a remote ID as self is rejected and repaired or stopped.
  A valid authenticated peer's new address replaces the old endpoint and
  invalidates old retries; unexpected identity or key cannot overwrite it.
  A malformed or double-encrypted name uses a safe fallback without exposing
  secrets.
- An unpaired network change or manual reconnect preserves the listener,
  avoids scans and dial attempts, and exposes an unpaired diagnostic. The
  outbound client may coexist with or independently stop a listener according
  to role; selecting a server-mode connection for outbound reconnect must not
  unexpectedly close it. Retry delay remains positive and at most its
  configured maximum; a failed callback is never recorded as connected.
- The active QR secret authorizes unpaired bootstrap long enough to validate
  and present the request, but that socket cannot flush the application queue,
  authenticate normal peer transport or trigger normal reconnect effects.
  A completed peer connection missing required local or remote identity
  material fails closed and cannot downgrade to pairing mode.
  Immediate accept/ACK responses must find initialized transaction state.
  Failed request, accept, ACK or rejection writes terminate the transaction
  without reporting success. A matching transaction ID and scanner identity
  may complete the pending incoming transaction.
- Reject a distinct QR identity whose endpoint belongs to the scanner before
  opening a socket; an incoming claim of a receiver-owned address is not
  persisted and produces a safe diagnostic. A valid non-loopback remote
  endpoint is still subject to identity and transaction validation.
  Display no scannable QR with missing or stale local ID, key or endpoint.
  Completion or error from a replaced socket cannot reset its replacement.
- QR and pairing-response identity data use the displaying device's own ID,
  name, public key and current local endpoint. When a previous remote peer
  exists, its ID or name is not used as local QR identity.
- In legacy pairing, changed peer ID or key rejects the transaction without
  persistence; the comparison covers the shared secret and peer/key identity.
  If the final acknowledgement times out, neither device may persist an
  incomplete paired state.
- Legacy authenticated envelopes bind protocol version, type, ID and timestamp
  to encrypted payload. Tampering with type or timestamp is rejected. Each
  endpoint verifies the other's challenge with the paired Ed25519 public key;
  either invalid identity closes the connection before normal processing.
- Legacy session replay checks reject a previously accepted ID without
  repeating its side effect and reject timestamps outside the configured
  freshness window. Distinct valid IDs and sequence values sharing the same
  timestamp remain eligible. This legacy session window does not replace the
  server relay's offline/out-of-order policy.
- Oversized frames are rejected and the offending connection closed or reset;
  incomplete frames exceeding limits release resources. Queue overflow follows
  its bounded overflow policy, and expired items are removed or marked failed
  according to delivery policy.
- Replacing a socket cancels the prior subscription and old callbacks cannot
  alter the current connection. Disposal cancels the active subscription and
  prevents later callbacks from reaching application handlers. Discovery-log
  updates alone do not rebuild unrelated Settings sections.
