# #198 B7 — Android foreground SMS ownership

Product Owner owns acceptance. [Plan](plan.md) · [Tasks](tasks.md) · [Draft PR #255](https://github.com/yildizib/mirror-line/pull/255)

| Criterion | Expected behavior | Candidate evidence | Status |
| --- | --- | --- | --- |
| K1 | Replacement withdraws the old server grant and preserves legacy ownership | Independent Java 21 lifecycle and receiver tests on fixture f1fad317 | PASS |
| K2 | Late SMS start from a restarted engine cannot register the receiver | Independent Java 21 lifecycle and receiver tests on fixture f1fad317 | PASS |
| K3 | Activity reattachment preserves a live grant and stale destruction cannot affect the new engine | Robolectric receiver count, cache and telephony reply, plus independent review | PASS |

## Güncel devir notu

2026-12-04. B7.E1–E4 completed, 4/4 leaf tasks. The accepted Android change passed CI on [PR #255](https://github.com/yildizib/mirror-line/pull/255).
The parent B7 and physical two-device acceptance remain open.

## Son kabul

Product Owner accepts the bounded Android lifecycle change on f324082 plus
fixture SHA256 f1fad317cd84d84dc56b97ba1ac14ad7b6e552caf4d49d4d0d508e32a68fc965.
Independent Tester passed 11/11 Android JVM tests on Java 21, with zero skips.
Reviewer and Architect examined this candidate and reported no blocker.
Developer passed both analyzers, 1,792 Flutter tests and the debug APK on
the same production sources. The final change extends one Android test.
Physical device coverage remains tracked by #196. On PR revision f90f4d37, [CI](https://github.com/yildizib/mirror-line/actions/runs/47238012995) passed all eight checks with 1,878 mobile tests, zero skipped, 91.388877% aggregate coverage, Android JVM tests and release APK. Independent-network pairing and forwarding require two Android devices. At the time of this handoff, adb listed zero.

## B7 Source SMS warnings — 2026-12-04

Following merge of #255 into develop, W1–W3 passed independent review and
testing on fixture SHA256 a95706cadd29c14f41b1e4b2992a334a30bbd10fdc2644ddbfe84394c194ceaa.
The four cases exercise the production dispatcher and permissions UI with
storage/relay boundaries substituted. Local QA passed 1,882 Flutter tests,
format, both analyzers and debug APK. The architect confirmed the production
selection, ingress, observation and UI service boundaries. PO accepted the
fixture. At candidate submission 3/4 delivery tasks are complete; W4 is CI
and merge into develop. Physical pairing/forwarding remains open under #196.
