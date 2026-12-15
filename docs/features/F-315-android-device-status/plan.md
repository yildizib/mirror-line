# Phase 8 — Android battery and connectivity

Issue: [#315](https://github.com/yildizib/mirror-line/issues/315).
Baseline: Phase 7 locally accepted in [PR #316](https://github.com/yildizib/mirror-line/pull/316).
Use the signed, encrypted `ViewStatus` route and commit before ACK as
described in [ADR 0002](../../architecture/adr/0002-trust-and-delivery.md).

| Task | Depends on | Local acceptance |
| --- | --- | --- |
| B1 Status contract | Phase 7 | A versioned observation models 0–100% battery, charging, connectivity, and observation time. Unknown values are explicit. A valid 20% sample round-trips; 101% is rejected. The old probe is accepted without becoming a real observation. |
| B2 Android observation | B1 | Observe battery and default-network changes on an isolated Android emulator. Collect only with verified `ViewStatus` consent; invalidate capture when authority changes. |
| B3 Threshold and reconnect | B2 | Verify low-battery crossings and re-arm behavior. Retain the latest unsent sample across restart and reconnect; stale samples must not overwrite newer Primary status. |
| B4 Primary presentation | B3 | Present status and its observation time by authorized Source. Distinguish unknown and stale values; verify suspension and revocation. |
| B5 Exact local acceptance | B4 | Run the exact-candidate gate and paired API 37 walkthrough using Docker PostgreSQL. Retain commands, results and hashes. |

Physical battery measurements, carrier behavior, OEM restrictions and
Doze belong to [final external validation](../../tasks.md#final-external-validation).

The local low-battery policy alerts at or below 20% when the Source is
discharging. A measured recovery to at least 25% re-arms it; an unknown,
duplicate, or older observation cannot re-arm it.

## B1 and B2 local results

B1 (`cbc5f6f`) passed ktlint, Detekt, pairing-core JVM tests and Kover.
The original status probe remains independent of measured device
observations. B2 (`5eb9ac9`) passed the Android observation test on
the isolated API 37 `MirrorLine315Status` AVD. The fixture observed
19%, discharging and charging, loss of the default network, then
reconnect; it restored the simulated battery and network settings.

## B3 and B4 implementation

The Source keeps one encrypted pending observation per verified grant
scope. An acknowledged upload clears only the matching sample. The
Primary transaction records both the receipt and newest protected sample;
older deliveries cannot replace it. The battery alert state persists with
the sample, so repeated delivery and reopen do not repeat the transition.

While a verified Source screen still owns the observer, a validated
reconnect triggers a sync, including when that screen is in the background.
The same signed grant checks apply to manual upload and reconnect. A
stopped Source must reopen the sharing screen to resume observation.
Primary only reads status for the current signed grant and displays a
sample at or beyond 15 minutes as stale.

The combined gate passed ktlint, Detekt, 64 pairing-core JVM tests, Kover,
and both Android APK builds. Four API 37 instrumentation tests verified
battery/network observations, scoped protected storage, reopen, ACK races,
out-of-order observations and the persisted low-battery band.
