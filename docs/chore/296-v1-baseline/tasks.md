# V1-296 tasks

| ID | Owner | Criterion | Dependency | Output | Status |
| --- | --- | --- | --- | --- | --- |
| V1-296/T1 | Working agent | K1, K2 | — | V1 records, profile, and verified clean base | Completed — [record checks](delivery-record.md#baseline-evidence) |
| V1-296/T2 | Working agent | K3 | T1 | Minimal KMP client and Kotlin Spring Boot server skeletons | Ready for integration — bootstrap builds and server tests passed before lint fixes; exact-candidate rerun pending |
| V1-296/T3 | Working agent | K3 | T2 | Local gate with applicable checks and durable candidate evidence | In progress — evidence and failure handling fixture passed; integrated lint rerun pending |
| V1-296/T4 | Working agent | K1–K3 | T3 | Fixed candidate review, build, testing, gate, QA, and acceptance | Waiting |
| V1-296/T5 | Working agent | K1–K3 | T4 | PR to `develop`, authorized merge, and cleanup | Waiting |
