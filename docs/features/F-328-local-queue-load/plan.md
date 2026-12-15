# Phase 17 — Local backend workload

Issue: [#328](https://github.com/yildizib/mirror-line/issues/328).

- Exercise the real PostgreSQL-backed queue with a fixed documented load:
  multiple linked Sources, signed synthetic events, concurrent enqueue,
  bounded paging, and delayed acknowledgments.
- Reuse the server integration fixture and signing helpers. Report workload
  size, response status counts, elapsed time and latency percentiles for each
  timed stage. Treat latency as a local baseline until a target is agreed.
- Verify all accepted message identities are observed exactly once during
  the paged scan, ACK is durable, and the pending queue drains.
- Retain the exact-candidate gate and a machine-readable local workload report.
  Keep production sizing and VPS evidence in the external validation group.

Run against the server's isolated Testcontainers fixture:

```sh
MIRRORLINE_QA_QUEUE_LOAD=true ./gradlew :apps:server:test \
  --tests '*MirrorLineServerTest.queue workload drains four Sources without losing or duplicating events'
```

The test uses four parallel Source workers and 128 signed synthetic
events per Source. `QUEUE_LOAD` lines in the test XML report measured
requests, status counts, wall time, and p50 and p95 request latency.
