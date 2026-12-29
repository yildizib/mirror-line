# UI-RESTORE · Delivery record

[Plan](plan.md) · [Task register](tasks.md) · [Detailed subtasks](subtasks.md) · [Verification](verification.md)

## Current handoff note

2026-12-16 · **15/76 leaf tasks completed** — UI-01, UI-02.1 and UI-02.2a. The main agent is Product Owner and delegates to at most four subagents. Merged to `develop`: [#352](https://github.com/yildizib/mirror-line/pull/352) theme and languages, [#354](https://github.com/yildizib/mirror-line/pull/354) retained SMS records, [#355](https://github.com/yildizib/mirror-line/pull/355) client tests, [#356](https://github.com/yildizib/mirror-line/pull/356) Inbox rules, [#357](https://github.com/yildizib/mirror-line/pull/357) shared controls, [#358](https://github.com/yildizib/mirror-line/pull/358) 90-day link lifetime, [#359](https://github.com/yildizib/mirror-line/pull/359) fake FCM service. Each passed review, the local gate and QA; carried items are in the PR texts. In work: the visual pilot (UI-02.2), damaged call and notification rows, the pairing eligibility API, and account and link separation on one phone. Local evidence is under `.git/qa-evidence/ui-restore-*`. Phase 24 is recorded in [docs/tasks.md](../tasks.md#final-external-validation); live FCM is not verified. The user directed self-merge into `develop` after the gates pass, then branch and worktree cleanup.

- First step on resume: check the branch, any open PR and #346. Run the gate with `DOCKER_HOST` set to the Colima socket. Do not start redesigned screens before the UI-02.3 decision.
- Known gaps: sign-in copy and its plural wait message are now in EN and TR (UI-02.1b); the plural wait message has no device test, because client resources are not visible to androidTest and no rate-limit fixture exists. Account security, signed-in account actions, pairing and history screens still have English-only copy (UI-03 to UI-06); background notifications ignore the language override before Android 13.
- Device test gaps: Done on account deletion and on password reset (Done only closes the keyboard; the explicit button submits), the security proof step, and the change-email form for Next and Done have no device test yet. The launch and API transport foundation step (F2) must add them: it covers launch types, AppRoot, the LiveAccount split, and an injectable API transport and session contracts, which make a fake server possible. Until F2 lands these paths have code review only.

- Previous handoff: UI-02.1a was paused at user request on `feature/UI-RESTORE-refactor-plan`. Developer PID `31089` and its process group were verified stopped; no delivery was received. The prior session log is under `/tmp/mirrorline-sdlc.esjtaV7P/`. The [Developer preparation](shared-tools-preparation.md), [Architect opinion](architect-opinion.md) and [PO dispositions](decisions.md) remain applicable. The Architect exited after providing the read-only opinion; no ADR change was needed.
- Continue from the [capability audit](capability-audit.md). Preserve uncommitted shared theme, account controls, Compose Resources, client Gradle changes and desktop-only preview under `apps/client/`. Prior build and static checks were self-performed and do not satisfy independent gates. Do not roll out beyond the pilot without the user's visual decision.
- During the first preparation attempt, the Developer reported no tracked protected-path data and stopped before six-tool verification because local ignores needed correction. The PO authorized exact local exclusions; the later preparation report records completion.
- Beads: `mirror-line-ui` with main tasks `.1`–`.7` in order. The repository register owns detailed progress. Existing Phase 23 evidence is historical, not acceptance of the next build.

## Planning evidence

| Leaf | Inputs and method | Result |
|---|---|---|
| UI-01.1a | Historical design revision `47c37fe921536199ad0e30b474623afe66ff2785`, Kotlin `73d5120`. Preserve [historical reference](reference/README.md); use the [pinned prototype](https://github.com/yildizib/mirror-line/tree/47c37fe921536199ad0e30b474623afe66ff2785/tools/mobile-wireframe) rather than a mutable preview. | Visual and behavior baselines separated. No product code copied. |
| UI-01.1b | Enumerate [manifest](reference/03_SCREEN_MANIFEST.md) rows using the archived manifest parser's comma-separated variant rule, X component column and settings default. Compare IDs and state names with the archived [registry](https://github.com/yildizib/mirror-line/blob/47c37fe921536199ad0e30b474623afe66ff2785/tools/mobile-wireframe/src/screens.ts). | [252 unique state keys](states.md) across 96 IDs; 225 name matches on 89 IDs, 27 spec-only states on seven IDs. Static reconciliation, no runtime result. |
| UI-01.1c | Match client account, pairing and Android host anchors to the [inventory](screen-map.md); separate design intent from protocol and privacy constraints. | 96 IDs covered once. 25 investigation IDs grouped into 12 [capability decisions](decisions.md). Operational proof remains UI-01.2 work. |

## Implementation evidence

- UI-01.2a: local work item `mirror-line-ui.1`; branch `feature/UI-RESTORE-refactor-plan`, repository `/Users/yildizib/Projects/Personal/mirror-line`. GitHub `develop` and the local base matched `73d5120`. Java 21.0.12.1, Gradle wrapper 9.7.1, Android APIs 35 and 37 installed, Docker server 29.5.2. No hosted workflow at this base. Device and provider verification remain separate; no phone was modified for this slice.
- The repository root has an untracked daemon configuration requesting JDK 25. The initial Gradle invocation timed out. Left the file untouched and built from the archived base plus only the three client changes in `/tmp/mirrorline-ui-build.crcm1Acb` on Java 21. The initial isolated run caught a Detekt line-length finding; fixed it before retrying.
- Local build and static checks passed: `./gradlew :apps:android:assembleDebug :apps:android:assembleDebugAndroidTest ktlintCheck detekt --offline --console=plain`. Log: `/tmp/mirrorline-ui-build.crcm1Acb/verify-retry.log`. Instrumentation APK built, but no instrumentation was run. No visual or device acceptance is claimed.

- The development-only desktop preview is available with `rtk proxy ./gradlew :apps:client:run --args=--design-pilot` from a compatible build directory. It shows Welcome, Registration, Inbox and Source status using synthetic data, a TR/EN toggle and light/dark modes. Desktop compilation passed and the preview process started (`pilot-run.log`). This is not Android evidence or visual sign-off.
- The first live client resource has English and Turkish translations. Enabled Android resources for the KMP library after archive inspection showed the compiled strings were missing from the initial APK. The retry built debug and instrumentation APKs and passed ktlint and Detekt. Both `values` and `values-tr` resource entries are present in the debug APK. The build required a local `-Xmx2g` override after D8 exhausted the default heap; repository memory settings were unchanged. Log: `/tmp/mirrorline-ui-build.crcm1Acb/locale-assets.log`. The language picker and full string migration remain open.
- UI-02.1a: [theme specimen, font-license decision, and measured contrast](verification.md#ui-021a-theme-specimen). On the main checkout, `./gradlew :apps:android:assembleDebug :apps:android:assembleDebugAndroidTest :apps:client:compileKotlinDesktop ktlintCheck detekt --offline --console=plain` passed with local daemon/toolchain and heap overrides. On the disposable `MirrorLineUi021a` API 35 emulator, `AccountDemoTest.registrationVerificationRetryAndFirstSignInReachUnpairedHome` passed in light at 100% and dark at 200%. The Android APK matched the root build (`17178d8a58def7887f00e8acdc5fd96f87fea11f377d65177dca07e2d39cc1e1`). `project-root-verify.log`, `account-*.log`, and welcome captures are in the local `opencode/mirrorline-ui-build.ta5XLH/` evidence directory. This was solo verification of a work-in-progress diff, with synthetic content.
- UI-02.1b (partial): added Android app-language registration and EN/TR resources for welcome, registration, verification and mapped errors. The same root Gradle build and static checks passed. On API 35, `tr-TR` displayed Turkish after process restart and showed the translated missing-credentials error; `en-US`, unsupported `fr-FR` and System on the English emulator displayed English. `AccountDemoTest.registrationVerificationRetryAndFirstSignInReachUnpairedHome` passed after reset to System. `locale-verify.log`, `locale-*.xml`, and `account-localized.log` are in the same evidence directory. No real account, physical phone or pre-33 device was tested in this slice.

## Capability and visual decisions

The PO adopted the [G01–G12 scope dispositions](decisions.md#capability-queue--25-ids-12-decisions). The [state-level ranges and rationale](architect-opinion.md#k1-dispositions-proposed-for-ui-012f) are retained with that decision. Pilot visual approval is pending; record the user's decision below against the reviewed capture and revision.

| Date | Decision / state keys | Evidence | Choice and rationale | Owner / follow-up |
|---|---|---|---|---|

## Candidate evidence

Record exact base and candidate SHA, environment, artifact hashes, commands, exit codes, timestamps and redacted evidence links. Preserve failed candidate history. Label self-performed work. Do not claim external proof from local testing.

| Leaf / K | Candidate | State keys / scenario | Environment and inputs | Result and evidence | Remaining dependency |
|---|---|---|---|---|---|

## Final acceptance

Not assessed. No reviewed build, sign-off or local acceptance yet. Record K1–K7 separately, fixed SHA, visual decision, architecture assessment, build and checks, CI applicability, final behavior, quality assessment, exceptions, acceptance rationale and date. Do not mark Phase 24 complete here.

## Operational closure

2026-12-16 · User-authorized cleanup removed obsolete local feature branches 314, 315 and 335 USB, the 315 and 335 USB worktrees, and remote SMS branch `feature/309-android-sms` after checking [PR #310](https://github.com/yildizib/mirror-line/pull/310). Archived prior worktree contents and USB edits under `~/Projects/Personal/mirror-line-archive-20261216/`; they are archives, not active Git worktrees. The sole Git checkout is the main project directory. Retain the task's disposable AVD configuration and local evidence for resume. At delivery, record final PR/merge status and resource disposition separately from product acceptance.
