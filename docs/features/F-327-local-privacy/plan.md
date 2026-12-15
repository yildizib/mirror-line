# Phase 16 — Authorization and privacy regressions

Issue: [#327](https://github.com/yildizib/mirror-line/issues/327).

- P1: Deliver and display a protected simulated status under an active
  signed grant. Keep one subsequent observation pending in PostgreSQL.
- P2: Revoke `ViewStatus` using the Android Source sharing screen.
  Reload the Primary's link and verify the previously displayed
  observation is no longer available under the current grant.
- P3: Verify the pending observation is not shown or acknowledged after
  revocation; allow retention of ciphertext under the existing queue policy.
- P4: Retain the exact candidate gate and local runnable evidence. Do not
  include plaintext observations, credentials, keys or tokens in logs.

Use the disposable Compose stack and paired emulators. Honor the existing
pairing request budget. Leave carrier, OEM and production behavior for
the grouped external validation.

Run the [paired emulator procedure](../F-323-paired-emulator-smoke/plan.md)
with `--status-privacy`. The server integration test additionally checks
that a stale ACK returns 403 after revocation and after a new grant.
