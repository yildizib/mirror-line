# V1-298 — Architecture, security, and platform feasibility

[Issue #298](https://github.com/yildizib/mirror-line/issues/298) ·
[Roadmap](../../plan.md) · [Quality profile](../../quality-profile.md) ·
[Feature boundaries ADR](../../architecture/adr/0001-feature-boundaries.md) ·
[Trust and delivery ADR](../../architecture/adr/0002-trust-and-delivery.md) ·
[Android lifecycle protocol](android-feasibility.md)

Give contributors enforceable boundaries for the first feature slices and
establish what Android Source and Android Primary can reliably do under
real platform lifecycle constraints.

| Criterion | Expected outcome | Owner and evidence |
| --- | --- | --- |
| K1 | Dependency direction, package ownership, and composition roots are documented and checked; a forbidden dependency fails the relevant check | Working agent, local Gradle build and controlled negative example |
| K2 | Trust, authorization, message verification, delivery, and storage boundaries reflect the V1 decisions | Working agent, reviewed architecture record with failure cases and decision links |
| K3 | Physical Android Source and Android Primary lifecycle feasibility is measured with synthetic data; unsupported, delayed, and unverified scenarios are explicit | Working agent and device operator, physical Android device matrix; emulators only support preliminary checks |

Accounts, production enrollment, message feature implementation, release,
and iOS/iPadOS/macOS/Desktop feasibility are outside this phase. For a missing
device, provider, or signing prerequisite, mark the dependent scenario
unverified and continue with work that can be verified locally.
