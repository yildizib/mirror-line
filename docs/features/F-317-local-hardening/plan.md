# Phase 11 — Local hardening and operations

Issue: [#317](https://github.com/yildizib/mirror-line/issues/317).
Baseline: [Phase 8 acceptance](https://github.com/yildizib/mirror-line/pull/319).

| Task | Local acceptance |
| --- | --- |
| H1 Authorization and retry | Verify authorized pairing progress, per-challenge throttling and recovery after the advertised delay. Keep existing consent, lifecycle and authority checks in force. |
| H2 Queue and retention | Exercise multi-Source paging, delayed ACK and replay. Verify authorized scope and expiry without losing other pending events. |
| H3 Recovery | Back up isolated PostgreSQL with synthetic paired and encrypted queue records. Restore independently, verify migration state, and compare retained rows. |
| H4 Operations | Boot, restart and rehearse rollback locally. Verify tracked records survive and fixture credentials are not logged. |
| H5 Exact local acceptance | Retain the candidate, base, quality gate, coverage, recovery results and artifact hashes. |

Use loopback services and task-owned containers. Production deployment,
live providers and target host checks remain in
[final external validation](../../tasks.md#final-external-validation).

## Recovery rehearsal

Build the candidate and prior accepted server JAR from their respective
checkouts. Use a new evidence directory:

```sh
tools/qa/verify-postgres-recovery \
  --candidate /path/to/candidate/server.jar \
  --rollback /path/to/previous/server.jar \
  --evidence /path/to/new/recovery-evidence
```

The rehearsal compares account, Primary, challenge, paired Source, and
queue rows, as well as Liquibase history and lock state, across restore,
candidate restart, and application rollback. It checks that unauthenticated
session access is rejected and fixture credentials are absent from startup
and shutdown logs. The synthetic queue records carry ciphertext-shaped
placeholders; signed delivery and ACK behavior are verified by the HTTP
integration tests. Both server versions use the same schema, so this
rehearses binary rollback rather than reversal of a schema migration.
