## T1. Contracts and OpenSpec foundation

- [x] 1.1 Define target server-mediated product boundaries and canonical IDs.
- [x] 1.2 Define cryptographic envelope, replay, pairing, rotation, retention,
  session, audit, API, error, documentation, and 97-screen contracts.
- [x] 1.3 Validate OpenSpec and the documentation manifest.

## T2. Interoperable cryptography

- [x] 2.1 Implement Ed25519, X25519, HKDF-SHA256, AES-256-GCM, RFC 8785, and
  versioned fixture contracts in shared/mobile/server modules.
- [x] 2.2 Add cross-language positive, tamper, canonicalization, and key-version
  interoperability tests.

## T3. Persistence and migrations

- [x] 3.1 Add Flyway migrations and explicit `JdbcTemplate` SQL repositories
  for accounts, devices, public keys, pairing, opaque mailbox,
  acknowledgements, sessions, and append-only audit records.
- [x] 3.2 Add mobile persistence for identities, public-key versions, mailbox
  cursors, encrypted envelopes, eight-day replay records, and history policy.
- [x] 3.3 Test PostgreSQL constraints, concurrent quota transitions, upgrades,
  expiry cleanup, idempotency, and retention boundaries without JPA.

## T4. Identity and device registration

- [x] 4.1 Implement server-generated UUIDv4 users/devices and canonical device
  identity enforcement.
- [x] 4.2 Implement authenticated device registration, one-Main/five-Source
  limits, revocation, and session semantics.
- [x] 4.3 Expose facade-only mobile identity/device flows with tests.

## T5. Server-mediated pairing

- [x] 5.1 Implement five-minute, one-use code issue/redeem/cancel/status APIs.
- [x] 5.2 Implement signed proofs, comparison confirmation, atomic membership,
  terminal state handling, and pairing audit events.
- [ ] 5.3 Add server, mobile, and cross-network integration coverage.

