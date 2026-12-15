# V1-296 — Establish the clean V1 baseline

[Issue #296](https://github.com/yildizib/mirror-line/issues/296) ·
[Roadmap](../../plan.md) · [Quality profile](../../quality-profile.md) ·
[Legacy local verification decision](https://github.com/yildizib/mirror-line/blob/47c37fe921536199ad0e30b474623afe66ff2785/docs/architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md)

Give MirrorLine contributors a clean Kotlin/KMP starting point and a
repeatable local verification path before implementing product behavior.

| Criterion | Expected outcome | Owner, environment, and evidence stage |
| --- | --- | --- |
| K1 | V1 roadmap, work records, and quality profile reflect decisions 190–201 | Working agent, local Git checkout: record and diff checks before acceptance |
| K2 | Legacy Flutter code stays traceable but out of the V1 tree | Working agent, local Git and remote refs: verify base `d45974a` and legacy snapshot `47c37fe` before acceptance |
| K3 | Client and server skeletons build and the local gate is usable | Working agent, clean local candidate checkout: Gradle build, lint, tests, and applicable quality evidence before acceptance |

The deleted `develop_old` branch stays deleted. Use the existing Git history
as the legacy reference. No product feature, publication, or deployment is in
scope. A failed or missing build or local control keeps K3 open.
