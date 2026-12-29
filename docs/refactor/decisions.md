# UI-RESTORE · Product and capability decisions

[Plan](plan.md) · [Screen map](screen-map.md) · [State keys](states.md)

The prototype governs visual intent, not authorization. The [V1 decision record](../plan.md), accepted ADRs and verified live contracts take precedence for identity, consent, privacy and data loss. Proposed visual overrides are explicit below; they do not rewrite historical decisions. A design review must not be used to approve a new security policy.

## Cross-cutting rules

**D1 — Navigation and theme.** Pilot the prototype's Main tabs (Inbox / Devices / Settings) and Source tabs (Status / Privacy / Settings), not two duplicate menus. Keep device summaries and quick add in Devices, event categories in Inbox, and Source sharing/connection and recovery together on Status. Preserve the dashboard's useful information, independent history access and back/scroll state per role. A fresh Android install chooses a role; the Main path shows A02 sign-in and registration, while Source can join without a Main login. No automatic role change. A confirmed change that would erase local data needs its own reviewed flow.

The three-tab layouts and mineral/forest light palette differ from earlier V1 decisions 101–103 and 109. **Pilot decision:** present the four comparisons and navigation mockups for explicit visual sign-off before scaling. Keep system/light/dark preference, use contrast-checked dark tokens rather than inverting screenshots, and record any alternative here. Use “Ana Telefon” / “Main Phone” and “Kaynak Telefon” / “Source Phone”; `Primary` remains an internal identifier. Turkish first for design review. English (`en`) and Turkish (`tr`) are the initial supported languages, confirmed 2026-12-16. Runtime follows the device locale with English fallback and an explicit per-device override (decision 110). Store copy in Compose Resources (`values` for English, `values-tr` for Turkish) and localize dates, numbers, plurals and accessibility labels. Adding a locale should require translations and a picker entry, not changes to screen branching or domain models. No implicit change to email delivery or server language contracts.

**D2 — Pairing.** Override the archived speaker/reader assignments in P04–P07 and MP01. [Current pairing](../features/F-303-device-pairing-authorization/plan.md) and decisions 121–126 require Source to present a single-use three-minute offer. Main scans on demand or enters the 4–4 code; denial of camera access leaves manual entry usable. Keep attempt limits, key comparison on both devices, explicit Main approval and rejection paths. No pairing from a code alone. No sharing by default. Do not use an animation, static fixture or timer as proof of approval. Update both languages and both devices together.

**D3 — Account authority and local data.** Distinguish current-Main-approved transfer (old session ends, linked Sources retained) from recovery/reset (reauthorization and re-pairing where required). Do not implement R04–R06 as a forced replacement. Use actual Android device confirmation where required, not a simulated password sheet. Main removal is not suspension; suspension is not a connection outage. Distinguish Main sign-out, Source disconnect and account deletion. Explain local key/data effects before confirmation. Never delete original phone data. Preserve existing safety checks even when the prototype has fewer steps.

**D4 — Entry and authentication.** Code-based verification and reset supersede the prototype's emailed links. Present requirements from the real policy; confirmation is local. Never infer that an address exists if the API is intentionally neutral (including A04.04). Preserve safe form fields on recoverable failures; no logging or durable storage of passwords or codes. Unapproved terms URLs, consent receipts and policy text must not be fabricated; legal dependencies require a separately approved owner and content. Do not block an existing working form on a placeholder checkbox.

**D5 — Inbox.** Use authorized, already decrypted client projections. Prove an event's identity across type, Source and stable record ID, deterministic tie-breaking for equal timestamps, deduplication across refresh and page boundaries, and handling of late events. Preserve source/SIM context, drafts, unread status and preview redaction. Cached items must not imply that live actions are available. Filters must not reveal revoked content. Only claim a complete page when the backing readers can supply it. UI-05.1a must prove safe event identity, ordering, bounded read completeness, privacy and revocation using real isolated reader outputs before M01–M03 go live. Pilot fixtures do not satisfy this checkpoint. If a reliable combined timeline needs new persistence or a protocol change, retain separate working histories and bring the missing contract to the owner; K5 cannot silently pass as a merged inbox.

## Capability queue — 25 IDs, 12 decisions

