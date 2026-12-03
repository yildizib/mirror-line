# Issue #135: rendered state evidence (conservative audit)

The current-scope states are listed as in `apps/mobile/test/fixtures/approved_screen_manifest.json`. Links point to executable rendered widget tests and the relevant assertion block; they establish only the asserted state behavior, not full visual, accessibility, copy, routing, or device acceptance. **Unverified** means this audit did not establish state-specific rendered assertion evidence; it does not prove no test exists. Broad pump/no-exception loops and inventory/constructor checks alone are not credited. This is not a completion claim.

| ID | State-specific rendered evidence | Unverified required states |
|---|---|---|
| A01 | default: [accept:30](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L30); slow startup: [accept:30](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L30) | — |
| A02 | default: [account:27](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L27) | — |
| A03 | default: [account:66](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L66); submitting: [accept:54](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L54); wrong credentials: [account:66](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L66); offline: [accept:54](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L54) | — |
| A04 | default: [account:124](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L124); validation errors: [accept:54](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L54); submitting: [accept:54](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L54); email exists: [account:124](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L124); offline: [accept:54](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L54) | — |
| A05 | pending: [accept:138](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L138); cooldown: [account:171](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L171); expired: [account:171](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L171); verified: [account:171](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L171); resend failed: [account:171](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L171) | — |
| A06 | default: [startup:85](../../../../apps/mobile/test/features/account/startup_shared_feedback_test.dart#L85); invalid: [accept:30](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L30); already used: [startup:85](../../../../apps/mobile/test/features/account/startup_shared_feedback_test.dart#L85); submitting: [startup:85](../../../../apps/mobile/test/features/account/startup_shared_feedback_test.dart#L85) | — |
| A07 | invalid: [accept:138](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L138); submitting: [accept:138](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L138); accepted: [accept:138](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L138); failed: [account:211](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L211) | default |
| A08 | default: [account:211](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L211) | — |
| A09 | default: [accept:138](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L138); invalid: [accept:138](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L138); expired link: [account:211](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L211); success: [account:211](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L211) | — |
| A10 | — | visible, dismissed |
| A11 | available: [settings:276](../../../../apps/mobile/test/features/settings/approved_settings_security_test.dart#L276) | check failed, current |
| A12 | — | loading, populated, empty, failed |
| A13 | current: [settings:241](../../../../apps/mobile/test/features/settings/approved_settings_security_test.dart#L241); active: [settings:314](../../../../apps/mobile/test/features/settings/approved_settings_security_test.dart#L314); revoked: [settings:241](../../../../apps/mobile/test/features/settings/approved_settings_security_test.dart#L241) | failed |
| A14 | — | loading, populated, empty, failed |
| R01 | default: [account:281](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L281) | — |
| R02 | Main: [account:310](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L310) | Source |
| R03 | — | default |
| R04 | — | default |
| R05 | default: [settings:347](../../../../apps/mobile/test/features/settings/approved_settings_security_test.dart#L347); failed: [settings:347](../../../../apps/mobile/test/features/settings/approved_settings_security_test.dart#L347); submitting: [settings:347](../../../../apps/mobile/test/features/settings/approved_settings_security_test.dart#L347) | — |
| R06 | — | default, processing, failed |
| R07 | — | zero Sources, returning Main |
| R08 | registering: [account:331](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L331); failed: [account:331](../../../../apps/mobile/test/features/account/ui/account_screens_test.dart#L331) | default |
| P01 | 0: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248) | 1–4, 5 of 5, unavailable |
| P02 | — | checking, failed |
| P03 | — | default |
| P04 | — | default |
| P05 | active: [pair:438](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L438); expired: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248); refreshing: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248) | expiring |
| P06 | default: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248); permission denied: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248) | unavailable |
| P07 | default: [pair:408](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L408) | invalid, expired, submitting |
| P08 | — | invalid, expired |
| P09 | Main: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248); Source: [pair:459](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L459) | — |
| P10 | — | default, submitting |
| P11 | — | Main, Source |
| P12 | — | generic, rejected, timed out, quota changed |
| P13 | — | connected, Main unavailable |
| P14 | — | default |
| P15 | default: [pair:459](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L459); processing: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248) | failed |
| P16 | — | default |
| P17 | waiting for proof: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248); comparison required: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248); failed: [pair:248](../../../../apps/mobile/test/features/pairing/ui/pairing_flow_screens_test.dart#L248) | verified |
| MP01 | — | default |
| MP02 | denied: [perm:30](../../../../apps/mobile/test/features/permissions/permission_screens_test.dart#L30); permanently denied: [perm:30](../../../../apps/mobile/test/features/permissions/permission_screens_test.dart#L30) | granted |
| SP01 | — | fresh, partially complete, complete |
| SP02 | — | not requested, granted, denied, unavailable |
| SP03 | — | not requested, granted, denied, unavailable |
| SP04 | — | off, checking, on, unavailable |
| SP05 | — | not requested, granted, denied |
| SP06 | — | not requested, granted, skipped, denied |
| SP07 | — | unknown, optimized, exempt, unavailable |
| SP08 | — | available, enabled, unavailable |
| SP09 | — | all active, partial, needs attention |
| M01 | cached: [main:173](../../../../apps/mobile/test/features/home/approved_main_screens_test.dart#L173) | loading, populated, empty, failed |
| M02 | Local event types: [widget test](../features/home/home_feed_recovery_test.dart), [CI run 47135033897](https://github.com/yildizib/mirror-line/actions/runs/47135033897) | one Source, no Sources; server history |
| M03 | retry: [main:173](../../../../apps/mobile/test/features/home/approved_main_screens_test.dart#L173) | loading more, end |
| M04 | — | ringing, answered, missed, ended, stale action |
| M05 | — | loading, populated, empty, failed |
| M06 | new-message chip: [main:262](../../../../apps/mobile/test/features/home/approved_main_screens_test.dart#L262) | populated, loading older, retry |
| M07 | expired: [main:221](../../../../apps/mobile/test/features/home/approved_main_screens_test.dart#L221) | sending, queued, sent, failed |
| M08 | hidden content: [main:245](../../../../apps/mobile/test/features/home/approved_main_screens_test.dart#L245) | reply supported, view only |
| M09 | — | 0, 1–4, 5 of 5, unavailable |
| M10 | — | healthy, limited, inactive |
| M11 | — | default, processing, failed |
| S01 | — | active, needs attention, disconnected |
| S02 | — | all active, mixed, unavailable |
| S03 | — | one, several |
| S04 | — | default |
| S05 | populated: [source:118](../../../../apps/mobile/test/features/home/source_screens_test.dart#L118); empty search: [source:118](../../../../apps/mobile/test/features/home/source_screens_test.dart#L118) | loading, failed |
| S06 | — | default |
| S08 | — | connected, unavailable |
| MS01 | — | default |
| MS02 | — | default |
| MS03 | — | default |
| MS04 | — | default |
| MS05 | — | default |
| MS06 | — | default |
| MS07 | — | default |
| MS08 | — | default |
| MS09 | — | default |
| SS01 | — | default |
| SS02 | — | default |
| SS03 | — | default |
| SS04 | — | default |
| SS05 | — | default |
| SS06 | — | default |
| SS07 | — | default |
| SS08 | — | default |
| SS09 | — | default |
| SS10 | current: [key:54](../../../../apps/mobile/test/features/account/key_lifecycle_screen_test.dart#L54); rotation due: [key:90](../../../../apps/mobile/test/features/account/key_lifecycle_screen_test.dart#L90); awaiting acknowledgement: [key:69](../../../../apps/mobile/test/features/account/key_lifecycle_screen_test.dart#L69); recovery required: [key:69](../../../../apps/mobile/test/features/account/key_lifecycle_screen_test.dart#L69) | — |
| X01 | success: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223); neutral: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223); warning with action: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223) | — |
| X02 | — | offline/cached, needs attention, update available |
| X03 | retry: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223); settings action: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223); unavailable: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223) | — |
| X04 | no Sources: [startup:121](../../../../apps/mobile/test/features/account/startup_shared_feedback_test.dart#L121) | no events, no selected apps, no search results |
| X05 | — | authentication required, content unavailable, unsupported capability |
| X06 | — | normal, destructive, security-sensitive |
| X07 | — | default, submitting, failed |
| X08 | — | form, event rows, device rows, conversation rows |
| X09 | synchronizing: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223); delayed: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223); mailbox expired: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223); security check required: [accept:223](../../../../apps/mobile/test/acceptance/remaining_approved_states_test.dart#L223) | — |

The audit is intentionally conservative and incomplete: additional tests may cover unverified entries. Review each assertion against the approved screen contract and add state-specific rendered checks before treating a gap as closed.

P05 has a stable localized live warning as the visible countdown approaches
expiry. The production-presenter transition test passed in
[code-head CI run 47142256439](https://github.com/yildizib/mirror-line/actions/runs/47142256439):
8/8 checks, 1,521 mobile tests, zero skipped, 89.959453% aggregate coverage,
Android JVM tests and the release APK. Physical screen-reader and device
acceptance remain open.

P11 Source activation now has a localized visible and live processing state.
The production-shell test covers delayed failure and retry in both languages.
[Code-head CI run 47136992992](https://github.com/yildizib/mirror-line/actions/runs/47136992992)
passed 8/8 checks, including 1,515 mobile tests with zero skipped and
89.932920% aggregate coverage, Android JVM tests and the release APK. This
does not establish complete pairing success or physical-device acceptance.

## Supplementary rendered assertions

The following suites address the original audit gaps. The original matrix above
is retained as a baseline; this table supersedes its unverified entries only
for the states explicitly named here. These assertions establish widget-level
presentation, not physical-device or live-service behavior.

### Account, role and pairing

File: [`account_pairing_state_evidence_test.dart`](account_pairing_state_evidence_test.dart)

| ID | Additional states | Test name |
|---|---|---|
| A07 | default | A07 default accepts an email |
| A10 | visible, dismissed | A10 visible banner defers exact version and dismissed hides it |
| A11 | current, check failed | A11 current and failed update check |
| A12 | loading, populated, empty, failed | A12 session list loading populated empty failed |
| A13 | failed | A13 failed revocation shows recovery notice |
| A14 | loading, populated, empty, failed | A14 security activity loading populated empty failed |
| R02 | Source | R02 Source confirmation and R08 default registration |
| R03, R04 | default | R03 R04 R06 R07 replacement steps |
| R06 | default, processing, failed | R03 R04 R06 R07 replacement steps |
| R07 | zero Sources, returning Main | R03 R04 R06 R07 replacement steps |
| R08 | default | R02 Source confirmation and R08 default registration |
| P01 | 1–4, 5 of 5, unavailable | P01 capacity and unavailable control add action |
| P02 | checking, failed | P02 checking and failed eligibility |
| P03, P04 | default | P03 limit and P04 introduction actions |
| P05 | expiring | P05 expiring code and P06 unavailable scanner |
| P06 | unavailable | P05 expiring code and P06 unavailable scanner |
| P07 | invalid, expired, submitting | P07 invalid expired and submitting manual code |
| P08 | invalid, expired | P08 invalid and expired offer new code |
| P10 | default, submitting | P10 review default and submitting |
| P11 | Main, Source | P11 success actions differ by role |
| P12 | generic, rejected, timed out, quota changed | P12 failure reasons and quota action |
| P13 | connected, Main unavailable | P13 connected and unavailable P14 removal warning |
| P14 | default | P13 connected and unavailable P14 removal warning |
| P15 | failed | P15 failed authentication P16 removed P17 verified |
| P16 | default | P15 failed authentication P16 removed P17 verified |
| P17 | verified | P15 failed authentication P16 removed P17 verified |

P06 production scanner callback fencing has an EN/TR widget regression for
manual re-entry, retry, presenter replacement and disposal. The focused suite
passed 12/12 locally; physical scanner acceptance remains open. A network
request already started by the presenter is not cancelled by the scanner
callback fence.

P01–P02 production Main pairing entry presents a localized live preparation
status and Back while presenter composition is pending. EN/TR production-route
tests cover late completion after exit and unavailable retry; this does not
establish server readiness. Physical-device acceptance remains open.

P02 production Main eligibility now presents one localized live checking
status with decorative skeletons. Focused delayed failure/retry route and
fixture suites passed 29/29 locally; the full mobile suite passed 1,534 tests.
Physical-device acceptance remains open.

P09 comparison pending now shows one localized live processing status in the
production route. EN/TR delayed-action and fixture focused suites passed 53/53
locally; the full mobile suite passed 1,547 tests. This does not establish
server confirmation or physical-device acceptance.

P10 Main review pending now retains the disabled Confirm label and displays a
localized live processing status. Focused route and fixture suites passed
58/58 locally; the full mobile suite passed 1,552 tests. Server confirmation
and physical-device acceptance remain open.

For an uncertain confirmation, P12 Retry returns to the P09 comparison screen
while recovery is pending. EN/TR production-route tests for both roles verify
its live status, disabled actions, one recovery and no second confirmation.
The focused suite passed 47/47 and the full mobile suite passed 1,565 tests
locally. Live server and physical-device acceptance remain open.

### Permissions, Main and Source

File: [`home_permission_state_evidence_test.dart`](home_permission_state_evidence_test.dart)

| ID | Additional states | Test name |
|---|---|---|
| MP01 | default | MP01 default and MP02 granted actions |
| MP02 | granted | MP01 default and MP02 granted actions |
| SP01 | fresh, partially complete, complete | SP01 and SP09 overview state-specific status and navigation |
| SP02, SP03 | not requested, granted, denied, unavailable | SP02-SP08 capability states show status and correct actions |
| SP04 | checking, unavailable | SP02-SP08 capability states show status and correct actions |
| SP05 | not requested, granted, denied | SP02-SP08 capability states show status and correct actions |
| SP06 | not requested, granted, skipped, denied | SP02-SP08 capability states show status and correct actions |
| SP07, SP08 | unavailable | SP02-SP08 capability states show status and correct actions |
| SP09 | all active, partial, needs attention | SP01 and SP09 overview state-specific status and navigation |
| M01, M05 | loading, populated, empty, failed | M01 and M05 loading populated empty failed |
| M02 | all, one Source, no Sources | M02 source filter all one and no Sources |
| M03 | loading more, end | M03 and M06 pagination loading end and retry |
| M04 | ringing, answered, missed, ended, stale action | M04 call states and ringing rejection |
| M06 | populated | M06 populated conversation shows source and sends reply |
| M07 | sending, queued, sent, failed | M07 delivery statuses and failed retry |
| M08 | reply supported, view only | M08 reply supported sends and view only hides composer |
| M10 | healthy, limited, inactive | M10 source health and M11 removal states |
| M11 | default, failed | M10 source health and M11 removal states |
| S01 | active, needs attention, disconnected | S01 protection state copy and actions |
| S02 | all active, mixed, unavailable | S02 feature status all active mixed unavailable |
| S03 | one, several | S03 one and several missing features resolve individually |
| S04 | default | S04 privacy shows unavailable controls |
| S05 | loading, failed | S05 app selection loading and failed retry |
| S06 | default | S06 planned privacy toggle fixture only |
| S08 | connected, unavailable | S08 connected and unavailable Main |

### Settings and feedback

File: [`settings_feedback_state_evidence_test.dart`](settings_feedback_state_evidence_test.dart)

| ID | Additional states | Test name |
|---|---|---|
| MS01 | default | MS01 default role settings destinations navigate |
| MS02 | default | MS02 default notification toggles and permission |
| MS03 | default | MS03 default preview and appearance |
| MS04, SS04 | default | MS04 SS04 default history clear confirmation |
| MS05 | default | MS05 default account security actions |
| MS06, SS05 | default | MS06 SS05 default language selection |
| MS07, SS06 | default | MS07 SS06 default update presentations and actions |
| MS08 | default | MS08 default diagnostics capability and copy |
| MS09 | default | MS09 default sign out consequence and confirmation |
| SS01 | default | SS01 default role settings destinations navigate |
| SS02 | default (overview and detail rendered separately) | SS02 default permission overview and settings detail |
| SS03 | default | SS03 default reliability statuses and supported action |
| SS07 | default | SS07 default diagnostics capability and copy |
| SS09 | default | SS09 default sign out consequence and confirmation |
| X02 | offline/cached, needs attention, update available | X02 cached banner resolves; X02 attention banner resolves; X02 updateAvailable banner resolves |
| X04 | no events, no selected apps, no search results | X04 events empty state action; X04 selectedApps empty state action; X04 search empty state action |
| X05 | authentication required, content unavailable, unsupported capability | X05 authentication full page recovery; X05 contentUnavailable full page recovery; X05 unsupported full page recovery |
| X06 | normal, destructive, security-sensitive (shared widget) | X06 normal destructive security-sensitive confirmation |
| X07 | default, submitting, failed (screen) | X07 default submitting failed reauthentication |
| X08 | form, event rows, device rows, conversation rows (shared skeleton) | X08 skeleton form event device and conversation geometry |

The three supplementary suites passed 19, 18, and 26 widget tests,
respectively. Open qualifications at this stage:

- P07 invalid and expired use the same message; P13 lacks a current-Main name.
- SP04 off/on, SP07 unknown/optimized/exempt, and SP08 available/enabled lack
  distinct verified presentations.
- M09 capacity states and M11 processing are not verified; M06 loading older
  and retry are tested only at shared pagination boundary level.
- SS02 navigation and SS08 removal warning/reauthentication path remain
  unverified.
- X06 uses the shared dialog; X07 uses a page rather than a sheet; X08 event
  and device skeletons have identical geometry.

### Follow-up evidence

The subsequent combined run of the four acceptance suites passed 74 widget
tests. These additions address the widget-level qualifications above:

| ID | Additional assertion | Suite / test |
|---|---|---|
| P13 | Trusted Main display name and generic fallback | account/pairing: P13 connected and unavailable P14 removal warning |
| SP04, SP07, SP08 | Supplied capability states and settings actions | home/permission: SP04 SP07 SP08 specific capability state actions |
| M09 | All capacity counts and unavailable add action | home/permission: M09 source counts and unavailable disable adding |
| M11 | Processing indicator, confirm and cancel disabled | home/permission: M11 processing disables confirmation and cancellation |
| M06 | Loading older, retry within conversation | home/permission: M06 pagination is rendered and retried inside conversation |
| SS08 | Warning-to-password transition with test-supplied callback | settings/feedback: SS08 warning continues to password reauthentication |
| X06 | Real session-revocation confirmation action and cancellation | settings/feedback: X06 session revoke invokes real security confirmation |
| X07 | Default, submitting, failed inside a test-created modal | settings/feedback: X07 modal sheet default submitting failed reauthentication |
| X08 | Distinct device skeleton geometry | settings/feedback: X08 skeleton form event device and conversation geometry |

P07 previously used combined invalid-or-expired copy; the current manual
route uses distinct localized inline invalid, expired and used feedback.
The production-route and fixture focused suites passed 39/39 locally, including
editing and retry; the full mobile suite passed 1,533 tests. Physical-device
acceptance remains open.
P13 uses the generic Main label in live pairing when a trusted name is absent.
The production already-paired result reports Main connection status as unknown;
EN/TR focused route and fixture suites passed 128/128 locally and the full
mobile suite passed 1,556 tests. It does not establish live connectivity or
physical-device acceptance.
The capability tests establish presentation and interactions; they
do not establish manufacturer-specific auto-start state or persisted live
forwarding. The SS02 and SS08 production navigation, production X07 sheet,
and visual-reference correspondence of X08 are not established by these
tests. The source inventory and this evidence map do not establish physical
device, visual parity, or live integration acceptance of all current-scope states.

### Production role Settings navigation (#156)

| ID | Verified production-route assertions | Suite |
|---|---|---|
| MS01 | Main Settings tab opens account/app settings; supported and unavailable rows are rendered; account security, notification preferences, history, and key security destinations open and return. | [`main_role_settings_test.dart`](../app/main_role_settings_test.dart) |
| SS01 | Returning Source status opens role Settings in both locales; Main information offers read-only account details with loading, empty, unavailable and retry states; other unavailable destinations are disabled; Android permission visibility opens and returns to Settings and status. | [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) |
| MS09 | Settings sign-out requires confirmation, blocks notification-driven private navigation during confirmation and local-clear failure, and replaces private routes on success. | [`main_role_settings_test.dart`](../app/main_role_settings_test.dart) |
| SS09 | Source Settings sign-out cancellation preserves the session; confirmation clears the session and replaces private navigation. | [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) |

The Main role Settings route is also rendered at 320 logical pixels and 200%
text scale; the Source Settings journey is rendered at 200% text scale in
English and Turkish. The shared screen tests assert both roles and locales at
320 pixels and 200% text scale, including absence of tap actions on disabled
rows and readable unavailable-state semantics.

These journeys establish reachability of the supported existing routes only.
The MS02 Main notification preferences route has partial automated evidence for
local preference changes and device permission visibility. Source connection
removal and other unsupported Settings destinations remain unavailable. Source
permission actions do not establish forwarding or physical Android behavior.
Physical visual and accessibility acceptance remains open.

### Registered-device metadata (#159; historical snapshot before #244)

| ID | Verified partial production evidence | Suite |
|---|---|---|
| M09 | The Main security hub and existing pairing journey reach the registered-device list. Loading, failure/retry, empty and populated metadata are rendered. The actual account facade projects allowed fields and the current-device marker without raw IDs. | [`account_devices_route_test.dart`](../app/account_devices_route_test.dart), [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) |
| M10 | Read-only detail and Back render registration role, status and date, with no removal or live-health controls. Account transition and controller replacement discard previously rendered detail/list and fence late responses. | [`account_devices_route_test.dart`](../app/account_devices_route_test.dart), [`account_device_screens_test.dart`](../features/account/ui/account_device_screens_test.dart) |

Shared list and detail assertions cover English and Turkish, 320-pixel display
width and 200% text scale, and accessible per-device action semantics.
Registration metadata does not establish pairing capacity, connection or
feature health, last activity, forwarding, or removal authorization. Full
At this earlier checkpoint M09/M10/M11 acceptance and physical device evidence remained open. The later #244 Source removal evidence is recorded below.

### Persistent language preferences (#161)

| ID | Verified production evidence | Suite |
|---|---|---|
| MS06 / SS05 | Both role settings reach the shared language screen. Selecting English or Turkish changes the rendered title and selected language, persists the preference, and provides localized Back navigation. Unrelated unavailable destinations remain disabled. | [`main_role_settings_test.dart`](../app/main_role_settings_test.dart), [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) |

The language service tests cover normalized regional preferences, unsupported
values, failed persistence, delayed loading, ordered writes and disposal.
The language route regression tests also verify that a retry callback from an
earlier failure cannot affect a pending, successful or later failed selection,
or act after disposal, in both English and Turkish.
The app smoke test verifies actual root localization and the Turkish fallback.
Physical locale and accessibility acceptance remains open.

### Passive diagnostic report (#162)

| ID | Verified partial production evidence | Suite |
|---|---|---|
| MS08 / SS07 | Both role settings reach a localized local report with Back and explicit clipboard copy. The report contains only role, effective language, and an explicit statement that forwarding and delivery are unverified. | [`main_role_settings_test.dart`](../app/main_role_settings_test.dart), [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart), [`passive_diagnostics_route_test.dart`](../features/settings/passive_diagnostics_route_test.dart) |

The report is intentionally a passive local summary. Full capability status,
operational diagnostics, visual and physical acceptance remain open.

### Localized accessibility refinements (#164)

| ID | Verified partial production evidence | Suite |
|---|---|---|
| A03 / A04 | Shared account form fields expose their localized labels on editable semantic nodes, with accessible errors and a separate password visibility control. | [`auth_text_field_test.dart`](../features/account/ui/auth_text_field_test.dart) |
| A14 | Security activity displays localized explanations for all 29 allowlisted reason codes, retains permitted event context, and never echoes unrecognized reason text. | [`security_activity_reason_test.dart`](../features/account/ui/security_activity_reason_test.dart), [`security_routes_test.dart`](../features/account/ui/security_routes_test.dart) |
| MS06 / SS05 | English and Turkish choices expose mutually exclusive checked states and accessible activation, including disabled saving and failure/retry transitions. | [`language_settings_route_test.dart`](../features/settings/language_settings_route_test.dart) |

Focused widget assertions include both locales, narrow layouts and large text.
Physical assistive-technology acceptance remains open.

### Manual official release information (#167)

| ID | Verified partial production evidence | Suite |
|---|---|---|
| MS07 / SS06 | Both role settings open installed-version information from a shared route. Opening the route reads local metadata only; a public release check requires explicit selection. Local lookup retry, checking, equal/newer/available/failed status, exact-version page opening and visit-scoped Later are rendered or controller-tested. | [`main_role_settings_test.dart`](../app/main_role_settings_test.dart), [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart), [`release_information_route_test.dart`](../features/settings/release_information_route_test.dart) |

Adapter and facade tests verify package metadata, stable semantic comparison,
fixed official endpoints, bounded failures, and rejection of invalid tags.
The route does not download or install releases or verify device compatibility.
Physical package metadata, public request and external browser acceptance remain open.

The A11/MS07/SS06 release status follow-up shows the exact checked stable
version for current and installed-newer results, alongside the installed
version/build. Both role-settings journeys assert the current-version
result and checked version. The shared route tests verify in English and
Turkish at 320 pixels and 200% text scale that the relation and checked
version share a live semantic announcement, and that stale checked versions
disappear during a new check and after a failed check. Local metadata
loading and failure are also live regions with a loading skeleton during
pending reads. No automatic release check or cross-route update banner
is established by this follow-up.

### Account request feedback (#169)

| ID | Verified partial production evidence | Suite |
|---|---|---|
| A03 / A04 | The sign-in and registration journeys distinguish request failures from accepted registration, disable competing actions while submitting, and display local password-confirmation and required-terms errors before registration. Registration acceptance clears the password fields and does not expose the returned identifier. | [`account_request_feedback_test.dart`](../app/account_request_feedback_test.dart), [`account_screens_test.dart`](../features/account/ui/account_screens_test.dart) |
| A07 / partial A08 (historical #169 baseline) | Password-reset request acceptance is neutral about account existence and email delivery. At this baseline, confirmation was rendered inline on A07; see the [A08 production follow-up](#a08-production-follow-up) for the dedicated screen. Pending controls are disabled, stale callbacks are guarded, and the route provides Back. Late completion after system Back does not replace the sign-in screen. | [`account_request_feedback_test.dart`](../app/account_request_feedback_test.dart), [`remaining_approved_states_test.dart`](remaining_approved_states_test.dart) |

Tests use fake account results and exercise both locales at narrow width and
large text. A06 is the change-registration-email screen, whose production
reachability is not established by these reset-request tests. Email delivery,
verification and reset completion, and physical accessibility acceptance
remain unverified.

### MS02 Main notification preferences (#195)

Main Settings reaches a localized route with independent call, SMS and mirrored
app alert choices and a read-only system permission status. The route links to
permission details, keeps confirmed choices visible during failed writes, and
supports retry next to the affected switch. The preference facade persists the
choices across recreation; the local notification entry point applies them to
new alerts without changing message forwarding or local history. A failed
preference read suppresses classified alerts rather than risking a previous
opt-out, while diagnostic types remain unaffected.

[`main_notification_preferences_route_test.dart`](../features/settings/main_notification_preferences_route_test.dart),
[`notification_preference_facade_test.dart`](../features/settings/facade/notification_preference_facade_test.dart)
and [`main_role_settings_test.dart`](../app/main_role_settings_test.dart) cover
the production route, English and Turkish copy, permission states, saved and
failed writes, persistence, and the presentation gate. Physical Android/iOS
permission and notification behavior, visual parity, and assistive-technology
acceptance remain open.

### Local appearance preference (#171)

| ID | Verified partial production evidence | Suite |
|---|---|---|
| MS03 | Main Settings opens appearance preferences, with a visible Back action, localized System/Light/Dark choices, rendered brightness and exclusive checked semantics. The preference is persisted locally and applied by the app root; failed saves preserve the last successful choice and support retry. | [`appearance_settings_route_test.dart`](../features/settings/appearance_settings_route_test.dart), [`appearance_preference_test.dart`](../features/settings/appearance_preference_test.dart), [`appearance_app_test.dart`](../app/appearance_app_test.dart), [`main_role_settings_test.dart`](../app/main_role_settings_test.dart) |

Preview visibility remains unavailable on this route. The preference tests
include in-memory platform persistence, initial-load/write races and
disposal. Actual device persistence, visual parity and assistive-technology
acceptance remain open.

### Signed-out Welcome (#173)

| ID | Verified partial production evidence | Suite |
|---|---|---|
| A02 | The app launches into the localized Welcome screen with enabled Sign in and Create account actions. Both enter the existing account journeys, visible Back returns from sign-in, and direct registration supports return to Welcome or explicit sign-in. Confirmed exit and expired-session journeys render a fresh Welcome without previous private content. | [`widget_test.dart`](../widget_test.dart), [`account_request_feedback_test.dart`](../app/account_request_feedback_test.dart), [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart), [`main_role_settings_test.dart`](../app/main_role_settings_test.dart), [`security_routes_test.dart`](../app/security_routes_test.dart) |

Narrow English/Turkish layouts and accessible action semantics are
widget-tested. A01 still requires a real local-session loading contract;
physical visual and assistive-technology acceptance remain open.

The shared account layout centers Welcome content when it fits and allows
scrolling when height is limited. The
[`account_keyboard_accessibility_test.dart`](account_keyboard_accessibility_test.dart)
fixtures exercise Welcome, sign-in, registration, reset request and new-password
presentation in English/Turkish at 200% text scaling, with small portrait and
landscape viewports and simulated keyboard insets. They verify focus, reachable
controls, selected 48dp target sizes and local form callback values. These
fixture assertions do not establish a production password-reset completion
contract or actual Android keyboard/assistive-technology acceptance.

The account keyboard follow-up adds explicit Next actions between editable
fields and Done on the final field, using the same submit callbacks as the
visible buttons. EN/TR production-route tests verify sign-in, registration
and reset-request IME actions, focus order, existing registration terms
validation and pending request suppression. The terms error is merged with
the actionable checkbox in a live region and disappears when checked.
The A09 new-password fixture also verifies Next, Done, coalescing a keyboard
and button submission within one frame, subsequent idle retry, and blocked
submission (including previous callbacks) when expired or loading.
Actual password-reset completion and physical
keyboard/assistive-technology acceptance remain unverified.

### Accessible form contrast and focus (#175)

| Verified partial accessibility evidence | Suite |
|---|---|
| Both themes meet 4.5:1 for measured text/surface pairs, including secondary text on cards, navigation and neutral containers. Enabled field and outlined-button boundaries and button focus rings meet 3:1 against measured adjacent surfaces. | [`theme_contrast_test.dart`](../core/theme/theme_contrast_test.dart) |
| English/Turkish Welcome, sign-in and language-setting fixtures at 320 logical pixels and 200% text scaling verify selected 48dp minimum control sizes, keyboard traversal through fields, visibility and navigation controls, rendered focus borders, disabled controls and error-label semantics. | [`accessible_form_controls_test.dart`](accessible_form_controls_test.dart) |

These assertions cover the specified palette combinations and controls.
Full visual contrast, all-screen touch targets and physical assistive-technology
acceptance remain open.

## Production reachability audit (29 November 2026)

Baseline: `789a603` ([PR #180](https://github.com/yildizib/mirror-line/pull/180),
[CI](https://github.com/yildizib/mirror-line/actions/runs/46257739088)).
This static review covers every ID in the
[approved manifest](../../../../docs/stitch-wireframe/03_SCREEN_MANIFEST.md)
and complements the state-specific fixture evidence above.

- **Reached:** a corresponding production navigation path has rendered test
  evidence. Individual state, visual and physical acceptance can still be open.
- **Partial:** a related production path exists, but differs from the approved
  screen or lacks part of its required behavior or state evidence.
- **Fixture only:** the approved presentation has direct widget evidence;
  its intended production navigation has not been established.

| IDs | Reachability | Evidence and remaining gap |
|---|---|---|
| A01 | Fixture only | Startup layout is rendered in isolation; a real local-session loading journey is absent from the app root. |
| A02 | Reached | Actual signed-out Welcome at startup and after confirmed exit. |
| A03–A04 | Reached | Sign-in and registration request journeys, including accepted registration. |
| A05 | Partial | Registration opens verification for the entered email; [production route test](../../../../apps/mobile/test/app/primary_app_shell_test.dart) covers expired, resend, cooldown and verified states without signing in. Physical-device evidence remains open. |
| A06 | Partial | The [production route test](../../../../apps/mobile/test/app/primary_app_shell_test.dart) covers English and Turkish, a narrow viewport, back navigation, duplicate-email feedback, retained input, retry, submission and return to verification. Physical-device evidence remains open. |
| A07 | Reached | Forgot-password request from sign-in, with neutral acceptance. |
| A08 | Partial | Neutral confirmation shown inline on A07, rather than a separate screen. |
| A09–A10 | Fixture only | New-password and update-banner presentations. Production completion/banner journeys remain open. |
| A11 | Partial | Release information reachable from Settings; complete approved presentation remains open. |
| A12–A14 | Reached | Main security session list, session detail, and activity navigation with test gateways; full state and physical evidence remain open. |
| R01–R02 | Reached | Role selection and confirmation in the enrollment journey. |
| R03–R06 | Fixture only | Approved replacement presentations are not established in production navigation. |
| R07 | Partial | Fresh Main enrollment reaches Main ready and can continue to Home or pairing; returning Main replacement and physical-device evidence remain open. |
| R08 | Reached | Device-registration presentation exercised during enrollment. |
| P01–P02 | Partial | Main production pairing route checks eligibility and displays received capacity and active Sources. EN/TR Home-to-eligibility navigation: `test/app/primary_app_shell_test.dart` (Home enters eligibility, failure and retry); component state coverage: `test/features/pairing/ui/main_pairing_eligibility_route_test.dart`. Real-device verification remains outstanding. |
| P03–P07 | Partial | Main capacity details and Source scanner/manual routes are wired; camera, expiry and recovery require production-route and physical-device verification. |
| P08 | Partial | Invalid or expired Source QR routes to recovery directing the user to request a new Main code; physical-device verification remains open. |
| P09–P12 | Partial | Both roles reach comparison, typed failure and result screens; security status is available during comparison, review, result and failure. Full route and physical-device evidence remain open. |
| P13 | Partial | Related existing-pair presentation; complete role/state evidence remains open. |
| P14–P16 | Partial | Source can reach a removal warning, password confirmation, and a server-confirmed result; confirmed local cleanup is required before sign-in and re-enrollment. Physical-device and complete accessibility acceptance remain open. |
| P17 | Partial | Server-backed progress is visible during waiting and from pairing trust screens; complete state and physical-device evidence remain open. |
| MP01–MP02 | Partial | Fresh Main enrollment reaches notification-only intro and result with continuation and settings recovery. Physical-device and complete state evidence remain open. |
| SP01–SP04 | Partial | Fresh Source activation opens the overview, call, SMS and notification-listener steps. Production-shell EN/TR tests cover denial, continuation without requests, listener Settings return and preserved pairing/session. Permissions alone do not establish forwarding. Physical-device acceptance remains open. |
| SP05–SP09 | Partial | Fresh Source setup reaches service notification, optional contacts, battery, auto-start guidance and summary before Source Status. EN/TR production-shell tests cover grant, denial, skip, request and Settings failures, unknown states, battery refresh, truthful unverified auto-start, and preserved session/pairing. Physical Android/iOS and complete state/accessibility acceptance remain open; permission status does not establish forwarding. |
| M01–M08 | Partial | Existing Main destinations are reachable; approved screen/state correspondence and complete production parity remain open. |
| M09–M10 | Partial | Main Source list and detail are reachable; removal is available for an eligible Source. Live feature health and physical-device acceptance remain open. |
| M11 | Partial | The production Source removal route presents a warning and password confirmation, handles failure and success, and uses the protected server action. Physical-device acceptance remains open. |
| S01–S03 | Partial | Source status reads Android notification-listener access and routes denied access to the matching Settings screen. Granted access does not claim forwarding; unknown and unavailable access offer no action. EN/TR widget tests cover those states, failed settings launch and refresh on return. Physical Android/iOS and complete approved state evidence remain open. |
| S04 | Partial | Source Settings reaches a privacy overview with localized sharing explanations and a link to selected apps. Unsupported sharing and content-privacy controls are not presented as active. Physical acceptance and complete approved behavior remain open. |
| S06 | Fixture only | Content privacy remains unimplemented; the fixture does not establish a production hide-preview control. |
| S07 | Cancelled | Product cancelled Source forwarding pause; it is outside current acceptance scope. |
| S05 | Partial | Source Settings reaches selected apps and returns; widget tests cover list and save states and persisted selections. Physical Android/iOS acceptance and complete approved presentation remain open. |
| S08 | Partial | Source status and Settings reach Main information and, when one active Main is identified, the Source self-removal action. Connection health and physical-device evidence remain open. |
| MS01, MS03–MS05 | Partial | Settings entry, appearance, history and security hub are reachable; complete approved destination behavior remains open. |
| MS02 | Partial | Main notification preferences and permission visibility are reachable; physical Android/iOS acceptance remains open. |
| MS06 | Reached | Persisted language choice and Back. |
| MS07–MS08 | Partial | Release information and passive diagnostics; complete approved update/diagnostic states remain open. |
| MS09 | Reached | Confirmed sign-out and replacement of private routes. |
| SS01 | Partial | Source Settings opens read-only Main information; remaining unsupported destinations and physical acceptance remain open. |
| SS02 | Partial | Source Settings opens role permissions; EN/TR production-shell tests request phone permission, open listener settings and refresh on resume while retaining the session. Physical OS and full state acceptance remain open. |
| SS03 | Partial | Source Settings opens battery and auto-start guidance; native device behavior and physical acceptance remain open. |
| SS04 | Partial | Source Settings opens the shared history route; the count, retention and clear action apply only to received notifications owned by the current account/device, while database size measures the whole local database. Physical acceptance remains open. |
| SS05 | Reached | Persisted language choice and Back. |
| SS06–SS07 | Partial | Release information and passive report; complete approved states remain open. |
| SS08 | Partial | Source Settings reaches the production self-removal warning and password flow through Main information. Physical-device and complete accessibility acceptance remain open. |
| SS09 | Reached | Sign-out cancellation and confirmed exit. |
| SS10 | Fixture only | Key lifecycle presentation has fixture evidence and a Main route, but no equivalent Source Settings route established. |
| X01 | Partial | Related feedback in production; complete variant and entry-point correspondence remains open. |
| X02 | Fixture only | Approved banner variants not established through their intended production entry points. |
| X03–X04 | Partial | Related recovery and empty states exist; complete variant and entry-point correspondence remains open. |
| X05 | Fixture only | Approved full-page recovery presentations; intended production paths remain unestablished. |
| X06 | Partial | A real session confirmation is exercised; other approved confirmation variants need production evidence. |
| X07 | Fixture only | Test-created reauthentication sheet; intended production path not established. |
| X08 | Partial | Related loading UI exists; approved skeleton correspondence remains open. |
| X09 | Fixture only | Approved sync-notice presentations; intended production paths remain unestablished. |

Primary production and test references:

- Account and role: [`primary_app_shell.dart`](../../lib/app/primary_app_shell.dart),
  [`app.dart`](../../lib/app/app.dart), [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart),
  [`account_request_feedback_test.dart`](../app/account_request_feedback_test.dart).
- Main settings and security: [`authenticated_app_shell.dart`](../../lib/app/authenticated_app_shell.dart),
  [`main_role_settings_test.dart`](../app/main_role_settings_test.dart),
  [`security_routes_test.dart`](../app/security_routes_test.dart).
- Main/Source and permissions: [`home_screen.dart`](../../lib/features/home/ui/home_screen.dart),
  [`source_status_route.dart`](../../lib/features/home/ui/source_status_route.dart),
  [`role_permissions_route.dart`](../../lib/features/permissions/ui/role_permissions_route.dart),
  [`account_devices_route_test.dart`](../app/account_devices_route_test.dart),
  [`role_permissions_route_test.dart`](../features/permissions/role_permissions_route_test.dart).
- Pairing and shared fixtures:
  [`approved_pairing_flow.dart`](../../lib/features/pairing/ui/approved_pairing_flow.dart),
  [`account_pairing_state_evidence_test.dart`](account_pairing_state_evidence_test.dart),
  [`home_permission_state_evidence_test.dart`](home_permission_state_evidence_test.dart),
  [`settings_feedback_state_evidence_test.dart`](settings_feedback_state_evidence_test.dart),
  [`remaining_approved_states_test.dart`](remaining_approved_states_test.dart).

The audit does not mark any screen fully accepted. The remaining work under
[#135](https://github.com/yildizib/mirror-line/issues/135) requires production
state and navigation evidence, approved visual and copy correspondence, and
accessibility checks. Where an action has no established product contract, the
fixture is not a reason to enable it. Independent-network and actual-device
acceptance remains in [#126](https://github.com/yildizib/mirror-line/issues/126)
and [#138](https://github.com/yildizib/mirror-line/issues/138).

### A08 production follow-up

The accepted reset-request result now opens the dedicated, localized A08
confirmation presentation in the existing account journey. Its neutral title
and body preserve the distinction between request acceptance and email
delivery. Continue and system Back return to the sign-in screen; the previous
request controls are no longer shown. The production journey assertions are in
[`account_request_feedback_test.dart`](../app/account_request_feedback_test.dart).
This supersedes the partial A08 reachability classification at baseline;
verification, delivery, A09 completion and physical acceptance remain open.

### A01 production follow-up

The normal entry point passes the existing local initialization future to
`MirrorLineApp`. While that work is pending, the app displays the localized
startup presentation, with a slow-startup message after three seconds of
visible waiting. Completion opens the existing Welcome journey without an
artificial minimum delay. The existing best-effort initialization order and
post-initialization root behavior are preserved.

[`startup_presentation_test.dart`](../app/startup_presentation_test.dart)
exercises the actual app root with a controlled completion future: immediate
and delayed completion, EN/TR feedback, the slow threshold, disposal, and a
narrow 200% text-size viewport. The copy describes preparation rather than
session reading. This advances A01 beyond fixture-only evidence, but the
approved local-session-read contract and physical startup acceptance remain
unverified.

Two additional root tests verify that an initialization error still follows
the existing best-effort Welcome journey, and that delayed saved locale and
appearance preferences update the pending startup presentation and remain
applied when Welcome appears. These tests use controlled local futures.

### Settings and security accessibility follow-up

Session rows group their visible name, status, date and detail action into
one actionable accessibility node. The shared inline message exposes its
text exactly once in a live region, and the release-page open failure has
live-region semantics in both supported locales.

- [`session_accessibility_test.dart`](session_accessibility_test.dart):
  EN/TR at 200% text in narrow portrait and short landscape viewports;
  distinct row semantics, semantic action selection, scrolling and 48dp
  detail buttons.
- [`inline_message_semantics_test.dart`](inline_message_semantics_test.dart):
  rendered message remains visible and occurs once in its live-region label.
- [`settings_landscape_test.dart`](settings_landscape_test.dart):
  both roles and locales, 640×320 at 200% text; selected fixture navigation
  actions and Back remain scroll-reachable and meet 48dp dimensions.
- [`release_information_route_test.dart`](../features/settings/release_information_route_test.dart):
  EN/TR rendered release-page open failure has live-region semantics.

These assertions use local fixtures or fake results, and do not prove
physical TalkBack behavior or full production screen acceptance.

### MS04 history feedback follow-up

The existing Main history route exposes Back during loading, failure and
normal presentation. Retention-change and clear-operation failures have
distinct localized, unconfirmed-outcome feedback. The route rereads the
persisted selection after an operation, even if the operation reports an
error; if that read fails, the old selection is hidden. Retry in that state
performs a read only. Clearing still requires explicit confirmation; a
pending operation or an obsolete dialog action cannot launch another clear.
Unresolved operation feedback survives an unrelated action, and a successful
clear receives explicit completion feedback. The
[`history_settings_route_test.dart`](../features/settings/history_settings_route_test.dart)
route fixtures exercise these transitions with a fake history facade,
including EN/TR failures, confirmation/cancellation, persisted rereads,
read-only retries, late completion and Back.
The full approved storage-summary presentation remains unestablished.

The Main history summary now counts only received notifications owned by the
current account and device, without loading payloads or keys. Its clear and
retention actions have the same scope; other accounts and older records without
an owner remain untouched. The per-account/device retention policy defaults to
30 days and cannot be changed for another account. The
[`account_scoped_history_regression_test.dart`](../features/settings/account_scoped_history_regression_test.dart)
tests cover A-to-B-to-A isolation, missing sessions and transactional rollback.
The [`local_history_test.dart`](../features/settings/local_history_test.dart)
tests retain the explicit full-device reset and legacy-history behavior. The
route refreshes the count on entry and after mutations,
with explicit read-only summary refresh and retry. Retention and count
failures are independently presented; pending/failed counts hide stale
numbers, and obsolete responses cannot replace a newer summary or visit.
The EN/TR route tests verify these transitions and live-region result
semantics, and the Main Settings journey asserts the summary is reached.
The shared route also reports the measured size of local database files,
including SQLite sidecars when present, separately from the record count. The
copy explains that this is not total app storage and that clearing history may
not immediately shrink the files. EN/TR route fixtures exercise loading,
independent failure and read-only retry, refresh, stale-response protection and
post-clear reread. Physical-device storage-size acceptance remains open.

### SS04 Source history follow-up

Source Settings opens the same scoped history route. The Source production-shell
journey in [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart)
covers EN/TR navigation, failed read and read-only retry, cancellation, confirmed
clear, refreshed count and Back using a fake facade. The account-scope
regression test linked above checks that a scoped clear preserves other
accounts and legacy records. [`local_history_test.dart`](../features/settings/local_history_test.dart)
checks that explicit full-device reset clears history and policies without
discarding identity in that database step. The shared storage-size route
coverage is described above; physical-device acceptance remains open.

### SS03 Source reliability follow-up

Source Settings opens a reliability route with battery status and optional
device-specific auto-start guidance. Battery status can be unknown or
unavailable; opening settings does not establish that auto-start is enabled.
The route refreshes status on return and offers recovery when reads or actions
fail. The Main role does not expose this Source destination.

[`reliability_settings_route_test.dart`](../features/settings/reliability_settings_route_test.dart)
and [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) exercise
the production route with fake platform results, including EN/TR navigation,
loading and retry, battery states, unavailable platforms, OEM shortcut
availability, action failures, busy handling and resume refresh. These tests do
not establish native Android or iOS behavior or physical-device acceptance.
No dedicated 200% text-scale criterion applies to this #195 slice. SS03 is
partial evidence and does not complete #195 or T14.

### A13 session detail read feedback follow-up

The existing session detail route displays a loading skeleton while its
authoritative detail read is pending. A failed read has its own localized
recovery notice and read-only Retry action. The previously selected row
does not supply a substitute detail status or revocation action while the
read is pending or failed, including after a successful revocation followed
by a failed refresh. Back remains available. Existing revocation and
authentication handling are retained.

[`security_routes_test.dart`](../app/security_routes_test.dart) exercises
EN/TR read failure and recovery, pending reads with Back and late completion,
and a failed refresh after a successful fake revocation. The assertions
establish read-only retry and disappearance of stale detail controls, using
a fake gateway; physical acceptance remains open.

### A12/A14 list recovery follow-up

The existing session history and security activity routes distinguish failed
first-page loads from failed continuation reads. A failed first read does
not render previous rows or a continuation action. A failed continuation
retains the already loaded rows with a localized continuation-specific notice
and Retry using the existing cursor. Pending reads retain the existing
loading presentation and suppress duplicate load requests. The session
list also suppresses the previously read last-login date while reloading it.

The route tests in
[`security_routes_test.dart`](../features/account/ui/security_routes_test.dart)
use a fake account gateway to verify stale-row suppression, retained rows,
cursor reuse and successful final pages. No live account or physical-device
acceptance is established by these fixtures.

### S05 selected apps follow-up

The production search-empty state includes a localized clear-search action and
live feedback. The focused EN/TR widget test covers clearing without changing
saved selection. [Code-head CI run 47137780633](https://github.com/yildizib/mirror-line/actions/runs/47137780633)
passed 8/8 checks, including 1,516 mobile tests with zero skipped and
89.919211% aggregate coverage, Android JVM tests and the release APK. This
does not establish physical device inventory or complete S05 acceptance.

[`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) exercises
Source Settings navigation and Back in English and Turkish.
[`watched_apps_capability_test.dart`](../features/settings/watched_apps_capability_test.dart)
covers loading, empty, search, unavailable, failed list/retry, and failed save.
[`platform_compatibility_test.dart`](../features/settings/platform_compatibility_test.dart)
covers persistence and write failures. These automated tests do not establish
physical-device acceptance.

[`source_selected_apps_boundary_test.dart`](source_selected_apps_boundary_test.dart)
composes the production settings, privacy and selected-app screens with a
test-owned navigation callback. EN/TR cases cover search and no results, saved
selection after reopening, list failure and retry, and confirm selection alone
does not start the separately opened foreground relay prototype. Actual shell
navigation is covered separately by the `primary_app_shell_test.dart` cases
above; neither test establishes physical event delivery.

### S04 Source privacy overview follow-up

Source Settings opens an overview explaining sharing categories, with
navigation to persisted S05 selected apps. Content privacy is identified as
unimplemented; no hide-preview setting is claimed. English and Turkish
production-shell tests cover entry, Back, selected-apps navigation and return,
unavailable content privacy, and the absence of sharing switches and pause
actions in [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart).
The fixture follows the same read-only presentation in
[`home_permission_state_evidence_test.dart`](home_permission_state_evidence_test.dart).
Physical Android/iOS acceptance remains open.

### M01/M03 Main inbox pagination and recovery follow-up

The production `HomeFeedScreen` uses a lossless chronological merge of local
call, SMS and app-notification pages. Per-source cursors retain fetched rows
until they are shown, so a global 25-item page cannot skip events or stop at
50 items. Initial loading includes history older than yesterday. Equal
timestamps have stable ordering and IDs from different event types remain
distinct. A failed fetch retains visible rows and its cursor; Retry repeats
the failed operation. Initial failure is distinct from a genuinely empty feed.

[`home_feed_paginated_test.dart`](../features/home/home_feed_paginated_test.dart)
uses real SQLite-backed facades to cover interleaved and uneven sources across
multiple pages, old events, equal timestamps, colliding IDs, end detection,
failure/retry and refresh. English and Turkish production-widget assertions
for loading, empty, initial failure, retained rows, live-region feedback and
retry are in [`home_feed_recovery_test.dart`](../features/home/home_feed_recovery_test.dart).
The production feed also has English and Turkish coverage using a real SQLite
owner-scoped, encrypted relay-format notification. After the notification facade
loads it, the event appears for account A, is hidden after switching to B, and
reappears on returning to A: [`main_inbox_persisted_route_test.dart`](main_inbox_persisted_route_test.dart).
This test seeds a stored event and does not claim to exercise network delivery.
Full M01/M03 visual parity, Source badges, physical-device behavior and other
approved states remain open.

### M02 local event-type filters

The production Home feed exposes All, Calls, SMS and Apps filters for activity
saved on this phone. The English and Turkish widget test covers selection,
reset and the filtered empty state. Exact code-head CI run 47135033897 passed
8/8 checks, including 1,518 mobile tests with zero skipped and 89.930467%
aggregate coverage, Android JVM tests and the release APK. Source selection,
the one-Source and no-Sources states, and server history remain unverified.
This local-only slice does not complete M02.

### M08 production notification detail follow-up

The Main feed opens the selected saved notification by event ID. English and
Turkish production-route tests in
[`main_notification_detail_route_test.dart`](main_notification_detail_route_test.dart)
use encrypted, account-owned SQLite rows, including two from the same app. They
verify the selected content, view-only presentation, no package/ID exposure,
account A→B→A isolation, and the unavailable state after deletion. The test
seeds saved rows and does not establish network delivery. Reply-supported and
hidden-content states above remain fixture evidence only; trustworthy Source
attribution and physical-device acceptance remain open.

### S01–S03 Source notification access follow-up

The production Source status and attention routes read Android notification
listener access separately from the ordinary notification permission. Denied
access shows a localized explanation and opens the notification access Settings
screen; a failed launch has localized feedback. Granted access is described as
permission only, with forwarding still unknown. Unknown and unavailable states
do not offer a settings action. The route refreshes on app resume. The
[`source_notification_access_route_test.dart`](../features/home/source_notification_access_route_test.dart)
suite exercises these routes and actions in EN/TR, while
[`source_permissions_facade_test.dart`](../features/home/source_permissions_facade_test.dart)
checks Android and unsupported platform mappings. Physical Android/iOS behavior,
actual event forwarding and complete S01–S03 acceptance remain open.

The production route now distinguishes permission facts from forwarding and
connection status. [`source_status_truth_route_test.dart`](source_status_truth_route_test.dart)
checks EN/TR mixed granted/unknown/unavailable facts, a registered Main with
unknown connection, one and several actionable denials, listener Settings
failure and retry, and refresh after resume. These tests use injected platform
facts and do not establish physical Settings behavior or delivery. Verified
forwarding, active/disconnected connection states and device acceptance remain
open.

### Foreground relay retry truth (#196)

[`foreground_relay_retry_truth_test.dart`](foreground_relay_retry_truth_test.dart)
exercises the production route in English and Turkish with simulated coordinator
outcomes. A pre-enqueue failure says the notification was not saved and offers
no Retry; a held event offers Retry, and zero or partial progress retains that
action without claiming delivery. Stop clears the simulated lease and held
state. These tests do not prove encryption bytes, server acknowledgement or
physical delivery; independent-network, replay/ACK and complete product parity
remain open on #196.

### S07 Source forwarding pause: cancelled

Product cancelled Source forwarding pause. S07 and the paused variants of S01
and S04 are outside current scope and are not acceptance criteria. PR #219
recorded historical implementation and test evidence for that former scope;
it does not establish current functionality or acceptance. Other T14 work
remains subject to its own applicable acceptance evidence.

### A03 sign-in verification-required feedback follow-up

English and Turkish production-route tests in
[`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) exercise
`AUTH_FORBIDDEN` through the gateway, facade and controller. The sign-in form
retains its entries and shows inline verification-required feedback and a manual
confirmation-code action. Cancelling retains the prompt; successful manual
verification clears it and returns to sign-in without automatic authentication
or popping the root route. Other forbidden responses stay generic.

This is partial A03 evidence. A05 is reachable after registration and from the unverified sign-in prompt. Email delivery, complete state coverage, and physical-device accessibility and acceptance remain open.

### Main Source removal (#244)

The production Main Source list and detail route provides removal warning, password
confirmation, failure and success in English and Turkish.
[`main_source_devices_route_test.dart`](../app/main_source_devices_route_test.dart)
uses a controller substitute;
[`source_removal_boundary_test.dart`](../features/account/source_removal_boundary_test.dart)
exercises the mobile account boundary. The protected server action has separate
server integration coverage. This does not establish live feature health or
physical-device acceptance.

### Source Settings permission actions (SS02)

[`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart) enters the
production Source Settings route in English and Turkish, requests the phone
permission, opens notification-listener settings through a gateway substitute,
and refreshes the displayed status on a simulated app resume. It verifies the
account session is retained and the mocked Source remains active. This is not
physical Android permission or pairing-persistence evidence.

### Source self-removal (S08 / SS08 / P14–P16)

Source Status and Source Settings reach Main information; the removal action is
available there only after one active Main is identified. The already-paired
Source pairing state also reaches the same warning and password flow. The
production shell tests cover both locales, unavailable Main information,
cancellation, the already-paired entry, confirmed result, and removal-route
and controller disposal on return to sign-in. The success shell test substitutes
the account facade outcome; it does not prove a real server or device action.
See [`primary_app_shell_test.dart`](../app/primary_app_shell_test.dart).

[`source_self_unpair_route_test.dart`](../features/pairing/ui/source_self_unpair_route_test.dart)
uses a controller substitute to cover English and Turkish warning, pending,
uncertain and unavailable results, retained password on retryable errors,
password clearing on confirmed removal, invalidation and cleanup, accessible
error announcement, and local cleanup retry. [`source_self_unpair_test.dart`](../features/account/source_self_unpair_test.dart)
exercises the account boundary with simulated HTTP and storage, including
strict 204 handling, unavailable non-Source identity without DELETE or identity
clearing, account changes, cleanup retry without another DELETE, and
explicit re-enrollment after verified revoked-device login. Server integration
tests separately exercise authorization and the self-revocation contract. The
confirmed result directs the user to sign in and enroll again; it does not
claim that a revoked session can immediately pair. Physical Android/iOS and
end-to-end device acceptance remain open.
