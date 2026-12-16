# ADR 0004 — Device link lifetime

Status: accepted, 2026-12-16, for the 90-day approval validity only. Extends
[ADR 0002](0002-trust-and-delivery.md), which requires expiry and authenticated
refresh checks and does not claim immediate offline revocation.

## Context

A Primary approves a Source link by signing a validity end (`validUntil`) into
the approval. The first slice signed one hour and the server accepted at most
one day. Evidence on commit `9f766c5` showed that an approved link stopped
accepting progress, consent, recipient-key, queue and live SMS calls one hour
after approval, while the Main list still showed it as Active and it still held
a quota slot. No renewal path exists yet, so a paired phone would need to be
paired again every hour.

## Decision

- The client signs approvals for **90 days**, the value in
  `PairingLinkPolicy.approvalValidity` (pairing-core Domain). The user approved
  this value on 2026-12-16.
- The server accepts an approval only when `validUntil` is strictly after the
  server clock and at most **90 days plus 5 minutes** after it
  (`PairingLinkPolicy.acceptsApproval`). The 5-minute margin covers clock skew
  between the Primary device and the server. It adds nothing else.
- Revocation is the control that cuts a link before its end: Main suspension,
  Main or Source removal, Main sign-out, Main transfer and account password
  reset. The server enforces these immediately (tests in
  `ApprovedLinkExpiryEvidenceTest`).
- No renewal is added. A signed renewal is a later slice, to be delivered before
  final acceptance.
- The claim window (three minutes), the message retention (72 hours) and the
  live-envelope limit (30 seconds) are unchanged.

## Security tradeoff

A longer validity widens the window in which a Source that is offline can keep
acting on an authority that the Primary has already revoked. ADR 0002 already
says that revocation reaches an offline Source only on reconnect. Accepting 90
days makes that reconnect-based revocation the main protection. The server
cuts access immediately on revocation. The Source enforces revocation only when
it next reads the server state. The mitigation for a long offline period is
therefore the authenticated reconnect check, not the approval's end date.

## Effect on existing links

- Links approved before this change keep their one-hour signature. The server
  stores `validUntil` from the approval, so these links end one hour after
  approval and fail closed. They are not extended.
- Such a link still counts toward the quota of linked Sources until the Main
  removes it. The user must pair again, then remove the dead link to free the
  slot if the quota is full.
- A new app with an old server fails: the old server refuses a 90-day approval.
  Deploy the server first.

## Not decided

- How the Main presents an expired link. The Main list currently shows the
  server's status, which is Active until the link is removed. The options are
  for the user to decide: add `validUntil` to the device-link response (API
  change), derive the state from a per-link progress request, or leave the state
  as Active.
- Signed renewal, its interval and its rules.
- The default quota of five linked Sources, and whether expired links should
  count toward it.
- Whether signing out the Main should also stop the linked Source from queuing
  messages. Today it stops the Main from reading them only.

## Consequences

- Shared lifetime rules live in one Domain object, so the client and the
  server cannot drift apart.
- Long-lived links depend on revocation working at once on the server, so the
  revocation tests are part of the lifetime contract.
