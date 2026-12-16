# MirrorLine V1 work list

[Roadmap](plan.md) · [Quality profile](quality-profile.md)

## Phase 0

| Work | Priority | Mandatory | Status | Records |
| --- | --- | --- | --- | --- |
| V1-296 · [#296](https://github.com/yildizib/mirror-line/issues/296) | P0 | Yes | Completed | [Plan](chore/296-v1-baseline/plan.md) · [Tasks](chore/296-v1-baseline/tasks.md) · [Delivery](chore/296-v1-baseline/delivery-record.md) |

## Phase 1

| Work | Priority | Mandatory | Status | Records |
| --- | --- | --- | --- | --- |
| V1-298 · [#298](https://github.com/yildizib/mirror-line/issues/298) | P0 | Yes | Completed | [Plan](features/F-298-v1-architecture-feasibility/plan.md) · [Tasks](features/F-298-v1-architecture-feasibility/tasks.md) · [Delivery](features/F-298-v1-architecture-feasibility/delivery-record.md) |

## Phase 2

| Work | Priority | Mandatory | Status | Records |
| --- | --- | --- | --- | --- |
| V1-300 · [#300](https://github.com/yildizib/mirror-line/issues/300) | P0 | Yes | Completed | [Plan](features/F-300-primary-account-sessions/plan.md) · [Tasks](features/F-300-primary-account-sessions/tasks.md) · [Delivery](features/F-300-primary-account-sessions/delivery-record.md) |

1. **2A · T2a (complete):** Android UI, navigation and emulator walkthrough with test data.
2. **2B · T3 → T4 (complete):** Registration, email verification and first login work with the local server.
3. **2C · T4a → T5 (complete):** Session management, account security and recovery.
4. **T6 (complete):** [PR #301](https://github.com/yildizib/mirror-line/pull/301) delivered the verified candidate. No physical device was required for Phase 2.

## Phase 3

| Work | Priority | Mandatory | Status | Records |
| --- | --- | --- | --- | --- |
| V1-303 · [#303](https://github.com/yildizib/mirror-line/issues/303) | P0 | Yes | Completed | [PR #304](https://github.com/yildizib/mirror-line/pull/304) · [Plan](features/F-303-device-pairing-authorization/plan.md) · [Tasks](features/F-303-device-pairing-authorization/tasks.md) · [Delivery](features/F-303-device-pairing-authorization/delivery-record.md) |

## Phase 4

| Work | Priority | Mandatory | Status | Records |
| --- | --- | --- | --- | --- |
| V1-306 · [#306](https://github.com/yildizib/mirror-line/issues/306) | P0 | Yes | Completed | [Delivery contract and acceptance evidence](features/F-306-encrypted-delivery/plan.md) |

## Phase 5

| Work | Priority | Mandatory | Status | Records |
| --- | --- | --- | --- | --- |
| V1-309 · [#309](https://github.com/yildizib/mirror-line/issues/309) | P0 | Yes | Completed | [Plan and acceptance evidence](features/F-309-android-sms/plan.md#s7-exact-candidate-acceptance-evidence) |

## Phase 6

| Work | Priority | Mandatory | Status | Records |
| --- | --- | --- | --- | --- |
| V1-311 · [#311](https://github.com/yildizib/mirror-line/issues/311) | P0 | Yes | Completed; targeted Decline unavailable | [Acceptance evidence](features/F-311-android-calls/plan.md#c6-exact-candidate-acceptance) |

## Phase 7

App notifications — locally accepted
([#314](https://github.com/yildizib/mirror-line/issues/314),
[PR #316](https://github.com/yildizib/mirror-line/pull/316)).
See the [ordered Phase 7 tasks](features/F-android-app-notifications/plan.md).
Beads milestone: `mirror-line-h7p`.
Live Android FCM [#307](https://github.com/yildizib/mirror-line/issues/307)
is in final external validation.

## Phase 8

Battery and connectivity — locally accepted
([#315](https://github.com/yildizib/mirror-line/issues/315),
[PR #319](https://github.com/yildizib/mirror-line/pull/319)).
See the [ordered Phase 8 tasks](features/F-315-android-device-status/plan.md).
Physical measurements are final external validation work. Beads milestone:
`mirror-line-egx`.

## Phase 9

iOS Primary — deferred while Android-first work is active.

## Phase 10

Desktop Companion — deferred while Android-first work is active.

## Phase 11

Local security, performance and infrastructure hardening — locally accepted
([#317](https://github.com/yildizib/mirror-line/issues/317),
[PR #320](https://github.com/yildizib/mirror-line/pull/320)).
See the [Phase 11 checks](features/F-317-local-hardening/plan.md).
Use local Docker and emulator fixtures for load, reconnect, restart,
backup/restore, migrations, and operational rehearsal. Phases 9 and 10
do not block Android. Beads milestone: `mirror-line-x5j`.

## Phase 12

Use the [local release rehearsal](features/F-318-release-rehearsal/plan.md)
for [#318](https://github.com/yildizib/mirror-line/issues/318) after Phase 11.
Run the external group last. Signing, deployment and release require separate
authorization. Beads milestone: `mirror-line-prg`.

## Phase 13

[Local QA environment #322](https://github.com/yildizib/mirror-line/issues/322).
See the [stack and smoke procedure](features/F-322-local-qa-environment/plan.md).
Locally accepted in [PR #324](https://github.com/yildizib/mirror-line/pull/324).
Beads milestone: `mirror-line-uxw`.

## Phase 14

[Paired emulator automation #323](https://github.com/yildizib/mirror-line/issues/323).
See the [Android pairing and status smoke](features/F-323-paired-emulator-smoke/plan.md).
Locally accepted in [PR #326](https://github.com/yildizib/mirror-line/pull/326).
Beads milestone: `mirror-line-p8e`.

## Phase 15

[Offline sync and recovery #325](https://github.com/yildizib/mirror-line/issues/325).
See the [delivery interruption procedure](features/F-325-offline-sync-recovery/plan.md).
Locally accepted in [PR #331](https://github.com/yildizib/mirror-line/pull/331).
Beads milestone: `mirror-line-x9i`.

## Phase 16

[Authorization and privacy regressions #327](https://github.com/yildizib/mirror-line/issues/327).
See the [local revocation checks](features/F-327-local-privacy/plan.md).
Locally accepted in [PR #336](https://github.com/yildizib/mirror-line/pull/336).
Beads milestone: `mirror-line-ogz`.

## Phase 17

[Authenticated queue load #328](https://github.com/yildizib/mirror-line/issues/328).
See the [local workload](features/F-328-local-queue-load/plan.md).
Locally accepted in [PR #337](https://github.com/yildizib/mirror-line/pull/337).
Beads milestone: `mirror-line-my3`.

## Phase 18

[Interrupted database recovery #329](https://github.com/yildizib/mirror-line/issues/329).
See the [local crash rehearsal](features/F-329-database-crash-recovery/plan.md).
Locally accepted in [PR #338](https://github.com/yildizib/mirror-line/pull/338).
Beads milestone: `mirror-line-65k`.

## Phase 19

[Android lifecycle recovery #330](https://github.com/yildizib/mirror-line/issues/330).
See the [paired lifecycle checks](features/F-330-android-lifecycle-recovery/plan.md).
Locally accepted in [PR #339](https://github.com/yildizib/mirror-line/pull/339).
Beads milestone: `mirror-line-xms`.

## Phase 20

[Android UX and accessibility #332](https://github.com/yildizib/mirror-line/issues/332).
See the [local accessibility checks](features/F-332-android-accessibility/plan.md).
Locally accepted in [PR #340](https://github.com/yildizib/mirror-line/pull/340).
Beads milestone: `mirror-line-0ju`.

## Phase 21

[Local backend health #333](https://github.com/yildizib/mirror-line/issues/333).
See the [health and logging checks](features/F-333-local-health-probes/plan.md).
Locally accepted in [PR #341](https://github.com/yildizib/mirror-line/pull/341).
Beads milestone: `mirror-line-17c`.

## Phase 22

[Local soak and Android compatibility #334](https://github.com/yildizib/mirror-line/issues/334).
See the [soak and compatibility checks](features/F-334-local-soak-compatibility/plan.md).
Local acceptance requires a five-minute Compose soak and paired API 35/37 checks.
Locally accepted in [PR #342](https://github.com/yildizib/mirror-line/pull/342).
The 24-hour target-host soak is required in Phase 24.
Beads milestone: `mirror-line-y43`.

## Phase 23

[Final local Android candidate #335](https://github.com/yildizib/mirror-line/issues/335).
See the [local acceptance checklist](features/F-335-final-local-candidate/plan.md).
Beads milestone: `mirror-line-rh6`.

## Phase 24

### Final external validation

Run this group as Phase 24, after the final local Android V1 candidate.
The entries remain open until verified in their target environment.
Beads milestone: `mirror-line-3zd`.
Earlier feature records that refer physical checks to Phase 11 point to
this final group under the current schedule.

| Work | Evidence needed |
| --- | --- |
| Physical Android lifecycle, security and battery (`mirror-line-3zd.1`) | Run the [device protocol](features/F-298-v1-architecture-feasibility/android-feasibility.md) for locking, Doze, process death, OEM behavior and battery measurements. |
| Physical telephony (`mirror-line-3zd.2`) | Verify carrier SMS/calls, SIM attribution and changes, and observed outcomes on supported devices. Keep unsupported actions unavailable. |
| Live push and external providers | Use fake FCM and the debug wake fixture for local acceptance. Verify live Android FCM wake under [#307](https://github.com/yildizib/mirror-line/issues/307) and required real mail/provider behavior under `mirror-line-3zd.3`. |
| VPS and operations (`mirror-line-3zd.4`) | Verify target TLS/HTTPS/WSS, deployment and rollback, backup/restore and monitoring after separate authorization. |
| 24-hour target-host soak (`mirror-line-3zd.4`) | Run the deployed backend on the authorized target VPS for at least 86,400 seconds with isolated synthetic data. Retain timestamps, readiness and delivery results, persisted state checks, resource trends, and any failures or restarts. Local Compose evidence cannot satisfy this check. |

## Deferred research

- Android call-ring silencing: investigate per-call behavior with the
  existing default dialer, DND, and multiple calls. Outside Phase 6
  acceptance.
