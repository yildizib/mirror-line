# Phase 23 — Final local Android candidate

Issue: [#335](https://github.com/yildizib/mirror-line/issues/335).

Freeze an exact candidate after Phases 13–22 are accepted. Run
`tools/qa/verify` from a clean detached checkout and inventory the debug
APK, instrumentation APK, and server JAR hashes.

| Check | Evidence |
| --- | --- |
| F1 | Clean gate, lint, static analysis, coverage, JVM tests, exact artifact digests. |
| F2 | API 37 pairing and encrypted delivery, TLS outage/retry and revocation, Android process/reboot recovery after reopening Source sharing, and instrumentation for accessibility, account flow, pairing keys, cooldown and status storage. |
| F3 | Liveness and readiness across a PostgreSQL outage, followed by database crash/reconnect and persisted-state checks using the candidate JAR. |
| F4 | 512 durable ACKs with no pending events in the local workload, accepted five-minute Compose soak, and paired API 35/37 compatibility. Reuse evidence only if tested artifact digests and applicable fixture inputs match; rerun checks that do not match. |
| F5 | Verify task-owned local resources and preserve the evidence bundle. |

Local acceptance establishes an Android/backend candidate for the
[grouped external verification](../../tasks.md#final-external-validation).
It supplies no physical, carrier, live provider, or target VPS evidence.
Signing, deployment, and release require separate authorization.

Record the exact candidate and base SHAs, artifact SHA-256 digests, scenario
logs, and cleanup results in the acceptance bundle. Use the accepted
[Phase 22 record](https://github.com/yildizib/mirror-line/pull/342) and state
which checks were replayed and which evidence was carried forward.
