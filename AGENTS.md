# MirrorLine V1 engineering workflow

- Follow the [roadmap](docs/plan.md), [work list](docs/tasks.md), and
  [quality profile](docs/quality-profile.md). Keep issue, task, and evidence
  links current. Mirror milestones in Beads; repository records are authoritative.
- Work as one agent. Label self-review and local verification accurately.
- Use an issue branch and `#ID: Imperative description` commits. Target
  `develop` for product changes and `main` for release PRs. Do not commit or
  push directly to `develop`, `main`, or `gh-pages`. Do not bypass checks.
  Release, signing, and deployment require separate authorization.
- Keep Domain in Pure Kotlin: the Kotlin standard library only. Client
  Application may also use `kotlinx.coroutines`. Dependencies point inward;
  platform, presentation, ORM, network, JSON, and framework code sit outside
  both layers.
  Use constructor injection and organize code by feature.
- Follow the [architecture decisions](docs/architecture/README.md). Use
  composition and feature-local unidirectional state on the client. Keep
  code simple, avoid speculative abstractions, and share only the same
  responsibility or business rule. Use design patterns where they solve a
  concrete problem.
- Write code and project records in English. Use clear names, keep changes
  focused, and document justified exceptions to the quality profile.
- Preserve user data and unrelated work. After merge, retain durable acceptance
  evidence, then remove verified task-owned branches, worktrees, test and build
  outputs, and Docker resources. Verify the cleanup and record any retentions.
