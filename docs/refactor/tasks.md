# UI-RESTORE · Implementation and acceptance tasks

[Plan and K criteria](plan.md) · [Main row](../tasks.md#phase-23a) · [Decisions](decisions.md) · [State ledger](states.md) · [Delivery](delivery-record.md)

**Progress: 15/76 leaf tasks completed.** [Detailed subtasks, dependencies and evidence](subtasks.md) form the leaf section of this register. UI-01 through UI-07 are main tasks; the 23 work packages below group the 76 leaves. Count leaves only. This register is authoritative. Since 2026-12-16 the main agent is Product Owner and delegates to at most four subagents; earlier local verification was self-performed. The user owns the visual decision. Execution: [#344](https://github.com/yildizib/mirror-line/issues/344), one `feature/<issue>-…` branch per stage in the main repository checkout, target `develop`. Stage branches start from `develop`.

## Main tasks

| ID | Purpose | Packages | Leaves done | Predecessor | Owner | Status |
|---|---|---|---|---|---|---|
| [UI-01](subtasks.md#ui-011) | Map references and confirm live capabilities | UI-01.1–2 | 9/9 | Planning baseline | Product Owner | Completed |
| [#346](https://github.com/yildizib/mirror-line/issues/346) [UI-02](subtasks.md#ui-021) | Native design system, pilot and user decision | UI-02.1–3 | 6/11 | UI-01 | Developer | In progress |
| [#347](https://github.com/yildizib/mirror-line/issues/347) [UI-03](subtasks.md#ui-031) | Real launch, authentication and roles | UI-03.1–3 | 0/11 | UI-02 | Working agent | Waiting |
| [#348](https://github.com/yildizib/mirror-line/issues/348) [UI-04](subtasks.md#ui-041) | Pairing, consent and platform permissions | UI-04.1–2 | 0/9 | UI-03 | Working agent | Waiting |
| [#349](https://github.com/yildizib/mirror-line/issues/349) [UI-05](subtasks.md#ui-051) | Main Inbox, device and account management | UI-05.1–3 | 0/12 | UI-04 | Working agent | Waiting |
| [#350](https://github.com/yildizib/mirror-line/issues/350) [UI-06](subtasks.md#ui-061) | Source status, privacy and settings | UI-06.1–2 | 0/7 | UI-05 | Working agent | Waiting |
| [#351](https://github.com/yildizib/mirror-line/issues/351) [UI-07](subtasks.md#ui-071) | Integration, regression, acceptance and handoff | UI-07.1–8 | 0/17 | UI-06 | Working agent | Waiting |

| [#353](https://github.com/yildizib/mirror-line/issues/353) UI-08 | Server contracts that the restored screens need | UI-08.1, .3, .5, .6 | Counted outside the 76 | Approved contracts | Developer | In progress |

Work without layout changes may start before the UI-02.3 decision: server contracts, data rules, defect fixes and the foundation steps F1 to F4. Redesigned screens wait for it. Order and file owners follow the accepted Architect plans: F1 client tests, F2 launch and API transport, F3 Main and delivery contracts, F4 Source host and link state, then waves 1 to 4.

Beads mirrors the milestone `mirror-line-ui` and eight main tasks (`mirror-line-ui.1` through `.8`). Work packages and leaf status live here and in the linked register. No external validation is implied by completion of planning.

## Work packages

| Task | Owner | K | Depends on | Exit evidence | Status |
|---|---|---|---|---|---|
| UI-01.1 | Planner | K1 | Historical and Kotlin baselines | [Inventory evidence](delivery-record.md#planning-evidence): 96 unique IDs, 252 entries, registry differences and anchor map | Completed |
| UI-01.2 | Product Owner | K1 | UI-01.1, execution authorization | [Initial audit](capability-audit.md) done; [Preparation evidence](shared-tools-preparation.md), [Architect opinion](architect-opinion.md) and [PO scope decision](decisions.md) recorded. | Completed |
| UI-02.1 | Developer | K2 | UI-01.2 | All five leaves merged through [PR #357](https://github.com/yildizib/mirror-line/pull/357); see the [leaf rows](subtasks.md#ui-021). Untested paths are carried to F2 and UI-03.2. | Completed |
| UI-02.2 | Implementer | K2 | UI-02.1 | Four [pilot comparisons](verification.md#visual-pilot), both role shells and explicit D1 alternatives; record deviations. References captured (UI-02.2a) | In progress |
| UI-02.3 | User | K2 | UI-02.2 | Approve or revise visuals, navigation and copy in the delivery record before rollout; rejected states return to UI-02.2 | Waiting |
| UI-03.1 | Implementer | K3 | UI-02.3 | Real app launch, restore and role routing A01–A02; no default demo, ADB dependency or false logout | Waiting |
| UI-03.2 | Implementer | K3 | UI-03.1 | A03–A14 per dispositions; verify form errors, verification, resend, sign-in, reset and recovery against isolated mail | Waiting |
| UI-03.3 | Implementer | K3 | UI-03.2 | R01–R08; distinguish Main sign-in, approved transfer, recovery and Source joining. Exercise auth cancellation and retry | Waiting |
| UI-04.1 | Implementer | K4 | UI-03.3 | P01–P17; paired QR/manual flows, security comparison, eligibility, expiry, revocation, existing Source handling and retry | Waiting |
| UI-04.2 | Implementer | K4 | UI-04.1 | MP01–MP02 and SP01–SP09; Android permission round trips, denial and limited capability with other grants unchanged | Waiting |
| UI-05.1 | Implementer | K5 | UI-04.2 | M01–M03; D5 mixed feed and filtering with verified ordering, paging, late arrivals and retry; resolve any data gap first | Waiting |
| UI-05.2 | Implementer | K5 | UI-05.1 | M04–M08; supported call, SMS and app notification details and actions, drafts, privacy and stale/rejected results | Waiting |
| UI-05.3 | Implementer | K5 | UI-05.2 | M09–M11 and MS01–MS09; Devices, status, suspend/resume, removal, settings, account controls and sign-out | Waiting |
| UI-06.1 | Implementer | K6 | UI-05.3 | S01–S03; linked, suspended, disconnected, stale and denied states drawn from actual capability and link data | Waiting |
| UI-06.2 | Implementer | K6 | UI-06.1 | S04–S06, S08 and SS01–SS10; privacy, selected apps, permissions, reliability, settings and safe disconnect; no S07 in manifest | Waiting |
| UI-07.1 | Implementer | K1–K7 | UI-02.1 through UI-06.2 | Integrate all accepted paths, QA selectors and regressions; review remaining demo/legacy routes, reconcile every ledger key, freeze candidate SHA | Waiting |
| UI-07.2 | Working agent | K7 | UI-07.1 | Self-review fixed diff, risk, ADR boundaries, translations, consent, privacy and migration. Obtain additional review if required | Waiting |
| UI-07.3 | Implementer | K7 | UI-07.2 | Full Android and server builds on reviewed SHA; record artifact digests and build environment | Waiting |
| UI-07.4 | Working agent | K2–K7 | UI-07.3 | Local behavior precheck: isolated paired clients, upgrade, visual comparisons, accessibility and offline/error paths; record pass/fail per criterion | Waiting |
| UI-07.5 | Implementer | K7 | UI-07.4 | Exact local gate and Phase 23 replay matrix; confirm CI applicability and retain applicable results after precheck | Waiting |
| UI-07.6 | Working agent | K1–K7 | UI-07.5 | Reconcile final behavior results, then one overall self-assessment on the same commit. Identify missing independent evidence explicitly | Waiting |
| UI-07.7 | Product owner | K1–K7 | UI-07.6, user visual sign-off | Record final local acceptance or hold with rationale, approved deviations and links for every K; unresolved mandatory gates block acceptance | Waiting |
| UI-07.8 | Implementer | K7 | UI-07.7, delivery authorization | Verify authorized delivery, preserved evidence and resource disposition. Hand off accepted SHA to Phase 24; no automatic deployment | Waiting |

For each implementation leaf include affected controls, tests, automation updates and evidence together. A candidate change reopens affected tasks and repeats the fixed-candidate sequence. Append a dated line with task ID, old SHA, reason, new SHA and evidence when reopening. Never count an approved deferral as a passing test. If a required role or environment is unavailable, record the blocker and owner here before proceeding.

- 2026-12-16 · UI-02.1b to UI-02.1e · reopened at `7d9d882`: independent review FAIL (B1–B5). Records overstated the evidence, components were missing, default Material colors were used, and the Email keyboard action changed on live security forms. New candidate: pending.
