# UI-RESTORE — Android design restoration

**Phase 23A · Planning baseline, 2026-12-16.** [Roadmap](../plan.md) · [Work list](../tasks.md#phase-23a) · [Tasks](tasks.md) · [Delivery record](delivery-record.md)

Restore the mobile experience users saw in the interactive prototype, using native Compose and live Kotlin behavior. Someone setting up two phones should understand which phone signs in, what each phone shares, and how to recover from a failure without a developer command. A returning user should reach the right role, content and actions without losing their session, keys, drafts, links or privacy choices.

This is an implementation plan, not approval to ship, rewrite the protocol or enable new data collection. It fits between the historical [Phase 23 candidate](../features/F-335-final-local-candidate/plan.md) and [Phase 24](../tasks.md#final-external-validation). Preserve the old acceptance record. Requalify the changed candidate before external testing.

## What to use

- Behavior baseline: `73d5120964f4eb79c0f7ef8eb694925b8d473db8` on `develop`. Recheck against the implementation base. Phone-specific USB overrides are not product configuration.
- Visual reference: [interactive source at 47c37fe](https://github.com/yildizib/mirror-line/tree/47c37fe921536199ad0e30b474623afe66ff2785/tools/mobile-wireframe). The [reference folder](reference/README.md) is a historical snapshot of `docs/stitch-wireframe` from that revision, including bilingual copy. Its generation instructions, obsolete behavior and targets are not current engineering instructions. No dependency on a temporary server, Flutter or React in the app.
- For a fresh preview, export `tools/mobile-wireframe` **and** `docs/stitch-wireframe` together from that revision into a disposable directory, preserving their relative paths. From the exported tool directory use the lockfile, `rtk proxy npm ci --ignore-scripts` and `rtk proxy npm run dev -- --host 127.0.0.1`. Do not regenerate reference artifacts from the implementation under test.
- [Screen map](screen-map.md): Kotlin entry points and interaction constraints. [State ledger](states.md): unique evidence keys for every state. [Decisions](decisions.md): conflict resolution and conditional work. [Verification](verification.md): what must be demonstrated.

## Scope and sequencing

The [manifest](reference/03_SCREEN_MANIFEST.md) has 96 IDs and 252 state entries, including overlays. The prototype registry names **89 IDs / 225 states**. A12–A14, R08, P17, SS10 and X09 account for the other **7 IDs / 27 states**. These have no registered reference screen; do not invent screenshots or call them verified. Screen classifications: 14 restyle, 29 adapt, 19 compose, 9 shared, 25 investigate. The last group spans 56 states and overlaps the spec-only set. All states are accounted for in planning, not all are live feature commitments.

| Criterion | User outcome and failure boundary | Evidence producer, environment and stage |
|---|---|---|
| K1 | Each reference state maps to a real flow, a documented adaptation or a justified exclusion. Existing Kotlin-only actions remain reachable. | Planner: registry/manifest cross-check; implementer: capability and route audit on the selected base, UI-01. |
| K2 | Fields, controls, role navigation, spacing, typography, colors and feedback look consistent. Turkish and English remain readable with keyboard and large text. No test-only controls in user navigation. | Implementer: Compose states and redacted comparisons on emulator and available phones, UI-02. User reviews A02, A04, M01, S01 before rollout. |
| K3 | Launcher restores session or linked Source, never a demo by default. A new user chooses a role, verifies a Main account or joins as Source. Explain rejected input, offline retry, cooldown and transfer without leaking account existence. | Implementer: cold/warm start, recreation, registration and transfer on isolated Android and Docker/Mailpit, UI-03. |
| K4 | Source displays the offer; Main scans or enters the code. Match, expiry, rejection and removal preserve authorization rules. Sharing starts off. Grant or deny one capability without granting another or losing pairing. | Implementer: paired emulators, real platform prompts where available, permission and revocation checks, UI-04. |
| K5 | Main can find a Source, filter events, open the right detail and take only authorized actions. Stale or failed operations retain useful content and never duplicate a send. | Implementer: mixed fixtures plus real encrypted event paths, two Android clients and local server, UI-05. |
| K6 | Source can identify its Main, see whether each capability is actually sharing, adjust app selection and recover from denial, suspension or disconnect. | Implementer: linked and unlinked device, restart and settings round trip, UI-06. |
| K7 | Every included state has evidence or a resolved disposition; no prior supported flow silently disappears. One fixed candidate passes applicable local gates. | Implementer: UI-07 local checks and artifacts; user: visual acceptance; project owner: candidate and cleanup record. External results remain separate. |

## Architecture and migration

The [Architect's planning opinion](architect-opinion.md) recommends a presentation-only pilot, an isolated Android fixture and a separate read-contract checkpoint for K5. The PO adopted those boundaries: keep current live history routes, permissions and authority while proving the combined read model. This does not constitute acceptance of any code candidate and does not require changing an ADR. Follow [ADR 0001](../architecture/adr/0001-feature-boundaries.md), [ADR 0002](../architecture/adr/0002-trust-and-delivery.md) and [ADR 0003](../architecture/adr/0003-compose-presentation.md). Existing boundaries suffice for presentation. Escalate changes to trust, persisted data, shared contracts or the API before implementation.

1. Start at `apps/client/.../MirrorLineApp.kt` and `account/presentation/LiveAccount.kt`. Introduce role-specific navigation around existing entry points. Decide the initial destination using actual session/link state, not a saved tab or debug extra. A failed restore is not a logout. Never persist secrets in route arguments.
2. Extract shared Compose tokens, localized resources and controls from actual duplication. Keep per-feature routes, immutable screen state and actions. Retain application ports and constructor injection. No generic base ViewModel or global reducer. Keep preview fixtures outside live routes.
3. Keep Android permission launchers, QR capture, authentication, lifecycle, notifications, secure storage and endpoint selection in `apps/android`. Separate the local test environment from demo data. A normal launcher start on a configured build must not need `local_registration`; never hard-code a developer host, trust a test certificate in production or silently fall back to demo.
4. Replace one vertical path at a time, together with tests and affected QA selectors. Keep old entry points reachable until parity is demonstrated. Remove superseded presentation only after regression evidence. Preserve package identity, existing storage and key aliases. Roll back a slice by restoring its prior route, not by clearing data or downgrading a database.
5. No new backend, cryptographic scheme, migration, external service, dependency or destructive role switch is assumed. If an intended outcome cannot be supported, stop that slice, record the exact state and smallest needed change, and obtain scope approval. Do not substitute permanent imitation UI.

## Definition of done

The [task table](tasks.md) is authoritative. Resolve pilot choices and all conditional dispositions; retain TR/EN comparisons, behavior evidence, migration checks, review, gate results and resource disposition in the [delivery record](delivery-record.md). The [quality profile](../quality-profile.md) applies without relaxed thresholds. A new candidate, not the old SHA, must be accepted locally. External validation, signing, deployment and release are not authorized by this document.
