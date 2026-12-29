# UI-RESTORE · Verification and acceptance

[Plan](plan.md) · [Work packages](tasks.md) · [Leaf tasks](subtasks.md) · [State keys](states.md) · [Evidence record](delivery-record.md)

These are planned checks, not results. Apply the [quality profile](../quality-profile.md) at the execution base. Record the actual commands, versions, SHA, inputs, locale, artifact digests, exit status and links. Keep private content, codes, credentials, real device identifiers and original phone messages out of artifacts. Obtain authorization before any personal-device install, account change or external service use.

## Visual pilot

Use the [token and layout reference](reference/00_DESIGN.md), [controls](reference/04_COMPONENT_CONTRACTS.md), [copy](reference/06_COPY_TR_EN.md) and [checklist](reference/08_QA_CHECKLIST.md), adjusted by the [current decisions](decisions.md). Compare the same state and fixture, not a browser full of prototype navigation against a phone screenshot. Use 412×915 as the design frame; include narrow and wider device layouts in the 360–480 reference range. Translate spatial units to Android dp and scalable type to sp. Respect safe areas, keyboard, accessibility and platform prompts rather than scaling a screenshot.

| Pilot | Required comparison | Reason to reject |
|---|---|---|
| A02.01 | Main welcome, hierarchy, both account actions and a clear path back to Source setup | Demo credentials, ambiguous role or inaccessible action |
| A04.01–05 | Registration, password guidance, focused error, submit progress and offline retry, adjusted for D4 | Hidden requirement, false account-existence claim, lost input, duplicate request or covered submit |
| M01.01–05 | Inbox and navigation, mixed Source labels, loading, empty, cached and failed views | Private content exposed, missing Source, stale action or loss of usable cached rows |
| S01.01–03 | Linked, attention and disconnected status with role tabs and next action | Stale state called active, permission denial interpreted as unlink or no recovery path |

For each pilot include reference and candidate, TR/EN, theme, viewport, fixture, visible differences and user decision. The reference is light; dark mode needs its own contrast and hierarchy review. Start with the 4-unit grid, 20-unit side inset, 52-unit controls, 48-unit minimum targets, 14-unit standard radius, semantic surface/ink colors and `#27765B` light accent. Check focus order, TalkBack labels and single announcements, large type, icon meaning, text wrapping, scroll, bottom inset, IME actions and back navigation. A mismatch needs a fix or a dated, scoped decision, not a fabricated similarity percentage.

### UI-02.1a theme specimen

The shared Compose theme retains the reference's Forest Signal action color in light mode (`#27765B`), 20 dp screen inset, 52 dp control minimum, and 14 dp control radius. It uses 18 dp grouped cards with a 2 dp shadow and 24 dp dialog shapes. The dark palette is a proposed adaptation of the light-only reference. The device specimen uses 24/30 sp screen titles, 18/24 sp section titles, 15/22 sp body, 16/22 sp actions, and 14/20 sp supporting text.

