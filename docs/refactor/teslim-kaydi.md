# #198 B7 — Android foreground SMS ownership

Product Owner owns acceptance. [Plan](plan.md) · [Tasks](tasks.md) · [Draft PR #255](https://github.com/yildizib/mirror-line/pull/255)

| Criterion | Expected behavior | Candidate evidence | Status |
| --- | --- | --- | --- |
| K1 | Replacement withdraws the old server grant and preserves legacy ownership | Awaiting independent test | UNKNOWN |
| K2 | Late SMS start from a restarted engine cannot register the receiver | Awaiting independent test | UNKNOWN |
| K3 | Activity reattachment preserves a live grant and stale destruction cannot affect the new engine | Awaiting independent test and review | UNKNOWN |

## Güncel devir notu

2026-12-04. B7.E1 resumed from the uncommitted Android bridge, engine,
session and session test in the #198 worktree. Existing remote revision
`cc20f4af`. The architect approved disarming SMS start on a restarted engine
until a distinct engine is attached. Current slice 0/4 leaf tasks accepted.
Developer prepares the candidate, followed by independent test and review
of the same revision. Physical parity belongs to #196.

## Son kabul

Pending fixed revision, independent reports and Product Owner decision.
