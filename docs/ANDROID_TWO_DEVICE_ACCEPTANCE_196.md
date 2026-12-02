# Two-Android relay acceptance protocol — #196

**Status: PENDING — not executed.** No physical Android devices were attached
when this template was prepared. Automated tests, emulators, a mock push, and
this document do not establish physical-device acceptance or complete #196.
Record each observation below; use **PASS**, **FAIL**, **BLOCKED**, or **NOT
RUN**. Do not infer success from permission grants, a server send, or a push.

## Setup and evidence

Use two distinct physical Android phones: **Main** and **Source**, on independent
networks (for example, separate cellular connections). Confirm neither uses a
shared LAN, hotspot, VPN tunnel, or USB network path. Both must reach the same
explicitly identified test deployment; do not use production accounts or real
private notifications. Obtain an approved test account, disposable test
notification app, and a reviewer-approved way to observe server mailbox/ACK
and key lifecycle events. Do not print or attach passwords, tokens, QR codes,
keys, notification contents, raw identifiers, IP addresses, or log dumps.
Use neutral aliases and redact screenshots before sharing. Use a harmless,
unique test notification label recorded only in the private test setup.

| Field | Record |
| --- | --- |
| Date/time and timezone; operator | PENDING |
| Main / Source alias, Android version, manufacturer | PENDING |
| App build/commit on each; server build/environment alias | PENDING |
| Independent network types and isolation verified | PENDING |
| Test account alias; test app alias; permissions and consent | PENDING |
| Evidence links (redacted), observer, deviations | PENDING |

Run against a known test deployment and record unavailable controls or missing
instrumentation as **BLOCKED**. A simulated server fault or push is acceptable
only when labeled explicitly; it is not physical network or production push
proof. Record UTC timestamps and redacted correlation aliases for each action
and server observation so the same event can be traced without its content.

## Procedure and evidence log

| # | Action and expected observation | Result / timestamp / redacted evidence |
| --- | --- | --- |
| 1 | Sign in/enroll Main and Source with the intended roles. On separate networks, complete server pairing by **real camera QR**; compare the displayed codes on both phones and explicitly confirm on each. Verify success and trusted peer on both sides. Do not capture the QR or comparison code. | PENDING |
| 2 | In a separate fresh pairing cycle, use **manual code entry** instead of the camera; compare and confirm on both phones. Record how the first association was safely removed and the phones re-enrolled if required. Do not treat merely typing a code as completed trust. | PENDING |
| 3 | On Source explicitly grant Android notification-listener access, select only the disposable app, and start the foreground relay while online. Confirm permission status separately from forwarding status. Keep the relay screen in the foreground for the active lease. | PENDING |
| 4 | Disconnect Source from its network without backgrounding the relay screen. Generate one **actual Android notification** from the selected app. Observe the encrypted waiting state; verify from approved redacted storage evidence that the queued envelope is durable ciphertext with no title/body in plaintext. If network controls background the app or the build does not support this arrangement, mark blocked and record why. | PENDING |
| 5 | Restore Source network while the consent lease remains current. Use the explicit Retry action. Correlate the same redacted message alias with server acceptance and Main pull. On Main explicitly Check and verify exactly one persisted notification in the feed. A Source send or server ACK alone is not Main delivery. | PENDING |
| 6 | With a controlled test-server/proxy fault, lose the POST response and separately lose the Main ACK response after server acceptance. Retry using the same envelope identity; verify server idempotence, Main durable single-item result and no duplicate on another Check. If fault injection or ACK observation is unavailable, mark this row blocked; do not infer it from a normal retry. | PENDING |
| 7 | Restart the applicable app/process at the points supported by the build: after local staging and after Main persistence/uncertain ACK. Record exact timing, consent and account state, and verify the documented current-build cleanup/recovery policy; no implicit consent, cross-account send, or duplicate. Reopen Main and confirm the previously persisted item remains visible. Report a mismatch rather than assuming that a foreground lease survives restart. | PENDING |
| 8 | Exercise Stop/Back/background while a notification is held and during a controlled in-flight attempt. Confirm consent is withdrawn, no later automatic send occurs, and local cleanup outcome is visible/verified. A message already accepted by the server cannot be recalled; distinguish that from a discarded unsent envelope. | PENDING |
| 9 | Using the approved key lifecycle controls and test deployment, perform normal rotation and peer acknowledgment; verify trust after restart and successful delivery only when permitted. Exercise revoked/unpaired and recovery-required cases: old/revoked peer must not receive new content, recovery must require its explicit verification, and unrelated account/history must remain intact. If an action or observable is not available on-device, mark that subcase blocked rather than substituting an API fixture. | PENDING |
| 10 | If a content-free push substitute is available, record provider type and verify it carries no notification title/body; confirm Main still obtains content only by authenticated pull. Mark mock/no-op push as simulated. Real FCM credentials, deployment, delivery and association provisioning belong to #197 and require separate production evidence. | PENDING |

## Outcome

- Overall physical acceptance: **PENDING**
- Passed rows and evidence: PENDING
- Failed, blocked, or not-run rows with reasons: PENDING
- Build, environment, dates and observer: PENDING
- Follow-up issue links and retest: PENDING

Only mark the overall result passed after all applicable rows are independently
observed and reviewed. Do not close #196 or retire the legacy transport based
on this template or on a partial run.
