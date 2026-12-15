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
