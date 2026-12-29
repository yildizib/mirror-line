# UI-RESTORE · Leaf task register

[Parent tasks](tasks.md) · [State keys](states.md) · [Decision gates](decisions.md) · [Evidence rules](verification.md)

This is the leaf section of the task table. Each heading is a parent ID in `tasks.md`. Each leaf inherits its parent's sole owner, K criteria, prerequisites and environment unless explicitly changed in the parent table. `Parent gate` means all dependencies in that parent row. Other dependencies are leaf IDs. Independent tasks may run in parallel, with at most four subagents. A parent closes only after all of its leaves and its parent exit check are satisfied. `State` is the current task status, not a test result. Record execution evidence in the [delivery record](delivery-record.md) by leaf ID and state key. Changes to scope or contracts require approval before their dependent work begins.

## UI-01.1

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-01.1a | Parent gate | Preserve the visual baseline and identify the current Kotlin candidate. | [Snapshot and immutable revisions](delivery-record.md#planning-evidence) available without a temporary directory. | Completed |
| UI-01.1b | UI-01.1a | Reconcile every manifest ID and variant with the interactive registry. | [Ledger](states.md): unique keys, 225 registry matches, 27 spec-only entries. | Completed |
| UI-01.1c | UI-01.1b | Map current entry points, conflicts and conditional work. | [Screen map](screen-map.md) covers every ID once. [Decisions](decisions.md) cover all 25 investigation IDs. | Completed |

## UI-01.2

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-01.2a | Parent gate | Record the execution work item, base, plan branch, tools, CI policy and disposable build environment. | [OpenCode Developer report](shared-tools-preparation.md) confirms shared-tool and local-path preparation for the repository root. | Completed |
| UI-01.2b | UI-01.2a | Trace G01–G04 from account routes to account and device contracts. | [Account and identity source audit](capability-audit.md); unapproved legal content remains out of scope. | Completed |
| UI-01.2c | UI-01.2b | Trace G05–G07: quota, key proof, synchronization, service notification, battery and manufacturer support. | [Quota, trust and permissions source audit](capability-audit.md); unknown status is not a grant. | Completed |
| UI-01.2d | UI-01.2c | Trace G08–G12: preview protection, preferences, storage scope, report export and Source identity. | [Privacy and settings source audit](capability-audit.md); no unsupported toggles or invented sign-out. | Completed |
| UI-01.2e | UI-01.2d | Inspect the three history readers, privacy filters, Kotlin-only actions and current test selectors. | [Reader audit](capability-audit.md#combined-inbox-dependency) identifies the contract gap. Detailed parity and automation remain in their destination slices. | Completed |
| UI-01.2f | UI-01.2e | Record scope decisions for all gaps, including seven spec-only IDs, and any extra product work. | Approved include/adapt/defer list by state range, alternative and owner. [Architect planning opinion](architect-opinion.md) received; [PO dispositions and follow-up IDs](decisions.md) recorded. | Completed |

## UI-02.1

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-02.1a | Parent gate | Define semantic light/dark colors, typography, spacing, elevation and shapes in shared Compose. Check Geist and mono font availability and redistribution terms. | [Theme specimen](verification.md#ui-021a-theme-specimen) and [local evidence](delivery-record.md#implementation-evidence): source checks pass; synthetic account flow passes at default light and 200% dark on API 35. | Completed |
| UI-02.1b | UI-02.1a | Establish TR/EN resources, plurals, dates, numbers, accessibility labels and locale override. | Merged through [PR #352](https://github.com/yildizib/mirror-line/pull/352) and [PR #357](https://github.com/yildizib/mirror-line/pull/357): EN/TR account copy, sign-in copy, the plural wait message, fallback, override and stored session. The plural message has no device test. Counted pairing copy follows in UI-04 to UI-06. | Completed |
| UI-02.1c | UI-02.1b | Build labeled inputs, secure fields, action buttons, progress, selection, rows, device badges and role navigation from pilot use cases. | [PR #357](https://github.com/yildizib/mirror-line/pull/357): review, independent test and QA passed for `ce87076`; 43 instrumented tests on API 30 and 35. The floating label is an [accepted deviation](decisions.md#accepted-deviations) until UI-02.3. | Completed |
| UI-02.1d | UI-02.1c | Define X01–X05 and X08 feedback: snackbar, banner, inline recovery, empty, full-page and skeleton. | [PR #357](https://github.com/yildizib/mirror-line/pull/357): X01 to X05 and X08 with tests for tones, recovery variants and retry. | Completed |
| UI-02.1e | UI-02.1d | Wire X06–X07 boundaries and conditional X09 states. Keep platform authentication outside the composable. | [PR #357](https://github.com/yildizib/mirror-line/pull/357): X06 including the security-sensitive confirmation. X07 and X09 follow the [PO disposition](decisions.md#ui-021e-disposition). | Completed |

## UI-02.2

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-02.2a | Parent gate | Capture bilingual references and deterministic inputs for A02, A04, M01 and S01. | 28 reference images in EN and TR with revision, frame size and state IDs, and synthetic fixtures; local evidence `ui-restore-346/pilot-reference/`. | Completed |
| UI-02.2b | UI-02.2a | Render welcome and registration in a preview-only shell. | Side-by-side A02 and A04 default, error and loading comparisons; keyboard does not obscure submission. | Waiting |
| UI-02.2c | UI-02.2b | Render both logged-in role shells, mixed Inbox and Source status. | M01 empty/populated and S01 active/limited/disconnected comparisons; show how existing dashboard and sharing actions remain discoverable. | Waiting |
| UI-02.2d | UI-02.2c | Compare reference and device layouts, with differences grouped by design token, component and flow. | Redacted pilot packet includes two languages, theme handling, navigation choice, accessibility differences and proposed changes. | Waiting |

## UI-02.3

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-02.3a | Parent gate | Review pilot visuals and D1 navigation, palette and terminology. | Explicit accept or revise decision referencing pilot build and captures, with affected screen keys. | Waiting |
| UI-02.3b | UI-02.3a | Confirm corrected pilot or accept the reviewed version without changes. | Approved pilot revision and remaining exceptions recorded before live rollout. If rejected, reopen UI-02.2. | Waiting |

## UI-03.1

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-03.1a | Parent gate | Separate live configuration from demo/preview entry in the Android host. | Launcher without intent extras reaches the configured real app; missing environment gives actionable non-demo feedback. | Waiting |
| UI-03.1b | UI-03.1a | Implement A01 restore routing for unknown, valid, expired, revoked, offline and linked Source states. | Cold/warm launch and process recreation retain correct identity; interrupted restore cannot silently clear a session. | Waiting |
| UI-03.1c | UI-03.1b | Wire role shells, A02 entry and back behavior, including invalid saved destinations. | Fresh, signed-out, returning Main and linked Source each enter the correct stack; back cannot cross roles or resurrect restricted content. | Waiting |

## UI-03.2

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-03.2a | Parent gate | Connect A03 and real sign-in outcomes. | Rejected, unavailable, throttled and other-Main responses yield different recovery actions; one request per submission. | Waiting |
| UI-03.2b | UI-03.2a | Connect A04 with confirmation, plain-language live policy and field-level errors under D4. | Check boundaries, invalid symbols, mismatch, retry and privacy. No logging, fake account-exists result or placeholder consent. | Waiting |
| UI-03.2c | UI-03.2b | Connect A05 and approved A06 path to actual codes, resend cooldown and back/edit. | Isolated Mailpit verification, wrong/expired code, resend failure and re-entry show real state; no assumed login. | Waiting |
| UI-03.2d | UI-03.2c | Complete A07–A09 and keep recovery distinct from reset. | Neutral request response; invalid proof cannot reset, success routes to required sign-in/reauthorization. | Waiting |
| UI-03.2e | UI-03.2d | Apply G02–G03 decisions to A10–A14 and associated settings entry points. | Approved states use trusted data, or exact removal/deferral is documented; no empty destination or counterfeit activity log. | Waiting |

## UI-03.3

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-03.3a | Parent gate | Wire R01–R02, R07 and conditional R08 into onboarding and returning-device routes. | Role explanations precede activation, Main can add a Source, joining Source never needs Main credentials. | Waiting |
| UI-03.3b | UI-03.3a | Map existing-Main rejection R03 to a transfer request and readable consequences R04. | Old Main remains active until approval; denial and back leave links intact. | Waiting |
| UI-03.3c | UI-03.3b | Complete R05–R06 using actual approval and device confirmation. | Isolated transfer proves old session invalidation, retained approved links and new sign-in; recovery path separately verified. | Waiting |

## UI-04.1

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-04.1a | Parent gate | Connect P01–P04 list, quota and introduction using G05 and current roles. | Empty, unavailable, at-limit and changed-limit outcomes use server evidence; current functions remain reachable. | Waiting |
| UI-04.1b | UI-04.1a | Render P05 on Source: QR, fallback code, expiry, cancel and explicit renew. | Verify actual expiry and single use; expired or canceled material never grants access. | Waiting |
| UI-04.1c | UI-04.1b | Implement P06–P08 on Main with camera rationale, denial and manual entry. | 4–4 code, invalid format, rate limit, expired entry and camera denial all recover without bypass. | Waiting |
| UI-04.1d | UI-04.1c | Connect P09–P12 and approved P17 verification states on both devices. | Mismatch, rejection and timeout leave no link. Success requires actual confirmation and starts with no shared categories. | Waiting |
| UI-04.1e | UI-04.1d | Cover P13–P16 already-linked, disconnect, canceled confirmation and clean re-pair. | No second Main link; authorized removal clears only scoped data, and stale credentials cannot resume access. | Waiting |

## UI-04.2

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-04.2a | Parent gate | Implement MP01–MP02 as optional notification permission and keep scan authority separate. | Granted, denied and permanently denied paths continue safely; no unrelated permissions requested. | Waiting |
| UI-04.2b | UI-04.2a | Separate Source selection, Android grant and running feature in SP01 and SP09. | No grants by default. Partial setup and saved choices survive return from settings and rotation. | Waiting |
| UI-04.2c | UI-04.2b | Connect SP02–SP04 and optional SP06 to call, SMS, listener and contact adapters. | Denial, unavailability and later revocation affect only related features. Granting OS access does not expand app consent. | Waiting |
| UI-04.2d | UI-04.2c | Apply G07 for SP05, SP07, SP08 and settings return. | Unknown OEM state, absent intent and unchanged setting all remain honest; no repeated coercive prompts. | Waiting |

## UI-05.1

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-05.1a | Parent gate | Build a read-only unified presentation of eligible SMS, call and notification events under D5. | [Read-contract proof](architect-opinion.md#d5--read-model-decision-and-blocking-proof) uses isolated reader outputs for stable ordering, duplicates, partial paging and revoked scopes. Synthetic states alone do not pass. | Waiting |
| UI-05.1b | UI-05.1a | Connect M01 to real data; show cached/empty/error/loading and Source labels. | Open one live event per supported type from correct Source. Refresh failure retains safe data, revocation hides restricted items. | Waiting |
| UI-05.1c | UI-05.1b | Implement M02 filters and restored selection. | Type and device filters combine; removed Source or empty results give a clear reset without crossing account scope. | Waiting |
| UI-05.1d | UI-05.1c | Implement M03 paging, retry and end state. | No skipped/duplicated events on overlapping pages or retry. No unexpected scrolling after back navigation or new arrivals. | Waiting |

## UI-05.2

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-05.2a | Parent gate | Render M04 call state, Source, SIM identity and valid actions. | Stale ringing events cannot trigger actions; unsupported targeted decline, answering or audio never offered. | Waiting |
| UI-05.2b | UI-05.2a | Implement M05–M06 lists, thread routing, scroll anchors and new-event indicator. | Identical recipients on different Sources stay separate; older-page retry retains position and private previews. | Waiting |
| UI-05.2c | UI-05.2b | Preserve new message, draft, subscription selection and M07 delivery outcomes. | Confirm correct Source/SIM, pending and expired behavior, cancellation and no duplicate send on retry or restart. | Waiting |
| UI-05.2d | UI-05.2c | Implement M08 app notification detail, redaction and reply lifecycle. | Only authorized active instances allow replies. Test hidden, unsupported, stale and revoked states. | Waiting |

## UI-05.3

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-05.3a | Parent gate | Connect M09–M10 device list, last known status, battery/connectivity and alerts. | Real versus cached state distinguished. Unknown age, inactive device and retry do not fabricate availability. | Waiting |
| UI-05.3b | UI-05.3a | Implement M11 removal and keep suspend/resume separate. | Cancel, failed authentication, disconnect and resume produce the applicable authorization and history result. | Waiting |
| UI-05.3c | UI-05.3b | Connect MS01–MS04 and MS06–MS08 to approved display, language, privacy and system controls. | Persist only supported settings. No orphan routes, storage loss or sensitive report exports. | Waiting |
| UI-05.3d | UI-05.3c | Wire MS05 and MS09 account security, password, email proofs, deletion, transfer and logout. | Verify confirmation and failure paths on disposable accounts. Back after sign-out cannot show old private data. | Waiting |

## UI-06.1

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-06.1a | Parent gate | Derive S01 status from real link, last contact, consent and Android capability. | Active, disconnected, suspended, stale and partial states differentiated; no polling added. | Waiting |
| UI-06.1b | UI-06.1a | Implement S02 category summaries and S03 attention routing. | A denied category has a scoped recovery action; disabled-by-choice is not a system failure. | Waiting |
| UI-06.1c | UI-06.1b | Exercise foreground return, process recreation, restart and remote revocation. | No false healthy state, unsolicited restart or silently widened grants; explain when sharing must be reopened. | Waiting |

## UI-06.2

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-06.2a | Parent gate | Connect S04–S06 privacy overview, application search, selection and G08 outcomes. | Test saved package selection, empty search, Android access loss and restart. Unselected app content remains excluded. | Waiting |
| UI-06.2b | UI-06.2a | Build SS01–SS03 settings, permissions and reliability routes sharing the real grant model. | Changing OS settings updates both Status and Settings without re-pairing. | Waiting |
| UI-06.2c | UI-06.2b | Complete SS04–SS07 and SS10 per gap decisions. | Language persists on this device only; no unsupported storage, update, diagnostic or key claims. | Waiting |
| UI-06.2d | UI-06.2c | Wire S08, SS08 and SS09 to supported Main details and explicit removal. | Removal consequences and cancellation verified. No implicit unlink on back, logout label or lost connectivity. | Waiting |

## UI-07.1

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.1a | Parent gate | Reconcile all reference keys, extra live actions, navigation and approved exceptions. | No unclassified or unreachable mandatory path. Remove duplicate control paths only after parity. | Waiting |
| UI-07.1b | UI-07.1a | Integrate presentation, host wiring, automation selectors and fixtures. | Combined targeted checks, no hard-coded test endpoints or test data on live routes; freeze one candidate and base SHA. | Waiting |

## UI-07.2

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.2a | Parent gate | Review fixed diff against ADRs, data scope, privacy, identity and error semantics. | Dated self-review with risks, findings, resolutions and exact SHA; record any independent gate still needed. | Waiting |
| UI-07.2b | UI-07.2a | Review migration and rollback, translation completeness, QA automation and evidence coverage. | All review blockers resolved on reviewed version or reopen the owning task. | Waiting |

## UI-07.3

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.3a | Parent gate | Build Android debug, instrumentation and server artifacts from reviewed commit. | Tool versions, commands and exit codes from clean checkout. | Waiting |
| UI-07.3b | UI-07.3a | Inventory artifacts and isolated fixtures. | SHA-256 digests and base/candidate match later tests; no personal device or production input used. | Waiting |

## UI-07.4

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.4a | Parent gate | Run included state captures, TR/EN, themes, keyboard, back navigation and accessibility. | Per-key side-by-side results with explicit failures and approved deviations. | Waiting |
| UI-07.4b | UI-07.4a | Exercise paired live account, transfer, encrypted sharing, retry, outage and revocation scenarios. | Criterion-level results on the same APK/JAR, no unauthorised action or duplicate accepted event. | Waiting |
| UI-07.4c | UI-07.4b | Upgrade representative non-empty installations and restart both roles. | Preserved session, keys, links, consent, drafts and protected data. Timestamped precheck for the same SHA. | Waiting |

## UI-07.5

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.5a | Parent gate | Run exact local gate and verify CI applicability after current precheck. | Preserve reports, coverage scope, exit codes and any required CI jobs/results, or justified CI non-applicability. | Waiting |
| UI-07.5b | UI-07.5a | Reconcile F1–F5 with new artifacts and changed inputs. | Replay changed evidence, cite matching retained results and explain all discrepancies. | Waiting |

## UI-07.6

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.6a | Parent gate | Compare final results with K1–K7 and the frozen candidate. | Per-criterion evidence, no mixing SHA results or crediting external validation. | Waiting |
| UI-07.6b | UI-07.6a | Assess overall quality, remaining risk and independent evidence requirements. | One labeled local assessment; hold on missing required checks or unresolved failures. | Waiting |

## UI-07.7

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.7a | Parent gate | Confirm pilot and final visual decisions, evidence accessibility and exception scope. | Record user decision and links for the actual candidate. | Waiting |
| UI-07.7b | UI-07.7a | Record local acceptance or hold, with rationale and owner of remaining work. | Positive decision requires all mandatory local results, fixed SHA and no unresolved acceptance blocker. | Waiting |

## UI-07.8

| Leaf | Depends on | Work | Completion evidence | State |
|---|---|---|---|---|
| UI-07.8a | Parent gate | Confirm authorized delivery target, merge outcome and any resulting tree change. | Verify delivered tree or return changed candidate to review. Preserve evidence outside task resources. | Waiting |
| UI-07.8b | UI-07.8a | Account for disposable environments and hand off to Phase 24. | Document removed, retained or pending resources and owners, exact accepted SHA, Beads reconciliation and external prerequisites. | Waiting |
