# MirrorLine V1 — Android UI/UX refactor summary

**UI-RESTORE · Phase 23A · Planning snapshot, 2026-12-16**

Restore the interactive mobile design in native Compose while preserving the current Kotlin application's authentication, encrypted delivery, device links, permissions and user data. A user should be able to set up both phones and return to the correct screen without developer commands or demo credentials.

Current progress, ownership and the next step live in the [task register](tasks.md) and [delivery record](delivery-record.md#current-handoff-note), not in this summary.

## Roadmap

```text
Phase 23   Accepted local Android candidate (73d5120)
   ↓
Phase 23A  UI-RESTORE
   ├── UI-01  Design inventory and capability analysis
   ├── UI-02  Design system and visual pilot
   ├── UI-03  Authentication and onboarding
   ├── UI-04  Pairing and permissions
   ├── UI-05  Main Phone
   ├── UI-06  Source Phone
   └── UI-07  Integration, regression and local acceptance
   ↓
Phase 24   External validation on the newly accepted candidate
   ↓
Release    Separate authorization required
```

Keep Phase 23 acceptance intact. It does not cover the changed UI. [Project roadmap](../plan.md) · [Phase 23A work item](../tasks.md#phase-23a) · [External validation](../tasks.md#final-external-validation)

## Scope at a glance

| Measure | Count |
|---|---:|
| Main tasks | 7 |
| Work packages | 23 |
| Detailed leaf tasks | 76 |
| Screen and component IDs | 96 |
| Required state entries | 252 |
| IDs and states in the interactive registry | 89 / 225 |
| IDs and states documented only in the specification | 7 / 27 |
| Capability decisions | 12 |

The design baseline is the [interactive prototype at 47c37fe](https://github.com/yildizib/mirror-line/tree/47c37fe921536199ad0e30b474623afe66ff2785/tools/mobile-wireframe). The [historical design documents](reference/README.md) are preserved in this directory. A12–A14, R08, P17, SS10 and X09 have no registered prototype screen. Their designs and behavior require review before inclusion. Registry matches do not establish working functionality.

## Main tasks and work packages

| Main task | Packages | Leaf tasks | Outcome |
|---|---:|---:|---|
| [UI-01](subtasks.md#ui-011) · Inventory | 2 | 9 | Every design state and existing live action has a destination or an explicit disposition. |
| [UI-02](subtasks.md#ui-021) · Design system | 3 | 11 | Shared native controls and four pilot screens receive visual approval. |
| [UI-03](subtasks.md#ui-031) · Authentication | 3 | 11 | Normal launch restores the right role or guides the user through setup. |
| [UI-04](subtasks.md#ui-041) · Pairing | 2 | 9 | Two phones pair securely and each capability has explicit consent. |
| [UI-05](subtasks.md#ui-051) · Main Phone | 3 | 12 | Users can find events, act on the correct Source and manage devices. |
| [UI-06](subtasks.md#ui-061) · Source Phone | 2 | 7 | Users can see and control what is actually shared. |
| [UI-07](subtasks.md#ui-071) · Acceptance | 8 | 17 | One fixed candidate is reviewed, tested and handed off with evidence. |
| **Total** | **23** | **76** | |

### UI-01 — Design inventory and capability analysis

| Package | Leaf tasks | Description |
|---|---:|---|
| UI-01.1 | 3 | Preserve the historical reference, reconcile all IDs and variants, and map Kotlin entry points and conflicts. Completed as a static inventory. |
| UI-01.2 | 6 | Confirm the execution base and environment, trace the twelve capability decisions, inspect history readers and approve scope. |

The inventory classifies 14 IDs for restyling, 29 for adaptation, 19 for new Compose presentation, 9 as shared components and 25 for investigation. Preserve Kotlin-only actions even when the reference has no corresponding screen. The 25 investigation IDs are not 25 confirmed missing features.

### UI-02 — Design system and visual pilot

| Package | Leaf tasks | Description |
|---|---:|---|
| UI-02.1 | 5 | Define theme, typography, localization, accessible controls, navigation and shared feedback. |
| UI-02.2 | 4 | Prepare deterministic references and compare native account screens and both role shells. |
| UI-02.3 | 2 | Obtain the user's visual decision and confirm the approved revision before rollout. |

| Visual reference | Target |
|---|---|
| Canvas / surface | `#F8FAF9` / `#FFFFFF` |
| Main / secondary text | `#1C2522` / `#66716C` |
| Accent / border | `#27765B` / `#E4E9E6` |
| Typography | Geist and Geist Mono, subject to availability and licensing |
| Grid / horizontal inset | 4 dp / 20 dp |
| Standard radius / control height | 14 dp / 52 dp |
| Minimum touch target | 48 × 48 dp |

Shared components include labeled inputs, password fields, buttons, device and event rows, status indicators, app bars, bottom navigation, dialogs, sheets, banners, snackbars, loading skeletons, empty states and recoverable errors. Support Turkish and English, scalable type and system/light/dark themes. Review Turkish first; runtime follows device language with English fallback and a per-device override.

**Pilot gate:** compare A02 Welcome, A04 Create account, M01 Inbox and S01 Source status against the reference, including adverse states. Review both role navigation layouts and get explicit user approval before extending the design to all screens.

### UI-03 — Authentication and onboarding

| Package | Leaf tasks | Description |
|---|---:|---|
| UI-03.1 | 3 | Separate demo and live entry, restore sessions and links, and handle role-specific navigation and back behavior. |
| UI-03.2 | 5 | Connect registration, sign-in, password guidance, email verification, resend cooldown, reset and recovery to actual service outcomes. |
| UI-03.3 | 3 | Guide role selection, existing-Main detection and approved Main transfer. |

```text
Launch → Read session and device link
         ├── Returning Main   → Inbox
         ├── Linked Source    → Status
         ├── Restore failed   → Safe retry, not silent sign-out
         └── New device       → Choose role
                                ├── Main   → Sign in or register → Verify as needed → Inbox
                                └── Source → Pair → Choose permissions → Status
```

A configured build must work from the launcher without an ADB flag. Preserve real code-based verification and show actual password requirements. Keep current-Main-approved transfer, which retains Source links, separate from reset and recovery, which may require re-pairing.

### UI-04 — Pairing and permissions

| Package | Leaf tasks | Description |
|---|---:|---|
| UI-04.1 | 5 | Cover device capacity, QR and manual entry, code comparison, approval, expiry, rejection, disconnect and re-pairing. |
| UI-04.2 | 4 | Explain Main notification access and Source capability groups, including denial, later revocation and settings recovery. |

**Source displays the QR or fallback code; Main scans or enters it.** This reverses the archived prototype's instructions to retain the current security protocol. Both phones confirm the comparison and Main explicitly approves. Sharing starts disabled. Camera denial leaves manual entry available.

Explain SMS, calls, selected-app notifications and optional contacts separately. Distinguish Android permission, user consent and actual service operation. Treat battery and manufacturer settings as recommendations, not mandatory grants.

### UI-05 — Main Phone

| Package | Leaf tasks | Description |
|---|---:|---|
| UI-05.1 | 4 | Combine authorized event histories, filter by type and Source, and preserve position during paging and retry. |
| UI-05.2 | 4 | Connect call details, SMS threads, drafts, SIM selection, send results, private notification previews and supported replies. |
| UI-05.3 | 4 | Show device status, battery and connectivity; manage suspension, removal, security, language, appearance and sign-out. |

Proposed tabs: **Inbox · Devices · Settings**. Each mirrored event identifies its Source. Equal timestamps, late events, repeated pages and reconnects must not produce duplicates or cross-device actions. If the current readers cannot supply a complete combined feed, keep working histories reachable and obtain approval for any new contract.

### UI-06 — Source Phone

| Package | Leaf tasks | Description |
|---|---:|---|
| UI-06.1 | 3 | Show real link and sharing status, scoped recovery actions, and accurate results after restart or revocation. |
| UI-06.2 | 4 | Manage privacy, selected apps, permissions, reliability, language, approved settings and explicit disconnection. |

Proposed tabs: **Status · Privacy · Settings**. The screen must distinguish active sharing from permission granted, disabled by choice, limited, suspended, stale and disconnected. Returning from Android settings is not proof that the requested change was made. Source sign-out must never silently remove a device link.

### UI-07 — Integration, regression and local acceptance

| Package | Leaf tasks | Description |
|---|---:|---|
| UI-07.1 | 2 | Reconcile every state and live action, integrate the paths and freeze one candidate. |
| UI-07.2 | 2 | Review the fixed diff, architecture, privacy, data preservation, translations and test coverage. |
| UI-07.3 | 2 | Build Android, instrumentation and server artifacts; record toolchain and SHA-256 digests. |
| UI-07.4 | 3 | Verify visual states, paired journeys and in-place upgrades with representative existing data. |
| UI-07.5 | 2 | Run the exact local gate, check CI applicability and reconcile Phase 23 evidence. |
| UI-07.6 | 2 | Assess final behavior and overall quality on the same candidate; label self-performed checks. |
| UI-07.7 | 2 | Record visual acceptance, exceptions and the local acceptance or hold decision. |
| UI-07.8 | 2 | Verify authorized delivery, preserve evidence, account for resources and hand off to Phase 24. |

Check TR/EN, themes, accessibility, large text, keyboard, back navigation, API 35/37 emulators and authorized Android 16/17 device comparisons. Exercise paired encrypted delivery, permissions, SMS, calls, notifications, offline recovery, restart and an in-place upgrade without clearing application data. Do not claim external validation from local testing.

## Capability decisions

| ID | Question to resolve |
|---|---|
| G01 | Can a pending registration change its email safely? |
| G02 | Is there an authoritative, non-blocking update source? |
| G03 | What session and redacted security history is actually available? |
| G04 | Which device identity and key provisioning steps can be shown truthfully? |
| G05 | Can the client display an authoritative device limit and eligibility result before pairing? |
| G06 | Which key, proof, synchronization and recovery states are observable? |
| G07 | Which service, battery and manufacturer settings can Android verify? |
| G08 | Can Source-side content privacy be enforced before upload? |
| G09 | Which notification, privacy and appearance preferences persist? |
| G10 | Can local history be managed without affecting phone originals, keys or pending work? |
| G11 | Can diagnostics be exported without exposing private data? |
| G12 | Is Source sign-out a supported action distinct from disconnecting? |

For each group, document inclusion, adaptation or approved deferral. Do not add fake controls, infer unsupported behavior or silently expand the backend scope.

## Project records and tracking

| Record | Purpose |
|---|---|
| [Plan](plan.md) | Scope, architecture, sequencing and K1–K7 acceptance criteria |
| [Main tasks](tasks.md) | Seven stages, 23 packages, owners and dependencies |
| [Detailed subtasks](subtasks.md) | 76 leaf tasks with prerequisites and exit evidence |
| [Screen map](screen-map.md) | 96 design IDs mapped to Kotlin entry points |
| [State ledger](states.md) | 252 evidence keys and destinations |
| [Decisions](decisions.md) | Design conflicts, capability boundaries and safe alternatives |
| [Verification](verification.md) | Pilot, behavioral, regression and candidate checks |
| [Delivery record](delivery-record.md) | Handoff, evidence, acceptance and resource closure |
| [Historical references](reference/README.md) | Design system, flows, manifest, components, copy and QA checklist |

GitHub #344 tracks Phase 23A, with stage issues #346–#351 for UI-02 to UI-07. Beads `mirror-line-ui` mirrors the stages and their 21 work packages. Phase 24 gets its trackers when it starts. The repository task register remains authoritative.

**Planning checks:** the original inventory reconciliation found 96 mapped IDs, 252 unique state keys, 23 work packages and 76 unique leaves. Dependencies, the original 156 local references and the preserved design snapshot were checked at planning time. These were documentation checks, not application tests.