Software pairing evidence: [#126](https://github.com/yildizib/mirror-line/issues/126)
and [PR #152](https://github.com/yildizib/mirror-line/pull/152). Independent-network
physical acceptance, including the camera journey, remains open.

## T6. Key rotation and recovery

- [x] 6.1 Implement 90-day scheduling, manual rotation, emergency rotation, and
  local private-key protection.
- [x] 6.2 Implement dual old/new proof, peer acknowledgements, 24-hour
  activation, 14-day overlap, recovery, and key lifecycle audit events.
- [x] 6.3 Add clocks, offline-peer, revocation, and downgrade-rejection tests.

Software implementation: [PR #143](https://github.com/yildizib/mirror-line/pull/143)
and mobile lifecycle foundations in [PR #148](https://github.com/yildizib/mirror-line/pull/148).

## T7. Security audit and sessions

- [x] 7.1 Implement append-only redacted security events and one-year retention.
- [x] 7.2 Implement active-session, last-login, revoke, and sign-out behavior.
- [x] 7.3 Add authorization, redaction, immutability, and retention tests.

Software implementation: [PR #144](https://github.com/yildizib/mirror-line/pull/144).

## T8. Encrypted relay mailbox

- [x] 8.1 Implement authenticated envelope admission, seven-day opaque mailbox,
  idempotent delivery acknowledgements, and recipient authorization.
- [x] 8.2 Implement mobile envelope send/pull/ack facades without UI direct
  access to base services.
- [x] 8.3 Add signature, replay, expiry, delivery, and ciphertext-only tests.

Software implementation: [PR #146](https://github.com/yildizib/mirror-line/pull/146)
and [PR #148](https://github.com/yildizib/mirror-line/pull/148).
Physical delivery and complete product-flow parity remain unverified.

## T9. Push and scheduled jobs

- [x] 9.1 Implement content-free push wake signals and delivery retry policy.
- [x] 9.2 Implement mailbox, replay, audit, session, and key-overlap jobs.
- [x] 9.3 Test job idempotency, observability, failure recovery, and no-content
  push guarantees.

Software implementation: [PR #147](https://github.com/yildizib/mirror-line/pull/147).
Physical push acceptance remains part of T17.

## T10. Mobile account and session foundations

- [x] 10.1 Implement account, verified-session, device-registration, and
  security-session facade contracts.
- [x] 10.2 Add local state, failure mapping, secure token handling, and tests.

## T11. Mobile pairing and device management foundations

- [x] 11.1 Implement pairing and device facades plus source/main capacity state.
- [x] 11.2 Implement comparison, rejection, expiry, and re-pair recovery state.

## T12. Mobile key and relay foundations

- [x] 12.1 Implement mobile key lifecycle, encrypted outbox/inbox, replay, and
  relay synchronization facades.
- [x] 12.2 Add offline, retry, rotation, and security error state tests.

Software foundations: [PR #148](https://github.com/yildizib/mirror-line/pull/148).
The foreground synthetic test slice in [PR #154](https://github.com/yildizib/mirror-line/pull/154)
does not establish general product-flow parity.

## T13. Mobile security, history, and diagnostics foundations

- [x] 13.1 Implement session, audit, local-history selection, and safe
  diagnostics facade contracts.
- [x] 13.2 Ensure redaction and UI-service boundary tests pass.

Software implementation: [PR #149](https://github.com/yildizib/mirror-line/pull/149).

## T14. Approved mobile UI

- [ ] 14.1 Implement the approved 97-screen flow, including A12-A14, R08, P17,
  SS10, and X09, through UI services only.
- [ ] 14.2 Add widget/integration coverage for success, failure, accessibility,
  Turkish, and English states.

Partial production UI evidence is recorded in
[`STATE_EVIDENCE.md`](../../../apps/mobile/test/acceptance/STATE_EVIDENCE.md)
and [#135](https://github.com/yildizib/mirror-line/issues/135).
Manifest inventory and isolated widget fixtures do not establish complete
production reachability or physical visual/accessibility acceptance.

Local issue progress for [#195](https://github.com/yildizib/mirror-line/issues/195):
[PR #211](https://github.com/yildizib/mirror-line/pull/211) delivered the Source
local-history route. The shared history route also reports local database file
size with independent retry and refresh, covered by EN/TR route tests; physical
acceptance remains open. [PR #212](https://github.com/yildizib/mirror-line/pull/212)
localized Source activation failure and its retry/back actions.
[PR #213](https://github.com/yildizib/mirror-line/pull/213) added reset-link
recovery. Source Settings also has read-only Main information, with loading,
empty, failure/retry, and unknown connection status. The SS03 reliability route
provides battery status and optional auto-start guidance, with fake-platform
route tests; it cannot verify whether auto-start is enabled. Source Settings now
reaches S05 selected apps with loading, empty, search, failure/retry and saved
selection tests. MS02 Main notification preferences has partial production-route
evidence for persisted local alert choices and device permission visibility.
S07 Source forwarding pause has partial production-route evidence for a
persisted timed deadline, manual resume, and suppression of new legacy Source
events before send/queue, with EN/TR and failure/retry tests. Preexisting
queued activity may still arrive, and physical forwarding is unverified.
Complete approved presentation, physical Android/iOS acceptance, full SS01, S08,
other production routes, and T14 remain open. No
dedicated 200% text-scale criterion applies to this #195 slice.

## T15. Legacy LAN/VPN removal

- [ ] 15.1 Remove UDP beacon, subnet scanning, direct TCP/VPN discovery,
  LAN-only pairing payloads, and legacy reconnect paths after parity.
- [ ] 15.2 Migrate or retire legacy records safely and add regression tests.

## T16. Operations and deployment

- [x] 16.1 Add production configuration, health/metrics, backup/restore,
  retention monitoring, and incident runbooks without secrets in source.
- [ ] 16.2 Validate server image, Compose, TLS path, and database operations.

Software and test-environment operations evidence:
[PR #150](https://github.com/yildizib/mirror-line/pull/150). Actual production
deployment and recovery evidence remain open; the image and Compose checks
already pass in CI.

## T17. Acceptance and release evidence

- [ ] 17.1 Run all applicable mobile, server, infrastructure, OpenSpec, and
  Graphify checks.
- [ ] 17.2 Complete physical two-device tests across independent networks,
  pairing, rotation, replay, expiry, recovery, and accessibility flows.
- [ ] 17.3 Reconcile product documentation and obtain review before release.

Latest verified implementation baseline: `99112d771ff5c3a12b960befd611161d8fc45c47`
([PR #176](https://github.com/yildizib/mirror-line/pull/176),
[CI run](https://github.com/yildizib/mirror-line/actions/runs/46255382550)).
All eight CI jobs passed; mobile recorded 932 passed tests, zero skips and
86.38% coverage, with no missing sources. This is software evidence only.
Final gates, physical acceptance and review remain tracked in
[#138](https://github.com/yildizib/mirror-line/issues/138).
