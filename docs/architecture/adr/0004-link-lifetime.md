# ADR 0004 — Device link lifetime

Status: accepted for the 90-day approval validity and the `validUntil` field in
the Main's device-link list. Extends [ADR 0002](0002-trust-and-delivery.md),
which requires that a Source check role, device, grant and validity before
use, and that stale, revoked or mismatched records fail closed. ADR 0002 does
not say how a Source learns about revocation while offline. That statement is
in the [pairing contract](../../features/F-303-device-pairing-authorization/pairing-contract.md),
which says: retain expiry and authenticated refresh checks, and do not claim
immediate offline revocation.

## Context

A Primary approves a Source link by signing a validity end (`validUntil`) into
the approval. The first slice signed one hour and the server accepted at most
one day. Evidence on commit `9f766c5` showed that an approved link stopped
accepting progress, consent, recipient-key, queue and live SMS calls one hour
after approval, while the Main list still showed it as Active. No renewal path
exists, so a paired phone would have to be paired again every hour.

## Decision

- **User decision (2026-12-16):** the client signs approvals for **90 days**,
  the value of `PairingLinkPolicy.approvalValidity` in pairing-core Domain.
- **User decision (2026-12-16):** the device-link list returns `validUntil`
  for each link, so the Main can show an expired link as expired.
- **Product Owner planning choice:** the server accepts an approval only when
  `now < validUntil ≤ now + 90 days + 5 minutes`
  (`PairingLinkPolicy.acceptsApproval`). The 5 minutes covers clock skew between
  the Primary device and the server, because the Primary computes
  `now + 90 days` on its own clock. This margin is not a user decision.
- **Product Owner planning choice:** signed renewal is a later slice, to be
  delivered before final acceptance. This ADR adds no renewal.
- The claim window (three minutes), the message retention (72 hours) and the
  live-envelope limit (30 seconds) are unchanged.

### What cuts a link, verified against code and tests

| Action | Effect on the link | Source operations after it |
| --- | --- | --- |
| Main suspends the link | Status Suspended. Reversible by Main resume. | Refused: consent update, recipient-key registration and lookup, queue send and fetch, live SMS. |
| Main removes the link | Status Removed. Terminal. The link leaves the list and frees its quota slot. | Refused, as above. |
| Source removes its own link | Status Removed. Terminal. | Refused, as above. |
| Main resets the password (`reset-password`) | Authority generation +1; Main sessions deleted. The link is dead. A new pairing is required. | Refused, as above. |
| Account deletion (`delete/confirm`) | Authority generation +1; sessions revoked. The link is dead. | Refused, as above. |
| Account recovery (`recover/confirm`) | Authority generation +1 again; sessions deleted. Old links stay dead. | Refused, as above. |
| Main signs out (`DELETE /accounts/session`) | Ends that Main session only. Status and generation unchanged. | Not refused. The Source can still queue, update consent, register keys and poll live SMS. Signing in again restores the Main's reads, including queued messages that have not expired. |
| Main transfer | The old Main's sessions are revoked. The link stays and is served to the new Main. | Old Main refused. The new Main registers its recipient key, then reads the link. Messages keyed to the old Main's key stay hidden. |
| Password change (`change-password`) | Generation unchanged. The Main session is revoked: session 401, refresh 401, queue read 403 (tested). | Links stay in place and keep working (tested). |
| Email change (`change-email`) | Generation unchanged. The Main session is revoked: session 401 (tested). | Links stay in place and keep working (tested). |

Tests that establish these rows, in `ApprovedLinkExpiryEvidenceTest` unless
noted: `a validly signed consent is refused after suspension, removal and
password reset`; `account deletion refuses every Source operation and recovery
does not restore the dead link`; `Main sign-out leaves Source operations
working, and signing in again restores the queued messages`; `Main transfer
leaves the link with the new Main, and messages keyed to the old Main stay
hidden`; `password change confirmation revokes the Main session and keeps the link
working for the Source`; `email change confirmation revokes the Main session and
keeps the link working for the Source`; `suspension stops updates and removal cannot be reversed` in
`MirrorLineServerTest`. Suspension, removal and password reset at 89 days are
covered by the tests whose names start with `Main suspension`, `Main removal`
and `password reset`.

## Security tradeoff

With a one-hour validity, a lost or stolen phone that nobody revoked stopped
working within an hour. With 90 days it keeps working for up to 90 days unless
someone revokes it. The server enforces revocation immediately. The offline
Source enforces it only when it next reconnects and reads the server state.

- **Stolen unlocked Main.** The thief holds a signed-in session. They can read
  queued messages that have not expired, read calls, notifications and status
  within the consent, send SMS and reply from the Source's number while the
  Source app is in the foreground, suspend or remove links, and sign out. The
  owner's remote remedy is a password reset, which kills every link and the
  Main session. Sources must then be paired again.
- **Stolen unlocked Source.** The thief holds the Source's credential and keys.
  They can keep sending through the link until the Main suspends or removes it,
  feed false messages to the Main, and receive the SMS text that the Main sends
  through it. If the Main is available, the owner suspends or removes the link
  from it. If the Main is also lost, use the password reset above.
- **Lost Main.** Its sessions keep reading until a password reset is made. The
  password reset is the only remote remedy listed in the table. Sources must
  then be paired again.

Password change and email change revoke the Main session but do not cut links.
Sign-out ends only the Main session that the owner signed out.
The Source keeps sending in the meantime. Sign-in again from the same
installation restores the Main's reads. Sign-in from a different installation
does not: the server checks the installation that owns the pairing. A new
installation gets the links only through transfer.

## Effect on existing links and clients

- **Links approved before this change** keep their one-hour signature. The
  server stores `validUntil` from the approval, so they end one hour after
  approval and fail closed. They are not extended. The Main shows them as
  expired once the new list is installed.
- **A dead link still counts toward the quota** until the Main removes it. With
  a full quota, remove the dead link before pairing again. Otherwise the new
  approval is refused.
- **Old app with new server.** Accepted. The old app signs a one-hour approval,
  the server accepts it, and the link lasts one hour as before. The old app
  ignores the new `validUntil` field.
- **New app with old server.** Fails. The old server refuses the 90-day
  approval. Deploy the server first.

## Not decided

- Signed renewal, its interval and its rules.
- The default quota of five linked Sources, and whether expired links should
  count toward it.
- Whether signing out the Main should also stop the linked Source from queuing
  messages. Today it does not.
- Whether messages queued before a suspension should become visible again after
  resume. Today they stay hidden, because the queue binds each message to the
  link's lifecycle revision.

## Consequences

- Shared lifetime rules live in one Domain object, so the client and the
  server cannot drift apart.
- Long-lived links depend on revocation working at once on the server, so the
  revocation tests are part of the lifetime contract.
