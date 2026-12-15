# MirrorLine V1 engineering workflow

- Follow the [roadmap](docs/plan.md), [work list](docs/tasks.md), and
  [quality profile](docs/quality-profile.md). Keep issue, task, and evidence
  links current. Mirror milestones in Beads; repository records are authoritative.
- Work as one agent. Label self-review and local verification accurately.
- Use an issue branch and `#ID: Imperative description` commits. Target
  `develop` for product changes and `main` for release PRs. Do not commit or
  push directly to `develop`, `main`, or `gh-pages`. Do not bypass checks.
  Release, signing, and deployment require separate authorization.
- Keep domain and application logic in Pure Kotlin. Dependencies point inward;
  platform, presentation, ORM, network, and framework code sit outside the core.
  Use constructor injection and organize code by feature.
- Write code and project records in English. Use clear names, keep changes
  focused, and document justified exceptions to the quality profile.
- Preserve user data and unrelated work. After merge, retain durable acceptance
  evidence, then remove verified task-owned branches, worktrees, test and build
  outputs, and Docker resources. Verify the cleanup and record any retentions.
