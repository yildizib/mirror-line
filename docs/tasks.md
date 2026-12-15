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

App notifications — next after Phase 6. Live Android FCM wake validation
is tracked separately in [#307](https://github.com/yildizib/mirror-line/issues/307).

## Phase 8

Battery and connectivity — waiting for Phase 7. Use emulators and fixtures;
physical measurements are Phase 11 work.

## Phase 9

iOS Primary — deferred while Android-first work is active.

## Phase 10

Desktop Companion — deferred while Android-first work is active.

## Phase 11

Security, performance, infrastructure hardening and physical verification —
waiting for Phase 8 and completion of all in-scope Android V1 screens.
Phases 9 and 10 do not block Android. Run the
[Android lifecycle protocol](features/F-298-v1-architecture-feasibility/android-feasibility.md)
on the completed Android flows and consolidate device evidence here.

## Phase 12

Release readiness — waiting for Phase 11.

## Deferred research

- Android call-ring silencing: investigate per-call behavior with the
  existing default dialer, DND, and multiple calls. Outside Phase 6
  acceptance.
