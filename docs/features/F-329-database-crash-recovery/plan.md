# Phase 18 — Interrupted database recovery

Issue: [#329](https://github.com/yildizib/mirror-line/issues/329).

Run the [Phase 11 recovery procedure](../F-317-local-hardening/plan.md#recovery-rehearsal)
with `--database-crash`. With the candidate server still running, the
fixture stops its restored PostgreSQL container with `SIGKILL` and verifies
that a database-backed session lookup is interrupted. It restarts the
same container and compares the migration, linkage and queue snapshot.
The still-running server must resume its database-backed lookup.

Retain the exact candidate gate, the recovery report, and local logs.
The measured recovery time is a local observation, not a production SLA.
The database contains synthetic linkage and ciphertext-shaped placeholders.
