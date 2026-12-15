# F-311 — Android incoming calls

[#311](https://github.com/yildizib/mirror-line/issues/311) ·
[Phase 5 SMS](../F-309-android-sms/plan.md) ·
[Trust and delivery](../../architecture/adr/0002-trust-and-delivery.md) ·
[Quality profile](../../quality-profile.md)

Implement incoming cellular call visibility, protected history, and supported
live controls on the Android Source and Primary. Decisions 038, 044, 047,
and 071–079 define the product scope. Answering, audio relay, outgoing
history, callback, and reject-with-SMS are out of scope.

| Task | Depends on | Acceptance |
| --- | --- | --- |
| C1 Android feasibility | Phase 5 | On isolated API 37 emulators, compare role-free observation, call screening, and the default dialer. Record ring detection, call and SIM identity, end reasons, per-call mute, decline, permission denial, and locked behavior. The native call must never wait for a remote action. A default dialer requirement needs a product decision before implementation. |
| C2 Call and action contracts | C1 | Version incoming events and live actions; bind them to the Source, original call ID, and SIM activation. Keep View and Decline separate, and verify live authorization at dispatch. A valid action on the original ringing call can affect it once; the same action after hang-up or SIM replacement has no effect. |
| C3 Encrypted event delivery | C2 | Reuse signed HPKE delivery. Commit protected local history before ACK. Reordered or duplicate events, lost ACK, and restart preserve a single record and cannot move a terminal call back to ringing. PostgreSQL retains ciphertext only. |
| C4 Primary call experience | C3 | Foreground incoming screen, privacy-aware background notifications, grouped encrypted history, and 90-day default retention. Keep unknown outcomes distinct from missed calls. Provide details, copy number, and authorized same-line SMS via Phase 5. |
| C5 Live mute and decline | C1, C2 | Expose only proven capabilities. Mute affects the current ring without rejecting or changing global volume. Offline actions are not queued, and an uncertain result is queried by the same operation ID. |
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

The observed default-dialer path provides the strongest basis for the
full call lifecycle and live controls, but replaces the user's dialer
and needs a complete local phone experience. The less intrusive path
keeps the current dialer and must hide actions or omit history fields
it cannot verify with supported APIs. Do not infer SIM slots from a
missing phone account or mark a call missed solely because ringing ended.
The product choice must be recorded before adopting a default-dialer
architecture or narrowing the full Phase 6 acceptance criteria.
