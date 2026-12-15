# V1-298 tasks

| ID | Owner | Criterion | Dependency | Output | Status |
| --- | --- | --- | --- | --- | --- |
| V1-298/T1 | Working agent | K1 | — | Record the Clean Architecture dependency contract and positive/negative verification cases | Completed — [ADR 0001](../../architecture/adr/0001-feature-boundaries.md) |
| V1-298/T2 | Working agent | K1 | T1 | Enforce applicable KMP and server source/dependency rules in the local gate | In progress |
| V1-298/T3 | Working agent | K2 | — | Document trust, delivery, authorization, and encrypted storage boundaries | Waiting |
| V1-298/T4 | Working agent | K3 | T1, T3 | Prepare a physical Android feasibility matrix and minimal synthetic scenarios | Waiting |
| V1-298/T5 | Working agent and device operator | K3 | T4 | Run Android device checks and record limitations | Blocked — no physical Android device connected |
| V1-298/T6 | Working agent | K1–K3 | T2, T3, T5 | Exact candidate verification and acceptance, PR, merge, and cleanup | Waiting |
