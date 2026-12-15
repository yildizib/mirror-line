# V1-303 tasks

Work in this order as one agent. Each implementation task includes its
behavior tests. Start the next task after recording the preceding evidence.

| ID | Criterion | Depends on | Output | Status |
| --- | --- | --- | --- | --- |
| V1-303/T1 | K1–K5 | [V1-300](../F-300-primary-account-sessions/delivery-record.md) | Define the minimal [pairing contract](pairing-contract.md) and trust transitions; reuse the Phase 2 home as the starting point. | Completed |
| V1-303/T2 | K1 | T1 | First live slice: two Android roles, Source QR, Primary scan/approval, mutually verified device records, and the first linked-device screen. Keep all grants off and test concurrent claim and replay. | Completed |
| V1-303/T3 | K2 | T2 | Manual fallback with the same challenge and comparison confirmation. Test expiry and shared one-time use across manual and QR paths. | Completed |
| V1-303/T4 | K3 | T2 | Source consent UI, separate data/action grants, Companion grant ceiling and independent role quotas. Use local fixtures for Companion and delayed permission requests. | Completed |
| V1-303/T5 | K4 | T4 | Disconnect, authenticated Primary removal, suspension and reconnection; enforce denial before dependent operations and test selective cleanup. | Completed |
| V1-303/T6 | K5 | T5 | Integrate trusted Primary transfer and OTP recovery with existing account/session lifecycle. Preserve authorized links only on verified transfer; require fresh QR enrollment after recovery. | Completed |
| V1-303/T7 | K1–K5 | T3, T6 | Verify the fixed candidate, review grant and signature failure paths, record local tests, deliver the PR and verify post-merge cleanup. | In progress |