UI-01.2 owns the audit. For each group, inspect the current gateway, adapter and authorized data on the selected base. Record **include** with proof, **adapt** with an equivalent safe result, or **defer** with user agreement and follow-up ID in the delivery record. For this refactor, the PO adopted the [Architect's state-level dispositions](architect-opinion.md#k1-dispositions-proposed-for-ui-012f) on 2026-12-16: adapt G01, G04–G08 and G12, include existing controls only for G09, and defer unsupported G02, G03, G10 and G11 flows. Existing supported actions always remain available. Reserve `UI-RESTORE-F01` through `UI-RESTORE-F12` (same number as the G gate) as follow-up candidate IDs for the unapproved contracts described in the opinion. These are not implementation tasks or authorization to expand scope; create standalone work only if requested. No new backend behavior is approved.

| Key | IDs | Decision boundary and safe fallback | Proof to include the full design |
|---|---|---|---|
| G01 | A06 | Pending registration is not authenticated email change. Keep back/edit and existing resend behavior; avoid account enumeration. | Show pending identity, old-code invalidation and neutral duplicate response with isolated accounts. |
| G02 | A10 A11 MS07 SS06 | No fabricated release, forced update, store URL or current-version claim. Omit new checks without a trusted provider. | Verified version source, offline startup unaffected, defer exactly one version, manual retry. |
| G03 | A12 A13 A14 | Retain current-session controls. Multi-session visibility and redacted history require an authorized contract; do not derive sessions from Source links. | Current/other distinction, revoke failure and success, scoped history with no IP, location, tokens or private content. |
| G04 | R08 | Explain actual identity and key setup inline. Do not register a second device or export key material. | Bind displayed progress to real provisioning outcomes including failed retry. |
| G05 | P02 P03 | Server quota is configurable, default five Sources. Count links only as observed; never hard-code the maximum or mark eligibility as confirmed offline. Preserve final server enforcement. | Demonstrate authoritative preflight, changed quota on commit, non-default limit and unknown state. Gate quota-specific P01/P12/M09 variants too. |
| G06 | P17 SS10 | Surface verified proof and sync results only. Unknown is not healthy. No invented rotation deadline, mailbox or replay indication. Applies to X09. | Match every status to a real event, recovery and redacted copy; no raw keys or infrastructure detail. |
| G07 | SP05 SP07 SP08 SS03 | Distinguish service visibility, battery policy and vendor settings. An opened settings page does not mean permission granted. | Check supported and missing intents, return without changes, unknown OEM status and no mandatory exemption. |
| G08 | S06 | Prototype marks this planned. Preserve current privacy controls; no Source-side content toggle until enforcement exists. | Demonstrate content policy before upload and after restart; verify receiver and notification previews independently. |
| G09 | MS02 MS03 | Expose only actual notification channel, privacy and display choices. Separate OS denial from user preference. | Persist and restore per device; test lock screen, preview visibility and OS changes. |
| G10 | MS04 SS04 | Do not add destructive history clearing without precise retention semantics. Preserve original SMS, keys and pending operations. | Scoped count and deletion on disposable data, cancellation, interruption, other-device isolation. |
| G11 | MS08 SS07 | Show safe existing diagnostics only. No report export from logs by default. | Redacted allowlist, explicit copy action, offline result, no identifiers, credentials or message content. |
| G12 | SS09 | Source is paired, not signed in as Main. Do not map sign-out to unlink or silently erase data. | Separate supported Source session action with documented effects, or retain explicit SS08 disconnect only. |

## Existing behavior not to lose

Keep account recovery and deletion, dual-address email proof, transfer request and approval, suspend/resume, encrypted key checks, device status and alerts, new SMS and drafts, pending results, SIM selection, privacy, supported notification replies, selected-app grants and Source restart/reconnect guidance. Exercise them from real entry points, not just a component preview. Track any additional Kotlin-only path discovered in UI-01.2 against its destination before deleting old UI.

## UI-02.1e disposition

PO decision, 2026-12-16, after independent review of `7d9d882`.

- **X07.01–.03:** adapt. The prototype's password sheet is replaced by the existing Android device confirmation, outside composables. UI-05.3d wires its real callers, shows progress with the loading button and failure with the inline error, and owns the evidence for these three keys.
- **X09.01–.04:** no component until a verified status input exists (G06). UI-04.1 and UI-06.2 own the keys. Showing nothing is not evidence that a status is healthy.
- **X06.03:** build the security-sensitive confirmation in UI-02.1e.

## Accepted deviations

Deviations from the reference design (`reference/00_DESIGN.md`) that the implementation keeps. The user confirms each one at the visual pilot, UI-02.3.

- **Floating input label (reference Inputs: "Persistent label above input; no floating labels").** The implementation uses Material's floating label inside the outlined field. Reason: the label is a non-focusable child text node of the edit box, so the field is one screen-reader stop with its label (`FieldAccessibilityTest`, API 30 and 35); a label above the input would need a separate name. The reference is a draft prototype. Known visual cost: the floating label leaves a page-coloured notch in the white field; it was not fixed in UI-021 and is for the pilot to judge. Status: accepted for the pilot, pending the user's confirmation at UI-02.3.

## User decisions, 2026-12-16

- **Phone types.** Main and Source are separate types. Plans, copy and tests name which one they mean.
- **Links.** An approved link lasts 90 days. The Main's link list carries the end date. Removing a link removes only that link; device keys stay.
- **Background sharing.** The Source keeps sharing while the app is closed, through a foreground service with a permanent notification, receivers and WorkManager. Unsent items are kept for up to 72 hours. Sending from the Main while the Source app is closed follows later.
- **Local records.** Events that cannot be saved are recorded as held, and each history store keeps an encrypted key check value.
- **Server.** The pairing eligibility API is approved. Push tokens are stored in plaintext with restricted access. The Firebase library and real provider settings come in the final phase.
- **Layers.** [ADR 0001](../architecture/adr/0001-feature-boundaries.md) and [ADR 0003](../architecture/adr/0003-compose-presentation.md) hold the rules. The server ArchUnit test (`ServerArchitectureTest`) checks production code only and rejects every `kotlinx` import in Domain and Application, which is stricter than the amended rule; no automated layer check exists for the client yet. The client `pairing` package is split by feature after this work. `DeliveryEnvelopeWire` stays in server Application.
- **Tests.** `kotlinx-coroutines-test` is allowed as a test-only library.
