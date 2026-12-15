# Phase 15 — Offline sync and recovery

Issue: [#325](https://github.com/yildizib/mirror-line/issues/325).

- O1: On the reusable paired fixture, queue one encrypted event and verify
  that PostgreSQL records it as pending before Primary fetch.
- O2: Stop only the fixture TLS proxy. Run Primary sync and verify that
  the pending event remains pending and is not shown as delivered.
- O3: Restart the same proxy with the same fixture certificate. Run Primary
  sync and verify the event is displayed and the original row is ACKed.
- O4: Run sync again and confirm no additional event or ACK row appears.
  Retain the exact candidate, smoke log and row counts.

Keep the Compose project disposable and leave both the account HTTP
endpoint and PostgreSQL running during the proxy interruption. This covers
delivery-path outage and reconnection without implying carrier, OEM, or
physical battery behavior.

Run the [paired emulator procedure](../F-323-paired-emulator-smoke/plan.md)
with `--delivery-outage` added. The test records a simple pending/ACK
transition and compares database row identity across interruption and retry.
The final repeated sync runs after the shared pairing request window resets.
