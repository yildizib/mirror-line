# UI-RESTORE · Initial capability audit

Source inspection at `73d5120`; not runtime verification. The dispositions below define the initial visual pilot scope under the user's solo execution authorization. They do not approve new backend behavior or final exclusions for a release candidate. [Decision gates](decisions.md) · [Task register](subtasks.md)

| Gate | Evidence in the current implementation | Proposed disposition |
|---|---|---|
| G01 | `RegistrationController` exposes registration, verification and resend, not a pending-email change. `AccountSecurityController` has a distinct authenticated operation. | Adapt: keep the existing registration route and resend; defer a pending-address change until scoped. |
| G02 | No version/update provider found in current client routes. | Defer update UI. Do not invent a store destination. |
| G03 | `SessionController` checks, refreshes and revokes the current session. No session list or audit feed in that contract. | Keep current-session controls; defer the directory and activity feed. |
| G04 | `MainActivity` wires Android pairing keys; device identity and proof are part of the pairing and delivery paths. | Explain actual progress inline, not a separate invented provisioning action. |
| G05 | `PairingQuotaConfiguration` defaults to five server-side, and `PairingTransactions` enforces it. `LinkLifecycleGateway` supplies linked devices, not maximum or eligibility. | Display observed links; defer exact capacity and preflight until a real contract exists. |
| G06 | `PairingGateway` supplies exchange progress; `DeliveryKeyCheck` concerns delivery trust. No user-facing rotation schedule or generalized sync status found. | Map known comparison results; defer unavailable key/sync indicators. |
| G07 | `AndroidSmsNotificationAccess` requests Android notification access. No battery exemption or vendor auto-start adapter found. | Keep actual grants. Defer unsupported settings shortcuts and status claims. |
| G08 | `AndroidNotificationGrants` persists selected apps by consent and link scope. `AndroidNotificationHistory` persists local receiver preferences. | Retain both; defer any new Source-side preview transformation until the sharing contract is verified. |
| G09 | `AndroidSmsInbox` exposes local SMS privacy/retention; `AndroidNotificationHistory` exposes notification preferences. | Surface existing controls only; do not substitute receiver preferences for OS permission or Source consent. |
| G10 | The stores expose scoped retention and individual operations, not a generic clear-all action. | Defer generic deletion. Preserve phone originals, keys and pending operations. |
| G11 | No established redacted support report contract in current routes. | Keep useful in-app states; defer report export. |
| G12 | `SourceConsentRoute` supports explicit disconnect with link/key consequences. | Keep disconnect separate; do not add a Source sign-out alias. |

## Pilot disposition

Use the groups in the [state ledger](states.md) as the scope boundary. G01, G04, G05, G06, G07, G08 and G12 adapt to existing behavior; keep only the verified UI facts listed above. G09 includes existing switches only. G02, G03, G10 and G11 defer the unsupported flows or new data contracts. Keep existing supported actions reachable in every group. The seven spec-only IDs are covered by G03 (A12–A14), G04 (R08) and G06 (P17, SS10, X09). Do not draw them as functional pilot screens. Reopen the impacted task if a missing capability becomes necessary for acceptance; record the separate scope decision before changing an API, persistence or trust rule.

## Combined Inbox dependency

`DeliveryEventGateway` exposes three different reader shapes: scoped SMS conversations, scoped call entries and scoped notification history. They are not a common ordered, paginated event feed. Call history uses observation time; notification history identifies a notification instance; SMS is grouped by Source, SIM and conversation. A preview can render a synthetic mixed feed, but it does not prove global ordering, stable paging or correct privacy filtering. UI-05.1 must establish those semantics before replacing the existing histories. Keep each existing history and its actions reachable in the meantime.

`tools/qa/local-stack/paired_android.py` depends on launcher flags and English sign-in, pairing and link labels. `SignInAccessibilityTest` locates editable nodes by label and checks live-region feedback. Preserve both paths until their automation can be updated in the owning slice.
