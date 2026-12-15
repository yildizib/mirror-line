# F-311 — Android incoming calls

[#311](https://github.com/yildizib/mirror-line/issues/311) ·
[Phase 5 SMS](../F-309-android-sms/plan.md) ·
[Trust and delivery](../../architecture/adr/0002-trust-and-delivery.md) ·
[Quality profile](../../quality-profile.md)

Implement incoming cellular call visibility, protected history, and supported
live decline on the Android Source and Primary. Decisions 038, 044, 047,
and 071–079 define the product scope. Answering, audio relay, outgoing
history, callback, and reject-with-SMS are out of scope. Keep the existing
default dialer. Ring silencing is deferred to the research backlog.

| Task | Depends on | Acceptance |
| --- | --- | --- |
| C1 Android feasibility | Phase 5 | On isolated API 37 emulators, compare role-free observation, call screening, and the default dialer. Record ring detection, call and SIM identity, end reasons, per-call mute, decline, permission denial, and locked behavior. The native call must never wait for a remote action. A default dialer requirement needs a product decision before implementation. |
| C2 Call and action contracts | C1 | Version incoming events and live actions; bind them to the Source, original call ID, and SIM activation. Keep View and Decline separate, and verify live authorization at dispatch. A valid action on the original ringing call can affect it once; the same action after hang-up or SIM replacement has no effect. |
| C3 Encrypted event delivery | C2 | Reuse signed HPKE delivery. Commit protected local history before ACK. Reordered or duplicate events, lost ACK, and restart preserve a single record and cannot move a terminal call back to ringing. PostgreSQL retains ciphertext only. |
| C4 Primary call experience | C3 | Foreground incoming screen, privacy-aware background notifications, grouped encrypted history, and 90-day default retention. Keep unknown outcomes distinct from missed calls. Provide details, copy number, and authorized same-line SMS via Phase 5. |
| C5 Live decline | C1, C2 | Expose Decline only when the Source can safely target the original ringing call without being the default dialer. Offline actions are not queued, and an uncertain result is queried by the same operation ID. |
| C6 Exact-candidate acceptance | C4, C5 | Pass detached quality, build, JVM and emulator checks; retain evidence before scoped cleanup. Physical device, carrier, and OEM checks remain in Phase 11. |

Use the Phase 4 local wake fixture for isolated acceptance. Live FCM
[#307](https://github.com/yildizib/mirror-line/issues/307) remains separate.

## C1 platform feasibility

Start at the least-privileged supported API. Android gives the user-selected
`CallScreeningService` five seconds to make a local admission decision
before the phone rings. A remote user cannot safely control the call through
that deadline. Compare it with `InCallService`, which gives the default
dialer more control but changes the user's primary phone app. Measure
observation and actions independently; an API offering caller ID does
not by itself establish end reasons, SIM identity, or live control.

### Emulator evidence and product decision

Both isolated Android 37 emulators reported SDK 37. An incoming call
injected on Source reached the selected screening service. It exposed a
caller handle but no `PhoneAccountHandle`; local admission returned in
0–9 ms in the sampled calls. Removing the screening role and injecting
another call did not add a screening callback.

With the fixture temporarily set as the default dialer, `InCallService`
reported `RINGING` with a `PhoneAccountHandle`. Remote hang-up while
ringing produced `DISCONNECTED` with `DisconnectCause.MISSED` (5). An
explicit local `Call.reject` produced `DisconnectCause.REJECTED` (6).
`TelecomManager.silenceRinger()` returned while the call remained in
`RINGING`; this did not establish actual acoustic silence, unchanged
system volume, or multi-call isolation. The original dialer was restored.

The raw fixture output and probe source are retained under
`.git/qa-evidence/311-call-probe/`. This probe did not verify multiple
SIMs, answered outcomes, lock-screen behavior, remote live delivery,
or physical OEM/carrier behavior.

### Scope decision

Keep the existing default dialer. Decline is the only live call action in
Phase 6. An adapter that cannot verify a specific call or SIM activation
must not expose Decline. In particular, `TelecomManager.endCall()` is not
a substitute for targeted decline: it selects the foreground call rather
than accepting the original call ID. Do not infer SIM slots from a missing
phone account or mark a call missed solely because ringing ended.

The initial screening probe did not prove a post-ringing decline path.
Verify whether the screening role can do more than make a local pre-ring
decision without holding the platform response for a network round trip.
If it cannot, keep unavailable decline explicit and proceed with call
visibility and history only where capture can meet the consent rules.

### C2 shared contract checkpoint

The Pure Kotlin incoming event contract binds verified View envelopes to
the original Source, call ID, and SIM activation. A terminal state cannot
be overwritten by a delayed ring. The decline authorization check
requires a current signed Primary route, separate Decline consent, a
matching slot grant, and the original call still ringing. A missing
target, changed activation, expired request, or answered call is denied.
This is an authorization boundary; it does not provide Android with
a call-specific platform handle or claim to send an action.

Local self-verification passed ktlint, Detekt, 49 pairing-core JVM tests,
and the pairing-core Kover gate. Evidence:
`.git/qa-evidence/311-call-probe/call-contract-gate-final.log`.

### C1 follow-up with the existing default dialer

| Probe | API 37 Source result |
| --- | --- |
| Screening role, immediate local reject | `mCallState=0` (idle) after injection; the screening service logged its reject response. |
| Screening role, test-only delayed reject at 6.5 seconds | The response was submitted after the screening deadline; `mCallState=1` (ringing) at eight seconds. The call had to be canceled separately. |
| Phone-state broadcast, no role | No ring callback without `READ_PHONE_STATE`. With permission, `RINGING` and `IDLE` arrived without a subscription extra. |
| `TelephonyCallback` bound to a subscription through `createForSubscriptionId`, no role | For the one active emulator SIM, the callback recorded slot 0 and `IDLE → RINGING → IDLE`. No reason for returning to idle is supplied by this callback. |

The Source kept Google Phone as the default dialer throughout this
follow-up. The screening grant and test phone-state permission were
removed afterward. Results are in `screening-deadline.log`,
`role-free.log`, and `subscription-state.log` under the same evidence
directory. These results support using subscription-scoped callbacks
for foreground observation; multi-SIM attribution and background
process behavior still need evidence. An unclassified end is `Unknown`.

Neither screening after its deadline nor untargeted `endCall()` can
meet C5 under the selected product scope. Leave the live action
unavailable rather than blocking or hanging up a different call.

## C3 encrypted delivery checkpoint

Source capture requires signed `ViewCalls` consent, Android phone-state
permission and a local grant for the current SIM activation. Call events
are protected before entering the local outbox; retries reuse the sealed
envelope. Primary writes the protected event and its replay receipt in
one transaction before acknowledging delivery.

Local API 37 instrumentation passed both call cases. The fixture checked
the committed row from a separate SQLite connection before returning an
ACK response, forced the first ACK to fail, and reopened the store.
Replaying the terminal event and then delivering the older ringing event
left one `Unknown` record. The Source fixture verified that retry reused
the exact ciphertext and that revoking the slot grant removed its
pending event. The standard Android runner returned `OK (35 tests)`
including the existing opt-in fixture assumptions. ktlint, Detekt,
pairing-core JVM tests and Kover, and both Android APK builds passed.
Logs: `c3-gate.log`, `c3-call-instrumentation.log`, and
`c3-standard-instrumentation.log` in `.git/qa-evidence/311-call-probe/`.
The paired API 37 walkthrough used two isolated emulators and a local
PostgreSQL backend. With signed `ViewCalls` consent and the Source's
SIM slot 1 grant, native GSM call injection and cancellation produced
two protected Source events. Normal Source sync uploaded exactly two
ciphertext envelopes with no caller or observation payload fields in
PostgreSQL. Forcing the server ACK update to fail left one committed
Primary receipt and zero server ACKs. After restarting Primary and
retrying normal sync, the database had one protected call history
record, two event receipts, and two server ACKs. Evidence: `c3-paired.log`.

## C4 Primary call experience checkpoint

Primary reads protected call history only for verified active links with
`ViewCalls`. It groups calls by Source and SIM slot, shows recent ringing
separately, and reports `Unknown` when the source cannot classify an end.
On history reads it prunes events older than 90 days and preserves their
replay receipts. Android's background notification is generic, hidden on
the lock screen, time-limited, and canceled by a terminal event.

Copy is offered only for a valid number. Same-line SMS uses the Phase 5
transport, separately verifies Send SMS permission, and restricts sending
to the original SIM activation. The role-free subscription callback did
not provide a reliable number; the paired native record had no copy or SMS
action. The named-number action has not been verified through a native
call in this setup.

The paired API 37 Primary displayed exactly one `Unknown` history item
grouped by Source and SIM slot. All four targeted Android tests passed,
including notification privacy/cancellation and the retention boundary
with replay. ktlint, Detekt, and both Android test/debug APK builds passed.
Evidence: `c4-history.log`, `c4-call-instrumentation.log`, and `c4-gate.log`.

## C5 supported-action disposition

Live Decline is unavailable with the current default-dialer constraint.
The Source cannot grant new Decline access in this candidate; an existing
grant can still be unchecked and removed. Primary has no Decline
dispatch or delayed action. The C2 evidence documents why a late
screening response and untargeted `endCall()` do not meet C5.

## C6 exact-candidate acceptance

- Implementation candidate: `ad0738ade1170211da10e17d5a1ae4f5ff891801`;
  `develop` base: `53e156b50cb783b62decead1f28d6aac35b32fe2`.
- Self-review and local self-verification: `tools/qa/verify` passed in a
  clean detached checkout with Java 21, Gradle 9.7.1, a 1.5 GB Gradle
  heap and two workers. The default 512 MB heap failed during Android
  packaging; the same candidate passed on a fresh checkout with the
  increased heap. Pairing-core passed 49 JVM tests, account-core passed
  22, and the server passed 28. JVM Kover recorded 43/43 executable
  lines and 43/58 branches in the two new pairing-core call sources.
  It does not measure the Android or Compose changes.
- Exact debug APK on API 37: 32 Android tests passed and five opt-in
  tests were skipped. The paired Primary showed grouped `Unknown`
  records. A data-bearing local wake made no queue request. An empty
  TLS wake fetched and acknowledged the two call events without
  Primary manually syncing, adding one protected record. The Source
  showed a disabled Decline grant, and Google Phone still resolved as
  the default dialer.
- The Source keeps the existing phone app and observes only with the
  granted line on its resumed sharing screen. No reliable caller
  number, missed-call classification, multi-SIM behavior, or supported
  targeted Decline was established. Live FCM remains tracked by
  [#307](https://github.com/yildizib/mirror-line/issues/307). Physical
  Android, carrier and OEM checks remain in Phase 11.

Local exact-build evidence, artifact digests, coverage XML and emulator
logs are in `.git/qa-evidence/311-ad0738ade1170211da10e17d5a1ae4f5ff891801-retry/`.

## C4 known-caller acceptance follow-up

The follow-up exercised the production code merged at `bae7a29` on two
isolated API 37 emulators. The test APK added opt-in Source fixture stages
that generate a signed known-caller ringing event, its later terminal
event, and a record with a noncurrent SIM activation. The app received the
events through the usual encrypted delivery route. This supplies a
known number for testing without claiming that the role-free native
callback resolves caller identity.

With `ViewCalls` alone, the Primary showed the known number under
**Ringing now** before the terminal event and exposed **Copy number**.
It did not offer SMS. The later terminal event replaced the ringing row
with `Unknown`.

With separate signed `SendSms` consent but no local sending grant for
the slot, the composer reported that the SIM was unavailable and the
Source had no sent SMS row. After granting the slot, a record with a
noncurrent activation for that same slot still produced no send.

For the original activation, the composer pinned the caller and selected
the authorized SIM. Pasting into the message field reproduced the exact
number copied while the call was ringing. Sending a separate fixture
message produced exactly one row in the Source's native sent provider
for the known caller. This verifies the paired behavior and native send
on the emulator; it does not establish carrier delivery.

ktlint, Detekt, and both APK builds passed. The three Source fixture
stages each reported `OK (1 test)`. The local
`.git/qa-evidence/311-c4-followup/acceptance.log` records the UI
assertions and independent sent-provider query. `candidate.log` records
the code revision, APK digests and emulator API levels.
