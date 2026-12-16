# UI-RESTORE · K1 — Android screen mapping

[Plan](plan.md) · [State ledger](states.md) · [Gap decisions](decisions.md)

Static planning inventory, not runtime verification. Reference: 47c37fe [manifest](reference/03_SCREEN_MANIFEST.md); implementation anchors at 73d5120. Each ID inherits its manifest states. A row identifies the closest owner, not a claim that all variants exist. Adapt = preserve a live flow but change the design interaction. Restyle = reuse a feature entry point. Compose = new presentation over existing capabilities. Investigate = data or product dependency unresolved; do not ship fake behavior. Shared = component, not its own navigation destination.

| IDs | Proposal | Closest anchor / boundary | Implementation constraint or check |
|---|---|---|---|
| A01 A02 | Adapt | MainActivity, MirrorLineApp, LiveAccount | Resolve actual session/link on launch; debug preview explicitly opted in. Do not mistake network failure for sign-out. |
| A03 | Restyle | SignInRoute, SignInViewModel | Preserve rejected, throttled, unavailable and existing Main outcomes separately. |
| A04 | Adapt | RegistrationRoute, RegistrationViewModel, RegistrationPasswordPolicy | Live 8–128, ASCII upper/lower, digit and hyphen/underscore; test parity with server. Confirm password locally. Terms and consent require approved copy and scope. |
| A05 | Adapt | RegistrationRoute, LocalAccountApi | Use actual code, cooldown, retry, then sign-in; no assumed session or link-based verification. |
| A06 | Investigate | Registration and ChangeEmail are distinct | Do not substitute authenticated change-email for pending registration. |
| A07 A08 A09 | Adapt | AccountSecurityRoute, ResetPassword | Maintain neutral response and code-based reset; distinguish recovery from reset. |
| A10 A11 MS07 SS06 | Investigate | Version/update provider | No fake version, download target or update result. |
| A12 A13 A14 | Investigate | SessionLifecycle, account API | Current session is not a multi-session directory or security event feed. |
| R01 R02 | Adapt | LiveAccount, MirrorLineApp | Keep Source setup reachable without signing in as Main. Do not automatically grant sharing. |
| R03 R04 R05 R06 | Adapt | SignInViewModel, PrimaryTransferRoute | Require current Main approval; explain preserved links and old session invalidation. No destructive replacement. |
| R07 | Compose | LiveAccount, PrimarySourceLinks | Real empty state links to setup. |
| R08 | Investigate | MainActivity, AndroidPairingKeys | Explain only actual identity/key lifecycle; no synthetic registration step. |
| P01 M09 M10 | Compose | PrimarySourceLinks, PrimaryDeviceStatus | Show unknown or stale status honestly. Render quota only from authoritative data. |
| P02 P03 | Investigate | PairingQuotaConfiguration, PairingTransactions | Configurable default 5; verify preflight/count exposure separately from final enforcement. No hard-coded eligibility. |
| P04 P05 P06 P07 | Adapt | PairingRoute, PairingQrControls | Source generates offer; Main scans or types code. Invert prototype instructions and camera recipient together. Preserve manual fallback without camera access. |
| P08 P09 P10 P11 P12 | Restyle | PairingViewModel, PairingRoute | Expiry, mismatch, retry, approval and confirmation on both devices. No automatic grant on success. |
| P13 P14 P15 P16 S08 SS08 | Adapt | SourceConsentRoute, SourceConsentViewModel | Keep confirmation and key cleanup. Verify exact reauthentication support; do not claim unimplemented challenges. |
| P17 SS10 | Investigate | PairingTrust, DeliveryKeyCheck | Only expose verified status; no raw keys, fabricated health or private diagnostics. |
| MP01 MP02 | Adapt | Android notification controls and QR controls | Notification consent separate from optional Main camera access on scan. |
| SP01 SP09 S01 S02 S03 SS02 | Compose | SourceConsentRoute, SourceDeviceStatus | Distinguish link, consent, Android grant, running service and actual sharing. Retain suspended and removed states. |
| SP02 SP03 SP04 SP06 | Adapt | SourceCallControls, AndroidSmsControls, AndroidNotificationControls, AndroidSmsContactAccess | Preserve feature-specific grants; check contact scope before presenting it. Denial is recoverable. |
| SP05 SP07 SP08 SS03 | Investigate | Android service and OS settings integration | Confirm available service, battery and OEM actions; never present recommendations as compulsory permissions. |
| M01 M02 M03 | Compose | PrimarySmsHistory, PrimaryCallHistory, PrimaryNotificationHistory | Separate histories exist. Verify common ordering, stable IDs, privacy and paging before promising a merged feed. Keep details accessible if blocked. |
| M04 | Restyle | PrimaryCallHistory | Show only valid live actions; no unsupported targeted decline. |
| M05 M06 M07 | Restyle | PrimarySmsHistory, SmsComposeActions, SmsDraftControl | Preserve Source/SIM identity, drafts, pending send and scroll. Verify older-page support. |
| M08 | Restyle | PrimaryNotificationHistory | Preserve redaction, expiry and authenticated reply availability. |
| M11 | Restyle | PrimarySourceLinks | Distinguish suspension from removal. Confirm destructive effect. |
| S04 S05 | Compose | SourceConsentRoute, AndroidNotificationGrants | Show actual selected packages, persisted consent and Android access independently. |
| S06 | Investigate | Manifest explicitly describes planned controls | Do not conflate local preview privacy with Source-side redaction. |
| MS01 SS01 | Compose | LiveAccount, SourceConsentRoute | Separate role-specific settings and back stacks. |
| MS02 MS03 | Investigate | Android notification preferences, SmsPrivacyControl | Verify which controls are persisted and where each applies. |
| MS04 SS04 | Investigate | AndroidDeliveryStore, SMS and notification stores | Clarify local history vs device originals; no generic delete-all action. |
| MS05 | Restyle | AccountSecurityRoute | Preserve change password/email, recovery and account deletion, not only prototype options. |
| MS06 SS05 | Compose | Shared localized Compose resources | TR/EN parity; system language, English fallback, persist device override per decision 110. |
| MS08 SS07 | Investigate | Diagnostics and privacy | No raw logs or secrets. Needs explicit scope. |
| MS09 | Restyle | SessionViewModel, SessionLifecycle | Preserve session revocation and offline semantics. |
| SS09 | Investigate | SourceConsentRoute | Unlinking is not sign-out. Do not silently remove keys. |
| X01 X02 X03 X04 X05 X06 X07 X08 X09 | Shared | AccountControls, feature UiState and Android authentication | Preserve data on retry; errors announced once; use real device authentication, not imitation. |

## Pilot review checklist

- A02: on fresh launch show localized account actions and a discoverable Source path. No test banner or hidden ADB requirement in the intended user build. Keep endpoint selection separate from UI work.
- A04: visible field errors, keyboard-safe submit, live requirements and no password disclosure. Synthetic `Abc-1234` satisfies the server policy; `Abc!1234` fails the punctuation rule. Never log either input from a real form.
- M01: compare a fixed mixed-event fixture and empty state against the reference; separately prove a live event opens the correct Source detail. Fixture approval does not prove live merging.
- S01: compare linked, limited and disconnected states. A denied grant must not silently revoke the link or show sharing as active.
- Compare at reference viewport and real device sizes in TR/EN. Capture redacted before/reference/after evidence per state. Get visual approval before scaling. No screenshots of private account or message content.
