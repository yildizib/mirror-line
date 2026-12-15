# F-309 — Android SMS

[#309](https://github.com/yildizib/mirror-line/issues/309) ·
[Phase 4 delivery](../F-306-encrypted-delivery/plan.md) ·
[ADR 0002](../../architecture/adr/0002-trust-and-delivery.md) ·
[Quality profile](../../quality-profile.md)

Implement classic Android SMS from Source to Primary, with separate online
actions. The accepted Phase 4 event queue remains event-only. Live FCM
[#307](https://github.com/yildizib/mirror-line/issues/307), actual carrier
verification, physical devices and Apple/Desktop targets are outside this
slice.

| Task | Depends on | Acceptance |
| --- | --- | --- |
| S1 Android feasibility | Phase 4 | Establish SMS receive, subscription identity, send callbacks and notification reply behavior on isolated emulator fixtures. Record denied runtime permissions, platform role and distribution constraints; use deterministic fixtures for SIM changes and unavailable carrier callbacks. |
| S2 Contract and authorization | S1 | Versioned SMS payload and conversation identity keyed by Source, SIM and normalized number. View, reply and new-send grants are independent and per SIM. Reject mismatched category, revoked permission and stale SIM credentials. |
| S3 Incoming SMS | S2 | Inject an SMS through the Android Source, persist its sealed event before upload, and durably commit protected SMS history on Primary before ACK. Repeat delivery and process restart preserve one message; PostgreSQL never stores the plaintext. |
| S4 Conversations and privacy | S3 | Unified conversation list, Source/SIM filters, encrypted local search and retention, sender-only default, read state and local encrypted drafts. Mirror read state without changing the Source's original SMS. |
| S5 Online reply and new SMS | S2, S3 | Reply uses the originating active SIM; new SMS chooses an authorized SIM and one recipient. Source computes multipart length through Android. Recheck permission and SIM immediately before send. Store operation status separately from delivery ACK; an uncertain result is queried by ID and never automatically resent. Offline commands are not queued. |
| S6 Notification reply and integration | S4, S5 | Apply the same permission, device-lock, reachability and SIM checks to supported Android notification replies. An invalid or expired action has no side effect; clear a draft only after success. |
| S7 Exact-candidate acceptance | S6 | Run the detached local gate, two-emulator critical walkthroughs and failure fixtures, then retain evidence before scoped cleanup. |

## Engineering boundaries

Keep SMS identity, consent and state transitions in Pure Kotlin. Keep
Android broadcasts, subscriptions, multipart sizing and sending outside
the core. Reuse the Phase 4 envelope, recipient directory and event
queue; existing synthetic status storage is not a place for plaintext
SMS. Carrier delivery, local send result and transport ACK are distinct.

## S1 emulator feasibility

Self-verification used fresh API 37 AVDs `MirrorLineSmsS1` and
`MirrorLineSmsS1Peer`, a standalone debug APK targeting API 36, and
only synthetic data. The probe declared `RECEIVE_SMS`, `SEND_SMS`,
`READ_PHONE_STATE` and `POST_NOTIFICATIONS`; it was not the default SMS
handler. No SMS permissions were added to MirrorLine's application.

| Check | Observed |
| --- | --- |
| Before runtime grants | `ROLE_SMS` available but not held. No active subscription was exposed, Unicode multipart sizing and the send call were denied, and an injected SMS did not reach the probe. The empty subscription list does not establish that the device has no SIM. |
| After grants | Both AVDs reported one active subscription (`1`, slot `0`). Android split the Unicode sample with Turkish characters and emoji into five parts. A new injected SMS reached the Source as one part with subscription `1`. |
| Emulator send | The Source submitted to the test emulator number on subscription `1` and received both sent and delivery callbacks with `RESULT_OK`. The peer probe did not observe that SMS; callbacks demonstrate platform plumbing only and do not prove peer or carrier receipt. |
| Notification reply | Android's notification shade exposed the local `RemoteInput` action. Sending the synthetic 11-character reply invoked the probe callback; the reply handler did not send an SMS. |

The restricted SMS runtime permissions were granted in the test
installation via `adb pm grant`. This does not establish Play Store
distribution eligibility or availability on other devices. Treat missing
permissions, subscription identity and unavailable callbacks as explicit
states. For Phase 5 acceptance use deterministic fixtures for dual-SIM,
SIM replacement and unknown or missing carrier results. Do not infer
success from a transport ACK or assume the emulator's delivery callback
establishes physical receipt.

The local Git evidence archive `qa-evidence/309-s1-android-sms/` holds
the standalone source and manifest, filtered logs and the APK
(`4087204a9f7e4d2b2d5eb2a3b7a90766097801e97e69bf2d913cd8db0c67a847`).
The APK was built with Android 37 SDK tools and verified by `apksigner`.

## S2 SMS contract and authorization

The Pure Kotlin contract separates Source category consent, SIM-slot
grants and the current SIM activation. A slot keeps its grants across a
replacement while the old activation cannot be used. Recipient access
also requires current link authority and, for Companion, its own grant.
The conversation key uses the authenticated sender, SIM activation and
normalized or preserved address. A hidden address cannot group unrelated
messages into a single conversation.

The SMS v1 plaintext JSON body contains `kind`, `version`, `sim` (`slot`
and `activationId`), `peerAddress`, `direction`, `occurredAt` and `body`.
It is accepted only under an event envelope signed for `view-sms`.
Android tests exercise Turkish and emoji text, explicit hidden addresses,
malformed wire data and mismatched versions, categories and purposes.

Self-verification passed `ktlintCheck`, `detekt`, pairing-core JVM and
Kover gates, Android debug and test APK assembly, and both targeted
API 37 instrumentation tests. All 30 pairing-core JVM tests passed,
including five SMS domain regressions; the two new domain files had
41/41 measured executable lines covered. Instrumentation output remains
in the local S1 archive. The Android intake, grant persistence, event
queue wiring and protected Primary history are S3 work.

## S3 protected Primary inbox checkpoint

Primary sync checks the live signed category consent, verifies and
decrypts the envelope, and accepts SMS only when its payload matches
`view-sms`. Primary stores the SMS JSON encrypted with Android Keystore
AES-GCM, authenticated against scope, message ID and signed-envelope
fingerprint. Identical replay retains the first receipt; a conflicting
fingerprint does not overwrite it. ACK follows successful storage.

Self-verification used two paired API 37 AVDs and isolated PostgreSQL.
Source granted only `view-sms`. The Source instrumentation fixture
verified the live Primary binding, signed and sealed a synthetic SMS and
submitted it to the real event queue. PostgreSQL showed one pending
envelope with neither the address nor the message body in plaintext.

A temporary PostgreSQL trigger rejected the ACK. After force-stop,
Primary's SQLite already contained one protected receipt for the message
and the server still had no ACK. Removing the trigger and syncing after
restart left that receipt byte-for-byte unchanged and stored one ACK.
The temporary trigger and function were removed. Android instrumentation
also verified detection of a conflicting fingerprint and a changed
encryption scope. The default run passed eight tests and skipped the
two externally orchestrated fixtures as expected.

`ktlintCheck`, `detekt`, both affected Kover gates, 30 pairing-core and
26 server JVM tests, and Android debug and instrumentation APK assembly
passed. The live fixture and instrumentation logs are archived locally
with the S1 evidence.

This checkpoint covers the protected Primary receive path. Source
broadcast intake, persistent per-slot consent and production Source
outbox wiring still need to be delivered; the instrumented Source does
not replace them.

## S3 Android Source intake acceptance

The Android debug app receives the protected `SMS_RECEIVED` broadcast,
matches its subscription against a single identifiable active line, and
uses an explicit default-off View SMS grant for that slot. The grant
persists across process restart and is bound to verified consent and link
revisions. A changed SIM activation invalidates queued work for the old
SIM. Android runtime permission and signed Source category consent are
independent of the slot grant. Restricted permissions and the receiver
are declared only in the debug manifest.

Capture commits a Keystore AES-GCM protected event before any network
request. The Source's **Sync encrypted SMS** action verifies live
authority and the Primary recipient binding, seals the pending event,
and commits the envelope before submitting it to the existing queue.
Retries reuse the stored envelope and message ID. Slot revocation clears
pending payloads; Source unlink clears the outbox and its key.

Self-verification on two paired API 37 emulators used `adb emu sms send`.
No event was captured with `RECEIVE_SMS` denied or with no slot grant.
The permitted SMS produced one protected Source outbox row and no server
event before sync. A temporary PostgreSQL insert trigger forced upload
failure; after a Source force-stop and restart, retry uploaded the exact
persisted envelope. Neither the sender nor the body appeared in the
outbox database bytes or PostgreSQL envelope. A temporary ACK trigger
confirmed that Primary had one protected receipt before ACK; a Primary
force-stop and redelivery kept that receipt byte-for-byte and produced
one queue row and one ACK for the real SMS. Both triggers were removed.

`ktlintCheck`, `detekt`, 30 pairing-core and 26 server JVM tests, both
Kover gates, both debug APK builds and release manifest processing passed.
The default Android instrumentation run passed nine tests, including
the outbox reopen, replay, SIM replacement and revocation regression;
the two externally orchestrated fixtures were skipped. Reproduction script
and logs are retained in the local S1 evidence archive. Physical carrier
and restricted-permission distribution acceptance remain outside this
emulator checkpoint.

## S4 Primary conversation list checkpoint

Primary opens **SMS conversations** from its signed-in home. It checks
live link authority and signed `view-sms` consent before reading local
history. Receipt queries are scoped to the current account, Primary
device and generation, pairing challenge, and Source. Existing S3
receipts are read in place and authenticated with their original AES-GCM
context; no plaintext history cache or schema migration is introduced.

Conversations group incoming and outgoing history by authenticated Source,
SIM activation and peer. Unknown senders stay separate. Source and SIM
filters work independently and in combination; SIM labels distinguish
different activations even when the slot is the same. The default list
shows the sender and routing labels; SMS bodies are absent from the list
model and UI.

The multi-Source/multi-SIM Android regression reopened protected SQLite
fixtures, excluded another account's receipt, checked filter intersection
and empty results, and verified that the message body was absent from the
UI. The normal Primary route on the paired API 37 emulator reopened the
real S3 receipt after a process restart, applied both filter selections,
showed the sender, and omitted the message body. The local S1 evidence
archive retains the S4 walkthrough script and both Android logs.

Self-verification passed `ktlintCheck`, `detekt`, both affected JVM Kover
gates, 31 pairing-core and 26 server JVM tests, and both Android debug
APK builds. The default Android run passed ten tests and skipped two
external fixtures. The conversation grouping file covered 26/26 JVM
lines and 6/6 branches; JVM Kover does not measure the Android UI.

The list currently needs a reachable server to authorize reads.

## S4 Local SMS search

After live authorization when opening the history, Primary searches only
the same scoped, authenticated local receipts. The query and decrypted
text stay in memory; there is no plaintext search index or server search
request. Search matches stored sender addresses and message bodies
case-insensitively, including older messages in a conversation. Results
keep their conversation identity and the sender-only view. Source and SIM
filters intersect with the matches and remain selected while typing.

On the paired API 37 Primary, the normal history screen found the real
S3 receipt by a body term with both filters selected, kept the body
hidden, and showed an empty result for a missing term. The walkthrough
and output are retained in the local S1 evidence archive.

Android instrumentation searched protected SQLite fixtures across two
Sources and two SIMs. It verified the filter intersection, number
matching, and the absence of results for a body term present only in a
different account. The default run passed 11 tests and skipped two
external fixtures. Self-verification also passed lint, Detekt, 32
pairing-core and 26 server JVM tests, both Kover gates, and both Android
debug APK builds. The grouping/search file covered 30/30 JVM lines and
14/14 branches.

## S4 Local SMS retention

V1 decisions 038–040 set device-local retention to 90 days by default,
with 7, 30, 90, 365 days or forever selectable under **SMS retention**.
Primary applies an inclusive cutoff to the authenticated SMS timestamp
on receipt, history load and search. Loading or searching authorized
history automatically clears expired encrypted payloads before grouping
or matching, including receipts already in the original database schema.
It keeps the scoped message ID and signed-envelope fingerprint to prevent
redelivery from reviving expired content. The setting is persisted locally.
Cleanup does not modify the Source's original messages and is not
scheduled while the app is closed.

In the normal Primary UI on the paired API 37 emulator, a 91-day-old
protected fixture was absent from the list and body search and its
SQLite payload was cleared. A one-day-old fixture remained listed and
searchable after a process force-stop and restart; its encrypted
receipt was byte-identical. The walkthrough and logs are retained in
the local S1 evidence archive; fixture rows were removed afterward.

The Android retention regression verified the exact cutoff on reopening
the inbox, local setting persistence, and that relaxing the policy or
replaying the same receipt does not resurrect a cleared payload. The
default Android run passed 12 tests and skipped three opt-in fixtures.
Self-verification passed lint, Detekt, 33 pairing-core and 26 server JVM
tests, both Kover gates, both Android debug APK builds and server
`bootJar`. The retention rule covered 10/10 JVM lines and 4/4 branches.

## S4 Primary local SMS read state

Primary shows unread status for conversations with unread incoming
receipts. **Mark as read** updates the currently displayed conversation
snapshot within its verified history scopes. A newer receipt that arrives
after that snapshot is still unread. SQLite adds a local read flag to
existing protected receipts without rewriting ciphertext; replay and
ACK handling do not reset the flag. Search and filters use the same
persisted state.

This checkpoint covers local Primary state under decision 060. Marking a
receipt read does not write to the Source SMS provider. The Companion
fixture for the same decision is recorded below.

On the two paired API 37 emulators, the real S3 SMS changed from Unread
to Read in the normal Primary UI and stayed Read after force-stop and
restart. A read-only `content://sms/inbox` query on Source returned the
identical native row before the change, afterward, and after restart.
The original Source SMS retained `read=0`. The walkthrough and logs are
retained in the local S1 evidence archive.

Android instrumentation recreated the v1 receipt schema, migrated it in
place, and verified that another account and a receipt outside the
selected snapshot remained unread. Reopen and replay preserved the read
flag and original encrypted payload. The default Android suite passed
13 tests and skipped three opt-in fixtures. Lint, Detekt, 33 pairing-core
and 26 server JVM tests, both Kover gates, both Android APK builds and
server `bootJar` passed. The conversation projection file covered 33/33
JVM lines and 18/18 branches.

## S4 Primary local encrypted SMS drafts

Primary now offers **Edit SMS draft** for conversations with a known
peer and an unambiguous verified Source scope. It automatically commits
edits locally and shows a **Draft** label in the conversation list
without showing the text. The Android store protects the draft using
Keystore AES-GCM, authenticating the account/device/generation/link
scope, Source, SIM activation, and peer address. The stored lookup key
is an opaque digest of that identity. Clearing the editor deletes only
that conversation's draft.

This implements the local part of decision 069. Drafts have no server
sync. Clearing a draft after a successful SMS action will be connected
when S5 adds the online send/reply flow.

On the paired API 37 Primary, the editor autosaved a draft and the
on-disk preference held ciphertext. After force-stop/restart, a second
conversation had an empty editor. The original conversation showed only
its **Draft** label in the list and restored the exact text when its editor
opened. The synthetic draft was cleared afterward. The walkthrough and
logs are retained in the local S1 evidence archive.

Android instrumentation verified reopen with Unicode and whitespace
preserved, peer/SIM/Source/account isolation, removal of only the open
conversation's draft, and rejection of ciphertext copied to another
conversation. The default run passed 15 tests and skipped three opt-in
fixtures. Lint, Detekt, 33 pairing-core and 26 server JVM tests, both
Kover gates, both Android APK builds and server `bootJar` passed. JVM
Kover does not measure the Android draft store or Compose editor.

## S4 Primary SMS contact-name search

Primary can match the device address book's display names in local SMS
search (decision 064). **Allow contact-name search** requests Android's
read-only contacts permission from the history screen. Without access,
sender-address and message-body search still work. The Android adapter
only looks up known phone numbers from retained receipts in the verified
account and Source scopes. Names are matched case-insensitively on the
device and are not written to the history store or sent to the server.
Source and SIM filters intersect with the name matches. The conversation
list keeps its sender-only projection.

This covers lookup in Primary's own address book. Including names from
the Source address book in the encrypted SMS event (decision 053) and
remote contact lookup (decisions 055–056) are separate.

The paired API 37 Primary produced no name match before contacts access.
After the OS permission grant, the normal history UI found the real S3
SMS by a synthetic device contact name with Source and SIM both selected
and kept its body hidden. The walkthrough restored the original contacts
permission and removed the synthetic contact.

Lint, Detekt, 33 pairing-core and 26 server JVM tests, both Kover gates,
both Android debug APK builds and server `bootJar` passed. The default
Android run passed 15 tests and skipped four opt-in fixtures. The
conversation projection covered 36/36 JVM lines and 20/20 branches.

The opt-in Android regression passed separately with real Contacts
Provider entries and protected receipts spanning two Sources, two SIMs,
and another account. A shared contact-name query respected the Source/SIM
intersection, and a name belonging only to the other account returned
no result. The test and paired walkthrough logs are retained in the local
S1 evidence archive.

## S4 Primary SMS privacy modes

Decision 062 defines three device-local modes. **Sender only** is the
default and keeps the existing sender and routing labels without a
message preview. **Sender and content** additionally projects the latest
SMS body for each authorized conversation. **New SMS only** projects
just the number of unread incoming receipts; no conversation identities,
bodies, search, Source/SIM filters, read actions, or draft controls are
shown. A pending settings change clears the list until the new privacy
projection is available.

The preference is persisted on the Primary. The verified account and
Source scopes and local retention rules apply before projection. No SMS
is reclassified or changed on the Source. Sender-only retains authorized
local search without displaying message text, and New SMS only does not
run name or body search.

The paired API 37 Primary showed the real S3 sender without the body
under the default. Switching to Sender and content revealed the body.
New SMS only hid the sender, body, routing labels, search and draft
controls and stayed selected after force-stop/restart. Restoring Sender
only and restarting hid the body again. The walkthrough and logs are
retained in the local S1 evidence archive.

Android instrumentation verified sender-only default, preview opt-in,
mode persistence, and that new-only counts only unread incoming
receipts in the selected account scope. The default Android run passed
16 tests and skipped four opt-in fixtures. Lint, Detekt, 33 pairing-core
and 26 server JVM tests, both Kover gates, both Android debug APK builds
and server `bootJar` passed. Conversation projection covered 41/41 JVM
lines and 26/26 branches; the privacy enum covered 5/5 JVM lines.

## S4 Companion SMS read-state fixture

Primary seals a separate read marker for an authorized Companion with
the existing signed HPKE event envelope. The marker identifies the
Source, pairing challenge, and original SMS receipt. It carries no
sender address or body. The Companion verifies the sender, recipient,
generation, expiry, current provisioned grant, and Source consent
before applying the marker to the matching protected local receipt.
Applying the marker twice preserves the receipt and its payload.

Self-verification on three isolated API 37 emulators used a newly
approved Source link because the original S3 test link had expired. A
new native SMS traveled through the encrypted queue, was acknowledged,
and was marked Read in the Primary UI. The six instrumentation stages
(`smsPrimary`, `companion`, `smsForward`, `smsSeed`, `smsReceive`, and
`smsReplay`) passed. The Companion received the same SMS as unread,
changed it to read, and still showed read before replay after force-stop.
The fixture rejected missing, suspended, stale, and expired authority,
absent consent, tampered ciphertext, and an unrelated challenge. The
new and original S3 native Source rows were compared before and after
synchronization and replay; both were identical and retained `read=0`.

The fixture provisions trust and moves envelopes through the isolated
ADB harness. Production Companion enrollment and server routing are
not available. The walkthrough and instrumentation logs are retained in
`.git/qa-evidence/309-s1-android-sms/`. Lint, Detekt, 34 pairing-core and
26 server JVM tests, both Kover gates, both Android debug APK builds,
and server `bootJar` passed. The standard Android run passed 16 tests
and skipped four opt-in fixtures.

## S5 online SMS action integration sequence

1. Define the versioned, signed SMS action and status contracts around
   one `operationId`. Keep Reply and Send grants separate, bind a reply
   to its originating Source and SIM activation, and verify all requests
   again on Source before invoking Android.
2. Connect an online-only action route to a reachable Source. Keep it
   outside the event queue. Persist the Source operation claim before
   SMS submission and recover its status by ID; a lost or uncertain
   result must never trigger automatic resubmission.
3. Wire Source multipart sizing, the Primary reply and new-SMS flows,
   and draft removal on confirmed success. Verify denied consent,
   SIM replacement, offline Source, and a lost result before S6.

### S5 command and status contract checkpoint

The versioned Android JSON contract uses signed `Action` envelopes for
commands and status lookups, and `ActionResult` for Source reports. A
lookup has a distinct payload kind and carries the same operation
reference without an SMS destination or body. The reference binds the
operation ID to the Source, Primary, link challenge, authority
generation, and Reply or Send category. Primary recovery only invokes
lookup and rejects a report for another operation.

Source rechecks category consent, the slot grant, and current SIM
activation immediately before calling the sender. A reply resolves the
recipient from the original Source receipt; a new SMS accepts one
numeric destination. The SQLite operation store claims an operation
before dispatch, scopes lookups to the authorized category, and
preserves a stable result across database reopen. It stores an opaque
operation key, permission category, and status, separate from delivery
ACKs, and does not persist the command body or recipient.

Self-verification in the loopback fixture produced one POST and three
GETs for the same operation ID after a lost response, with one synthetic
effect. An offline attempt followed by reconnect produced one GET, zero
POSTs, and zero effects. JVM tests exercised grant separation, SIM and
consent changes after claim, invalid reply origins, and conflicting
operation IDs. Android tests sealed and reopened a signed HPKE request,
checked JSON category and expiry handling, and reopened the Source
operation store to verify that pending or uncertain operations cannot
dispatch again.

Lint, Detekt, 44 pairing-core and 26 server JVM tests, both Kover
gates, server `bootJar`, and both Android debug APK builds passed.
The isolated API 37 run passed 22 tests, with four opt-in fixtures
skipped. JVM coverage for the three new production Kotlin files was
98/98 lines and 90/93 branches; JVM Kover does not measure the Android
codec or SQLite adapter. Logs are retained in the local S1 evidence
archive as `s5-contract-gate-final.log` and
`s5-contract-instrumentation-final.log`.

### S5 authenticated live Source route

`/api/v1/delivery/sms-live/{challenge}` exchanges signed HPKE envelopes
only when that Source has an outstanding authenticated receive
request. The server checks the active link, current authority
generation, consent revision, action category, and both registered
device keys. It pairs that particular receive request with one
Primary response and holds the response handles for at most four
seconds. There is no command inbox to drain on reconnect. The
existing event queue still rejects action envelopes.

An authenticated submit with no eligible receiver returns `503` with
`MirrorLine-Live-SMS: no-receiver`. A result timeout after handoff
leaves the result unknown to Primary, which can query the same
operation ID. A Source result must match the live exchange and action
category; Primary separately verifies the signed operation reference.
This in-process route runs on the existing single server instance;
both requests must reach that instance.

The Android transport sends a command once, refreshes the Source's
verified link after receiving it, and calls the SMS action or lookup
handler based on the decrypted payload. The authenticated route
checkpoint used a synthetic sender. The platform sender is verified
separately below.

Server HTTP integration verified a `503` for offline submission and
`204` with an empty body when Source next connected. A separate
authenticated exchange returned the exact signed Source report.
The server rejected an unauthorized listener, a wrong signature, an
ungranted Reply command, and an unrelated or completed result
exchange. Both live tests verified that the event queue stayed empty.

On the paired API 37 Source and Primary, six opt-in stages passed
(`prepare`, `offline`, `idle`, `serve`, `recover`, `restore`). They
used real Android signing and HPKE with the isolated Spring/PostgreSQL
service. After reconnect, the Primary's signed lookup for the same
operation ID returned `Unknown`. The Source sender was never called;
the delivery queue count was unchanged. The fixture restored the
original Source permission set.

Lint, Detekt, 44 pairing-core and 28 server JVM tests, both Kover
gates, server `bootJar`, and both Android debug APK builds passed.
The default Android suite passed 22 tests and skipped five opt-in
fixtures. The three new server route files covered 88/88 JVM lines
and 51/77 branches. JVM Kover does not measure the Android transport.
Logs are retained in the local S1 evidence archive as
`s5-live-gate-final.log`, `s5-live-walkthrough.log`, and
`s5-live-instrumentation.log`.

### S5 Android multipart send checkpoint

The live Source handler uses Android's `SmsManager` for the requested
active subscription. It checks the current SIM activation and the
separate Send or Reply slot grant immediately before dispatch. View
permission cannot authorize sending. The Android platform divides the
message and reports a sent result per part. The Source durably records
the expected parts before submission and marks the operation `Sent`
only after all distinct parts report success. An explicit failure
among completed parts records `Failed`; duplicate callbacks do not
change a part's first recorded result. No callback or status lookup
causes a second submission.

The part callback uses an explicit immutable one-shot intent targeting
a non-exported receiver. Both that receiver and `SEND_SMS` are confined
to the debug manifest. The callback state contains only the opaque
operation key, part number, and outcome. The version-2 outbox and
operation-store schemas add tables without rewriting existing records.

On the isolated paired API 37 emulators, a live command with valid
Source consent but no Send grant for the requesting SIM was rejected
before an operation claim or platform submission. With the local slot
grant, the Primary submitted a Unicode SMS through the authenticated
live route. Android split it into six parts, all six sent callbacks
reported success, and the Source's native sent provider contained one
matching SMS. No matching SMS was observed in the peer inbox. This
verifies platform submission and sent results, not network delivery.
The first lookup was unavailable. A later lookup on a reopened
Source database returned `Sent` for the same operation ID, without
resubmitting; the native sent-provider count stayed at one. The
walkthrough restored the original Source consent, removed the test
slot grant, and revoked the temporary Android permission.

Lint, Detekt, 44 pairing-core and 28 server JVM tests, both Kover
gates, server `bootJar`, both Android debug APK builds, and release
manifest processing passed. The default Android suite passed 24
tests and skipped five opt-in fixtures, including the paired
walkthrough. Android instrumentation verified callback aggregation,
no overwrite by duplicate callbacks, and persistence across reopen.
Android code is outside JVM Kover measurement. The local S1 evidence
archive retains `s5-multipart-gate-final.log`,
`s5-multipart-instrumentation.log`, `s5-multipart-walkthrough.log`,
and `s5-multipart-recovery.log`.

### S5 foreground Source listener

The verified Source sharing screen starts live SMS receive windows only
while its Android lifecycle is `RESUMED` and the link grants Reply or
Send. Leaving the screen or pausing the activity cancels the listener.
An HTTP receive already open at pause can take up to the existing
server timeout to retire; a canceled listener cannot dispatch its
payload to Android. The Android sender checks the receive window again
immediately before `SmsManager` submission. An SMS already submitted
while foregrounded can still report its platform result.

On resume, Source verifies its signed link and recipient keys before
opening a new window. Idle windows do not repeatedly register keys.
A request refreshes the signed Source authorization before dispatch;
an unavailable link backs off before attempting a new window. No
request is retained on Android for a later resume.

Local self-verification on two API 37 emulators used the normal Source
activity and its Sharing settings screen. The authorized foreground
command created exactly one native sent row. After Home and retirement
of the receive window, another operation returned `Offline`. On resume,
a signed lookup of the same operation returned `Unknown`; that command
created zero sent rows. The walkthrough restored consent, the temporary
slot grant, and `SEND_SMS`. The lint, analysis, JVM tests and coverage
gates, server and Android builds, and release manifest check passed.
Android instrumentation reported 24 passed and five opt-in skips.
Local evidence: `s5-foreground-walkthrough-budget.log`,
`s5-foreground-gate-final.log`, and
`s5-foreground-instrumentation.log` under
`.git/qa-evidence/309-s1-android-sms/`.

### S5 protected Source reply origins

Before uploading an eligible incoming SMS, Source saves only its
original address, bound to the link, message ID, and SIM activation
under Android Keystore protection. Upload completion clears the pending
body without removing the reply origin. An activation replacement or
unlink removes the corresponding origin records. Viewing an older
receipt whose payload was already cleared before this migration still
works; replying to it fails closed because Source cannot prove its
recipient. Pending version 1/2 records obtain an origin on upload.

`AndroidSmsOutboxTest` passed two API 37 instrumentation cases, including
upload and database reopen, a link mismatch, an unknown message, and
SIM replacement. Evidence: `s5-origin-instrumentation.log` and
`s5-origin-gate.log` under `.git/qa-evidence/309-s1-android-sms/`.

### S5 Primary reply walkthrough

Local self-verification on two API 37 emulators configured View and
Reply on the normal Source screen, injected a fresh incoming SMS, and
synced it to the Primary conversation. A reply from the encrypted draft
editor produced exactly one native Source sent row addressed to the
original sender. The original native inbox row was byte-identical and
remained unread; reopening the draft editor showed that the confirmed
draft was cleared. Separate Source consent and slot grants were
restored after the test. Local evidence:
`.git/qa-evidence/309-s1-android-sms/s5-reply-ui-scoped.log`.

### S5 new SMS and durable Primary recovery

The linked Source's **New SMS** control requests active Send-enabled SIM
slots through a signed, encrypted live query. It does not require View
or disclose slot data before current Send consent and a matching slot
grant. Primary submits one explicit recipient and the selected
activation; Source rechecks the grant and SIM at dispatch.

Before submission, Primary stores an encrypted operation reference and,
for a conversation draft, a digest of the submitted text. No command,
recipient, or SMS body is queued for retry. After a restart, the editor
offers a status lookup using that same ID. A signed `Sent` result clears
the stored draft only if it still matches; later edits and other drafts
remain available.

### S6 notification reply

New protected incoming receipts can produce a generic private Android
notification after durable commit. Repeated commits do not post it again.
The inline action requires Reply consent and an addressable original
receipt; New SMS only privacy suppresses the inline action. The private
receiver accepts an authenticated, one-use, five-minute action. It checks
the unlocked device, current signed link and consent revision, and the
retained original receipt before submitting. Source applies the same live
route, grant, activation, and locked-device checks as an in-app reply.
When confirmation is pending, the notification can request status by
the same operation ID. It clears only the matching draft on `Sent`.

The Android notification permission, action receiver, SMS sending
permission, and send callback receiver are debug-only. Local lint,
Detekt, JVM test and coverage gates, Android debug/test builds, and the
release manifest check passed. Standard API 37 instrumentation reported
28 passed and five opt-in skips, including encrypted Primary recovery
and tamper/expiry checks for notification tokens. Evidence:
`.git/qa-evidence/309-s1-android-sms/s6-final-local-gate.log` and
`s6-final-instrumentation.log`. Final UI and exact-candidate checks
follow in S7.

## S7 exact-candidate acceptance evidence

- Product candidate: `00de17757fda2b1d2db297154a1cf3846b56132a`;
  `develop` base: `24a66b9e52a90b610efddba34d0b2b972e21d293`.
- Self-review and local self-verification from a clean detached
  checkout: `tools/qa/verify` passed whitespace, Java/Gradle, quality,
  and build/server test steps. The checkout was unchanged afterward.
  Pairing-core ran 45 JVM tests; the server ran 28. JVM Kover recorded
  212 of 223 changed executable pairing-core lines (95.1%). Android
  and Compose coverage is not measured by that JVM report.
- Exact APK on API 37: 28 instrumentation tests passed, five opt-in
  fixtures skipped by the standard runner. The release manifest omits
  the debug SMS and notification permissions and receivers.
- Inline notification reply on the exact Android and server artifacts:
  the Source sent one SMS to the original sender, the original SMS
  remained unread, and the matching encrypted draft was absent after
  the same-ID status lookup. The local evidence includes the native
  provider and draft-key assertions.
- New SMS on the same artifacts: Send consent alone disclosed no
  eligible SIM until the Source enabled the slot. After an offline
  submission and a Primary process restart, same-operation lookup
  returned `Unknown` with zero native sends. An explicit new send on
  the granted active SIM produced exactly one native sent row.
- Foreground lifecycle: an authorized command on the normal Source
  screen produced one native sent row. After Home, another command
  returned `Offline`; the same reference returned `Unknown` after
  resume and produced zero rows. The walkthrough restored the
  temporary permission, slot grant, and consent.

The local Git evidence directory
`.git/qa-evidence/309-00de17757fda2b1d2db297154a1cf3846b56132a/`
retains the detached manifest, coverage XML, artifact digests,
instrumentation output, and emulator walkthrough logs. This evidence
does not measure carrier delivery or physical Android behavior.