[Geist and Geist Mono are available from upstream](https://github.com/vercel/geist-font/releases/tag/v1.10.0) under the [SIL Open Font License 1.1](https://github.com/vercel/geist-font/blob/v1.10.0/OFL.txt), which requires retaining the license and copyright notice when redistributing the fonts. The pilot bundles no font assets: it uses the platform sans-serif as the working fallback. A dedicated code specimen and selection of a mono face belong with the verification input.

| Foreground / background | Light contrast | Dark contrast |
|---|---:|---:|
| Primary action label / fill | 5.48:1 | 5.97:1 |
| Primary text / surface | 15.71:1 | 13.70:1 |
| Secondary text / surface | 6.94:1 | 9.57:1 |
| Error text / screen background | 6.23:1 | 10.61:1 |
| Error container text / fill | 9.30:1 | 7.27:1 |
| Field outline / surface | 5.07:1 | 6.20:1 |

Ratios use sRGB relative luminance on opaque color pairs. The API 35 specimen checks default light and dark at 200% font scale using synthetic account content. This is targeted local evidence; UI-02.2 still owns the four-screen comparison and UI-02.3 the user's visual decision.

### UI-02.1 shared controls and locale

**Superseded by the evidence of [PR #357](https://github.com/yildizib/mirror-line/pull/357):** review, independent test and QA passed for `ce87076`, with 43 instrumented tests on API 30 and API 35. The earlier results below were self-performed on 2026-12-16 with disposable API 30 and API 35 emulators and synthetic content. Changed Compose and Android host lines are unmeasured because Kover does not cover them. `AppLanguageTest`, `DesignSystemTest` and `AccountDemoTest` passed, 13 tests on each. `ktlintCheck` and `detekt` passed.

| Behavior | Evidence |
|---|---|
| Language override | System, English and Turkish; survives activity recreation on both and process restart on API 30 (manual); the stored session is unchanged |
| Controls | Loading button disabled and announced at 200% text; password reveal; IME Next moves focus and Done submits; switch row respects disabled; role tabs labeled and selected |
| Feedback | Retry keeps content with one live region; skeleton is one loading item; snackbar action; cancelling a confirmation has no effect |

The unsupported-locale fallback was checked with French on API 35 (see the delivery record). Physical devices, TalkBack speech and real account traffic were not exercised.

## Evidence per slice

| Area | Positive and adverse inputs | Observable result |
|---|---|---|
| K1 inventory | Historical manifest, interactive registry, current source and extra live actions | One evidence key per state, actual entry point and approved disposition. No implied proof for spec-only states. |
| K2 visuals | Synthetic previews, two locales, system/light/dark, long text, large font, TalkBack, keyboard | User signs off on pilot. Compare every included state and retain findings by key. Use deterministic inputs for non-triggerable visual variants. |
| K3 identity | New install, upgrade, valid session, expired/revoked session, offline restore, verified test account, invalid password, resend, transfer cancellation and approval | Normal launcher works without hidden flags. Stable role and correct session after restart. No credential leakage, silent reset or duplicate submission. |
| K4 pairing | Fresh, expired, canceled, reused and mismatched offers, denied camera, limited permission, suspended/revoked link | Both roles confirm; only authorized scope can send. Permission denial leaves the link intact. Real camera testing is separate from injected emulator input. |
| K5 Main | Mixed event types and Sources, equal times, retries, pagination, offline cache, stale actions, privacy, SIM selection and reply | No duplicates, cross-Source action or unauthorized replay. Correct thread and position on return. Test communications only with synthetic data or approved fixtures. |
| K6 Source | No grants, partial grants, Android setting changes, package changes, restart, loss of contact, reconnect, removal | Status reflects actual sharing. No automatic permission expansion. Source selection survives restart; removed device loses access without deleting phone originals. |
| K7 migration | Install prior compatible build on disposable clients, seed test data, upgrade in place to same-signature candidate, restart and reconnect | No uninstall, app-data clear or new keys to mask failures. Check session, link, keys, consent, history, drafts, pending outcomes and privacy; recheck after restart. |

## Build and candidate order

1. During each slice run targeted Kotlin state/UI and relevant instrumentation checks. Update automation along with navigation; use semantic identifiers plus asserted real copy, not brittle English-only coordinates. Freeze source, then self-review before building the integrated candidate. Identify any independently required gates separately.
2. Build from reviewed source: `rtk proxy ./gradlew :apps:android:assembleDebug :apps:android:assembleDebugAndroidTest :apps:server:bootJar`. Record APK, instrumentation APK and server JAR SHA-256. Use Gradle `ktlintCheck detekt` and profile checks. Confirm exact tasks and device targets on the selected base. Never run an unscoped device-install command against personal phones.
3. Before any mandatory CI, run the local behavior checks on matching artifacts. Use the [isolated server](../features/F-322-local-qa-environment/plan.md), [paired emulator procedure](../features/F-323-paired-emulator-smoke/plan.md), [offline recovery](../features/F-325-offline-sync-recovery/plan.md), [privacy](../features/F-327-local-privacy/plan.md), [lifecycle](../features/F-330-android-lifecycle-recovery/plan.md) and [accessibility](../features/F-332-android-accessibility/plan.md). Verify API 35/37 compatibility; Android 16/17 visual checks when authorized do not close the external device protocol. Record which evidence is synthetic, emulator, or physical.
4. In a clean detached checkout run `rtk proxy tools/qa/verify --candidate <full-sha> --base <full-sha> --evidence <new-absolute-directory-outside-checkout>`. Review the [profile](../quality-profile.md) coverage report scope: JVM coverage does not measure Compose UI or native targets. No mandatory hosted CI job is defined at the planning base. Recheck at execution, do not add a workflow. If a job becomes mandatory, obtain required pre-approval, record run URL and criterion results on the same candidate before final assessment.
5. Apply [Phase 23 F1–F5](../features/F-335-final-local-candidate/plan.md): clean gate and artifacts, paired Android and outage/revocation/restart, backend health and recovery, workload/soak and compatibility, resource closure. Reuse only matching digests and relevant fixture inputs; repeat affected checks. Record final behavior before overall quality assessment. A source or target change reopens affected review, build, test and acceptance steps.
6. Record user visual decision and local acceptance on the exact candidate. Keep each resource with owner and reason until evidence is durable. After authorized delivery remove only verified task-owned resources. Hand the accepted revision to Phase 24 without marking carrier, live FCM/mail, VPS, 24-hour soak, signing or deployment as completed.
