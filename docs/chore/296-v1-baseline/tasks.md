# V1-296 tasks

| ID | Owner | Criterion | Dependency | Output | Status |
| --- | --- | --- | --- | --- | --- |
| V1-296/T1 | Working agent | K1, K2 | — | V1 records, profile, and verified clean base | Completed — [record checks](delivery-record.md#baseline-evidence) |
| V1-296/T2 | Working agent | K3 | T1 | Minimal KMP client and Kotlin Spring Boot server skeletons | Completed — [bootstrap evidence](delivery-record.md#integrated-evidence) |
| V1-296/T3 | Working agent | K3 | T2 | Local gate with applicable checks and durable candidate evidence | Completed — [clean local gate](delivery-record.md#integrated-evidence) |
| V1-296/T4 | Working agent | K1–K3 | T3 | Fixed candidate review, build, testing, gate, QA, and acceptance | In progress — delivery record added; final candidate rerun required |
| V1-296/T5 | Working agent | K1–K3 | T4 | PR to `develop`, authorized merge, and cleanup | Waiting |
