# Phase 7 — Android app notifications

Issue: [#314](https://github.com/yildizib/mirror-line/issues/314).

Baseline: [Phase 6 accepted](../F-311-android-calls/plan.md). Decisions
033, 043–044 and 080–092 apply. Preserve the Android-first hub-and-spoke
design and reuse signed HPKE, the ciphertext event queue, commit-before-ACK
and the empty local wake fixture. A fake FCM provider exercises the local
server-to-push boundary; the wake fixture covers the Android sync path.
Live FCM and device-specific checks are
in [final external validation](../../tasks.md#final-external-validation).

| Task | Depends on | Local acceptance |
| --- | --- | --- |
| N1 Listener feasibility | Phase 6 | Use a fixture Android app posting known notifications on API 37. Record listener permission denial/revocation, post/update/remove callbacks, grouping identifiers, and active `RemoteInput` availability. Compare an allowed user message against excluded service, media and progress notifications. Record unsupported cases. |
| N2 Consent and event contract | N1 | Add opt-in per-app View and separate Reply grants, both off by default. Use versioned, text-only events with Source/app identity and stable notification/observed-message identity. Removal ends active alerts and reply eligibility; turning off View also disables Reply. Verify wrong app, revoked grant, and stale notification checks locally. |
| N3 Encrypted delivery | N2 | Wire normal Source capture and Primary sync. On paired emulators and Docker PostgreSQL, verify ciphertext-only storage, local durable commit before ACK, restart, duplicate/update ordering and removal without duplicate history. |
| N4 Primary privacy and history | N3 | Verify Source/app/conversation grouping with app fallback, search, per-device retention (default 7 days), and three privacy levels with app + sender as default. Source removal clears active alerts while preserving history. Authorized recipient dismissal sync does not alter the Source original or history. |
| N5 Supported notification reply | N1–N4 | Use the fixture app's active `RemoteInput`; verify separate app and link grants, lock/access constraints, and target freshness. A valid action reaches the fixture once. Unsupported, removed, revoked or offline targets cause no reply. Preserve operation identity and report uncertain outcomes honestly. |
| N6 Local fake FCM | N3 | Verify the production push sender contract against an injectable local fake with synthetic tokens. Assert that the outbound request is wake-only, exercise provider success, invalid-token and transient-failure responses, and show that provider failure does not lose the queued event. Deliver the signal to the emulator through the existing debug TLS wake fixture. No live project, service-account credentials or Firebase network calls are needed for this check. |
| N7 Local acceptance | N4–N6 | Run the exact-candidate gate and paired emulator walkthrough with Docker PostgreSQL, fake FCM and the empty TLS wake fixture. Retain logs and hashes; record remaining live-provider and hardware cases separately. |

After N7, Phase 8 starts with the battery/connectivity contract and
event-driven local fixtures, followed by threshold/reconnect behavior,
Primary presentation and exact-candidate checks. Real battery and OEM
measurements remain in the final external group.

## N1 API 37 listener result

Two standalone APKs on the isolated `MirrorLineNotificationProbe` AVD
passed the probe in `tools/qa/notification-probe`. The publisher and
listener were separate Android packages. Before notification access and
after revocation, the publisher posted successfully and the listener
received no post callback for the corresponding fixture IDs.

- Android delivered post and update callbacks with the same platform key
  and app-supplied group. Removal reported that the key was no longer
  active. The ungrouped message had neither an app group nor RemoteInput.
- The listener received ongoing service, transport/media, progress, and
  system-generated aggregate entries. Filter those defensively at the
  Source, use the notification's app-supplied group for a known thread,
  and never treat Android's aggregate keys as conversations.
- The active synthetic message exposed a free-form RemoteInput and its
  mutable PendingIntent delivered the exact fixture reply once. The
  probe does not establish third-party app compatibility or locked and
  OEM behavior. Production must recheck the active instance and
  authorization at dispatch.

APK digests, compiler output, and callback evidence are retained at
`.git/qa-evidence/phase7-n1/`. No Firebase, hardware, or VPS was used.

To reproduce with a booted, isolated API 37 AVD named
`MirrorLineNotificationProbe`, build into a new temporary directory and
replace the example serial with the AVD's verified serial:

```sh
bash tools/qa/notification-probe/build.sh "$PROBE_APKS"
python3 tools/qa/notification-probe/verify.py emulator-5564 "$PROBE_APKS"
```

## N2 event contract and app grants

The shared contract binds a versioned text-only event to the signed
Source route, app and opaque notification instance. A terminal event
cannot be reopened by a delayed update; an app grant defaults off and
Reply requires both View and a separate Reply grant on the link and app.
Local grants apply only to the verified link revisions, and disabling
app View removes app Reply.

Paired API 37 UI verification used Calendar as a discoverable test app:
both grant controls started off; Reply was disabled until View was on,
required a separate opt-in, and cleared when View was turned off. The
Android storage test verified reopening, app/revision isolation and
revocation. The Gradle gate passed ktlint, Detekt, 53 JVM tests, Kover
and both APK builds; the new Kotlin contract covered 59/59 executable
lines. Android instrumentation reported `OK (1 test)`. Logs:
`n2-gate.log`, `n2-paired-ui-resume.log` and
`n2-grants-instrumentation.log` under `.git/qa-evidence/phase7-n1/`.

## N3 encrypted delivery

The debug Android listener captures post, update and removal callbacks
while the verified Source sharing route is active. Capture and upload
check the app's current grant activation. Revoking View purges unsent
events and active snapshots for that activation. Pending events expire,
and retry reuses the sealed envelope.

An isolated API 37 Source and Primary with Docker PostgreSQL exercised
the normal sync controls. An ungranted fixture and service, media and
progress notifications produced no queued events. A granted message
produced three protected events for one instance. PostgreSQL held three
ciphertext envelopes. An isolated PostgreSQL trigger forced the first
ACK to fail after the protected Primary commit. Restart and replay left
one instance with revisions 0, 1 and 2, and three acknowledged envelopes.

Local walkthrough: `verify-delivery.py` under
`.git/qa-evidence/phase7-n1/`. The paired fixture uses the publisher
from `tools/qa/notification-probe`, a loopback backend, and two isolated
AVDs. Final N3 logs in that directory: `n3-delivery-final-gate.log`,
`n3-delivery-final-walkthrough.log`, `n3-delivery-final-instrumentation.log`
(`OK (3 tests)`), and `n3-delivery-final-apk-shas.log`. N7 will repeat
acceptance from the exact integrated candidate.

## N4 Primary privacy and history

Primary history opens through verified Source links. It groups by Source,
app and conversation, uses the app as fallback, and searches the retained
text. The device defaults to seven days of history and app-and-sender alert
previews. Generic and full-content previews are also available. History
retention removes expired content while retaining terminal and delivery
records needed to reject delayed replays.

On paired API 37 AVDs, all three system alert previews matched their
settings. Source removal cleared the active recipient alert while
retaining history. Search found an ungrouped message; dismissing its
recipient alert kept both the history entry and the original Source
notification. The storage test also verified scope isolation, durable
dismissal, and device retention across reopen.

Local evidence under `.git/qa-evidence/phase7-n1/`: `n4-gate.log`
(ktlint, Detekt, 56 pairing-core JVM tests, Kover and both APK builds),
`n4-instrumentation.log` (`OK (3 tests)`), and `n4-walkthrough.log`.

## N5 supported notification reply

The Primary sends a signed, short-lived encrypted action addressed to an
exact Source, app, notification instance and revision. The separate live
route has no offline buffer. The Source rechecks active ownership, both
grants, listener access, device lock and the current matching RemoteInput
before dispatch. The reply journal claims operation IDs before dispatch:
reopening a claim without a result reports uncertainty rather than
dispatching again. Source reports distinguish app handoff from provider
or app-level delivery.

An isolated API 37 publisher received the exact synthetic reply once
through the paired apps. The journal instrumentation passed restart,
duplicate and conflicting-operation checks. Logs:
`n5-instrumentation.log`, `n5-walkthrough.log`, and
`n5-n6-final-gate.log`. N7 repeats the local positive and negative
walkthrough against the integrated candidate.

## N6 fake FCM and TLS wake

The queue publishes a wake request after committing ciphertext. The
sender can only receive a registration token and transmits a constant
sync marker. The loopback fake exercises the HTTP v1 sender with
synthetic credentials. Acceptance, transient failure and explicit
unregistration preserved queued events. Only unregistration removed
the matching registration, and unregistered devices stopped producing
provider requests. The server test is
`fake FCM wakes with no event data and provider failures preserve the committed queue`.

Android receives the signal through the empty debug TLS wake fixture.
This uses the separate `verify-notification-wake.py` walkthrough; no
live Firebase project or network request to Firebase is required.

## N7 candidate acceptance

Run `tools/qa/verify` on the clean detached candidate against `develop`.
Run the Android notification instrumentation tests and the paired
walkthroughs for capture, encrypted delivery, history, reply and empty
TLS wake on that candidate's APK and server JAR. Record the candidate,
base, output hashes and results in the acceptance evidence linked from
[#314](https://github.com/yildizib/mirror-line/issues/314).
