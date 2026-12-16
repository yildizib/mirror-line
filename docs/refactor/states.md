# UI-RESTORE · State ledger

[Plan](plan.md) · [Screen owners and expected behavior](screen-map.md) · [Decision keys](decisions.md) · [Tasks](tasks.md)

One row per [manifest](reference/03_SCREEN_MANIFEST.md) state, in source order. A missing variant column means `default` except for X components. A suffix is a stable local evidence key, not an app route. Registry means a name match in `tools/mobile-wireframe/src/screens.ts` at 47c37fe, not proof of rendering or implementation. Spec only requires a reviewed reference if brought into scope. Class is the screen-level planning approach; the decision column narrows the state where necessary. A dash still inherits global rules and the screen map. A gap is evaluated in UI-01.2 before its destination task. Track execution only in the task table and delivery record.

For each included row, drive the named state using synthetic UI inputs, check TR/EN copy, layout and recovery against the [error matrix](reference/05_STATE_ERROR_MATRIX.md) as adjusted by the decisions, and record evidence by key. Prove data-changing actions separately on an isolated live stack. Record approved exclusions by key/range and reason; do not count missing behavior as passing.

| Key | Destination | State | Prototype | Class | Decision | Destination task |
|---|---|---|---|---|---|---|
| A01.01 | Launch | default | Registry | Adapt | — | UI-03.1 |
| A01.02 | Launch | slow startup | Registry | Adapt | — | UI-03.1 |
| A02.01 | Welcome | default | Registry | Adapt | — | UI-03.1 |
| A03.01 | Sign in | default | Registry | Restyle | — | UI-03.2 |
| A03.02 | Sign in | submitting | Registry | Restyle | — | UI-03.2 |
| A03.03 | Sign in | wrong credentials | Registry | Restyle | — | UI-03.2 |
| A03.04 | Sign in | offline | Registry | Restyle | — | UI-03.2 |
| A04.01 | Create account | default | Registry | Adapt | D4 | UI-03.2 |
| A04.02 | Create account | validation errors | Registry | Adapt | D4 | UI-03.2 |
| A04.03 | Create account | submitting | Registry | Adapt | D4 | UI-03.2 |
| A04.04 | Create account | email exists | Registry | Adapt | D4 | UI-03.2 |
| A04.05 | Create account | offline | Registry | Adapt | D4 | UI-03.2 |
| A05.01 | Verify email | pending | Registry | Adapt | D4 | UI-03.2 |
| A05.02 | Verify email | cooldown | Registry | Adapt | D4 | UI-03.2 |
| A05.03 | Verify email | expired | Registry | Adapt | D4 | UI-03.2 |
| A05.04 | Verify email | verified | Registry | Adapt | D4 | UI-03.2 |
| A05.05 | Verify email | resend failed | Registry | Adapt | D4 | UI-03.2 |
| A06.01 | Change registration email | default | Registry | Investigate | G01 | UI-03.2 |
| A06.02 | Change registration email | invalid | Registry | Investigate | G01 | UI-03.2 |
| A06.03 | Change registration email | already used | Registry | Investigate | G01 | UI-03.2 |
| A06.04 | Change registration email | submitting | Registry | Investigate | G01 | UI-03.2 |
| A07.01 | Forgot password | default | Registry | Adapt | — | UI-03.2 |
| A07.02 | Forgot password | invalid | Registry | Adapt | — | UI-03.2 |
| A07.03 | Forgot password | submitting | Registry | Adapt | — | UI-03.2 |
| A07.04 | Forgot password | accepted | Registry | Adapt | — | UI-03.2 |
| A07.05 | Forgot password | failed | Registry | Adapt | — | UI-03.2 |
| A08.01 | Reset email sent | default | Registry | Adapt | — | UI-03.2 |
| A09.01 | Create new password | default | Registry | Adapt | D4 | UI-03.2 |
| A09.02 | Create new password | invalid | Registry | Adapt | D4 | UI-03.2 |
| A09.03 | Create new password | expired link | Registry | Adapt | D4 | UI-03.2 |
| A09.04 | Create new password | success | Registry | Adapt | D4 | UI-03.2 |
| A10.01 | Update banner | visible | Registry | Investigate | G02 | UI-03.2 |
| A10.02 | Update banner | dismissed | Registry | Investigate | G02 | UI-03.2 |
| A11.01 | Update detail | available | Registry | Investigate | G02 | UI-03.2 |
| A11.02 | Update detail | check failed | Registry | Investigate | G02 | UI-03.2 |
| A11.03 | Update detail | current | Registry | Investigate | G02 | UI-03.2 |
| A12.01 | Active sessions | loading | Spec only | Investigate | G03 | UI-03.2 |
| A12.02 | Active sessions | populated | Spec only | Investigate | G03 | UI-03.2 |
| A12.03 | Active sessions | empty | Spec only | Investigate | G03 | UI-03.2 |
| A12.04 | Active sessions | failed | Spec only | Investigate | G03 | UI-03.2 |
| A13.01 | Session detail | current | Spec only | Investigate | G03 | UI-03.2 |
| A13.02 | Session detail | active | Spec only | Investigate | G03 | UI-03.2 |
| A13.03 | Session detail | revoked | Spec only | Investigate | G03 | UI-03.2 |
| A13.04 | Session detail | failed | Spec only | Investigate | G03 | UI-03.2 |
| A14.01 | Security activity | loading | Spec only | Investigate | G03 | UI-03.2 |
| A14.02 | Security activity | populated | Spec only | Investigate | G03 | UI-03.2 |
| A14.03 | Security activity | empty | Spec only | Investigate | G03 | UI-03.2 |
| A14.04 | Security activity | failed | Spec only | Investigate | G03 | UI-03.2 |
| R01.01 | Choose role | default | Registry | Adapt | — | UI-03.3 |
| R02.01 | Confirm role | Main | Registry | Adapt | — | UI-03.3 |
| R02.02 | Confirm role | Source | Registry | Adapt | — | UI-03.3 |
| R03.01 | Existing Main detected | default | Registry | Adapt | — | UI-03.3 |
| R04.01 | Replace Main consequences | default | Registry | Adapt | D3 | UI-03.3 |
| R05.01 | Reauthenticate | default | Registry | Adapt | D3 | UI-03.3 |
| R05.02 | Reauthenticate | failed | Registry | Adapt | D3 | UI-03.3 |
| R05.03 | Reauthenticate | submitting | Registry | Adapt | D3 | UI-03.3 |
| R06.01 | Final replacement confirmation | default | Registry | Adapt | D3 | UI-03.3 |
| R06.02 | Final replacement confirmation | processing | Registry | Adapt | D3 | UI-03.3 |
| R06.03 | Final replacement confirmation | failed | Registry | Adapt | D3 | UI-03.3 |
| R07.01 | Main ready | zero Sources | Registry | Compose | — | UI-03.3 |
| R07.02 | Main ready | returning Main | Registry | Compose | — | UI-03.3 |
| R08.01 | Register this device | default | Spec only | Investigate | G04 | UI-03.3 |
| R08.02 | Register this device | registering | Spec only | Investigate | G04 | UI-03.3 |
| R08.03 | Register this device | failed | Spec only | Investigate | G04 | UI-03.3 |
| P01.01 | Source list | 0 | Registry | Compose | — | UI-04.1 |
| P01.02 | Source list | 1–4 | Registry | Compose | G05 | UI-04.1 |
| P01.03 | Source list | 5 of 5 | Registry | Compose | G05 | UI-04.1 |
| P01.04 | Source list | unavailable | Registry | Compose | — | UI-04.1 |
| P02.01 | Pairing eligibility | checking | Registry | Investigate | G05 | UI-04.1 |
| P02.02 | Pairing eligibility | failed | Registry | Investigate | G05 | UI-04.1 |
| P03.01 | Limit reached | default | Registry | Investigate | G05 | UI-04.1 |
| P04.01 | Pairing introduction | default | Registry | Adapt | D2 | UI-04.1 |
| P05.01 | Main pairing code | active | Registry | Adapt | D2 | UI-04.1 |
| P05.02 | Main pairing code | expiring | Registry | Adapt | D2 | UI-04.1 |
| P05.03 | Main pairing code | expired | Registry | Adapt | D2 | UI-04.1 |
| P05.04 | Main pairing code | refreshing | Registry | Adapt | D2 | UI-04.1 |
| P06.01 | Source QR scanner | default | Registry | Adapt | D2 | UI-04.1 |
| P06.02 | Source QR scanner | permission denied | Registry | Adapt | D2 | UI-04.1 |
| P06.03 | Source QR scanner | unavailable | Registry | Adapt | D2 | UI-04.1 |
| P07.01 | Enter short code | default | Registry | Adapt | D2 | UI-04.1 |
| P07.02 | Enter short code | invalid | Registry | Adapt | D2 | UI-04.1 |
| P07.03 | Enter short code | expired | Registry | Adapt | D2 | UI-04.1 |
| P07.04 | Enter short code | submitting | Registry | Adapt | D2 | UI-04.1 |
| P08.01 | Pairing code invalid | invalid | Registry | Restyle | — | UI-04.1 |
| P08.02 | Pairing code invalid | expired | Registry | Restyle | — | UI-04.1 |
| P09.01 | Verification comparison | Main | Registry | Restyle | — | UI-04.1 |
| P09.02 | Verification comparison | Source | Registry | Restyle | — | UI-04.1 |
| P10.01 | Review Source | default | Registry | Restyle | — | UI-04.1 |
| P10.02 | Review Source | submitting | Registry | Restyle | — | UI-04.1 |
| P11.01 | Pairing success | Main | Registry | Restyle | — | UI-04.1 |
| P11.02 | Pairing success | Source | Registry | Restyle | — | UI-04.1 |
| P12.01 | Pairing failed | generic | Registry | Restyle | — | UI-04.1 |
| P12.02 | Pairing failed | rejected | Registry | Restyle | — | UI-04.1 |
| P12.03 | Pairing failed | timed out | Registry | Restyle | — | UI-04.1 |
| P12.04 | Pairing failed | quota changed | Registry | Restyle | G05 | UI-04.1 |
| P13.01 | Source already paired | connected | Registry | Adapt | — | UI-04.1 |
| P13.02 | Source already paired | Main unavailable | Registry | Adapt | — | UI-04.1 |
| P14.01 | Remove current Main warning | default | Registry | Adapt | — | UI-04.1 |
| P15.01 | Unpair reauthentication | default | Registry | Adapt | D3 | UI-04.1 |
| P15.02 | Unpair reauthentication | failed | Registry | Adapt | D3 | UI-04.1 |
| P15.03 | Unpair reauthentication | processing | Registry | Adapt | D3 | UI-04.1 |
| P16.01 | Connection removed | default | Registry | Adapt | — | UI-04.1 |
| P17.01 | Pairing security status | waiting for proof | Spec only | Investigate | G06 | UI-04.1 |
| P17.02 | Pairing security status | comparison required | Spec only | Investigate | G06 | UI-04.1 |
| P17.03 | Pairing security status | verified | Spec only | Investigate | G06 | UI-04.1 |
| P17.04 | Pairing security status | failed | Spec only | Investigate | G06 | UI-04.1 |
| MP01.01 | Main permission intro | default | Registry | Adapt | D2 | UI-04.2 |
| MP02.01 | Notification result | granted | Registry | Adapt | — | UI-04.2 |
| MP02.02 | Notification result | denied | Registry | Adapt | — | UI-04.2 |
| MP02.03 | Notification result | permanently denied | Registry | Adapt | — | UI-04.2 |
| SP01.01 | Permission overview | fresh | Registry | Compose | — | UI-04.2 |
| SP01.02 | Permission overview | partially complete | Registry | Compose | — | UI-04.2 |
| SP01.03 | Permission overview | complete | Registry | Compose | — | UI-04.2 |
| SP02.01 | Call monitoring | not requested | Registry | Adapt | — | UI-04.2 |
| SP02.02 | Call monitoring | granted | Registry | Adapt | — | UI-04.2 |
| SP02.03 | Call monitoring | denied | Registry | Adapt | — | UI-04.2 |
| SP02.04 | Call monitoring | unavailable | Registry | Adapt | — | UI-04.2 |
| SP03.01 | SMS access | not requested | Registry | Adapt | — | UI-04.2 |
| SP03.02 | SMS access | granted | Registry | Adapt | — | UI-04.2 |
| SP03.03 | SMS access | denied | Registry | Adapt | — | UI-04.2 |
| SP03.04 | SMS access | unavailable | Registry | Adapt | — | UI-04.2 |
| SP04.01 | App notification access | off | Registry | Adapt | — | UI-04.2 |
| SP04.02 | App notification access | checking | Registry | Adapt | — | UI-04.2 |
| SP04.03 | App notification access | on | Registry | Adapt | — | UI-04.2 |
| SP04.04 | App notification access | unavailable | Registry | Adapt | — | UI-04.2 |
| SP05.01 | Service notification | not requested | Registry | Investigate | G07 | UI-04.2 |
| SP05.02 | Service notification | granted | Registry | Investigate | G07 | UI-04.2 |
| SP05.03 | Service notification | denied | Registry | Investigate | G07 | UI-04.2 |
| SP06.01 | Optional contacts | not requested | Registry | Adapt | — | UI-04.2 |
| SP06.02 | Optional contacts | granted | Registry | Adapt | — | UI-04.2 |
| SP06.03 | Optional contacts | skipped | Registry | Adapt | — | UI-04.2 |
| SP06.04 | Optional contacts | denied | Registry | Adapt | — | UI-04.2 |
| SP07.01 | Battery recommendation | unknown | Registry | Investigate | G07 | UI-04.2 |
| SP07.02 | Battery recommendation | optimized | Registry | Investigate | G07 | UI-04.2 |
| SP07.03 | Battery recommendation | exempt | Registry | Investigate | G07 | UI-04.2 |
| SP07.04 | Battery recommendation | unavailable | Registry | Investigate | G07 | UI-04.2 |
| SP08.01 | Auto-start recommendation | available | Registry | Investigate | G07 | UI-04.2 |
| SP08.02 | Auto-start recommendation | enabled | Registry | Investigate | G07 | UI-04.2 |
| SP08.03 | Auto-start recommendation | unavailable | Registry | Investigate | G07 | UI-04.2 |
| SP09.01 | Permission summary | all active | Registry | Compose | — | UI-04.2 |
| SP09.02 | Permission summary | partial | Registry | Compose | — | UI-04.2 |
| SP09.03 | Permission summary | needs attention | Registry | Compose | — | UI-04.2 |
| M01.01 | Inbox | loading | Registry | Compose | D5 | UI-05.1 |
| M01.02 | Inbox | populated | Registry | Compose | D5 | UI-05.1 |
| M01.03 | Inbox | empty | Registry | Compose | D5 | UI-05.1 |
| M01.04 | Inbox | cached | Registry | Compose | D5 | UI-05.1 |
| M01.05 | Inbox | failed | Registry | Compose | D5 | UI-05.1 |
| M02.01 | Inbox filters | all | Registry | Compose | D5 | UI-05.1 |
| M02.02 | Inbox filters | one Source | Registry | Compose | D5 | UI-05.1 |
| M02.03 | Inbox filters | no Sources | Registry | Compose | D5 | UI-05.1 |
| M03.01 | Inbox pagination | loading more | Registry | Compose | D5 | UI-05.1 |
| M03.02 | Inbox pagination | retry | Registry | Compose | D5 | UI-05.1 |
| M03.03 | Inbox pagination | end | Registry | Compose | D5 | UI-05.1 |
| M04.01 | Call detail | ringing | Registry | Restyle | — | UI-05.2 |
| M04.02 | Call detail | answered | Registry | Restyle | — | UI-05.2 |
| M04.03 | Call detail | missed | Registry | Restyle | — | UI-05.2 |
| M04.04 | Call detail | ended | Registry | Restyle | — | UI-05.2 |
| M04.05 | Call detail | stale action | Registry | Restyle | — | UI-05.2 |
| M05.01 | SMS thread list | loading | Registry | Restyle | — | UI-05.2 |
| M05.02 | SMS thread list | populated | Registry | Restyle | — | UI-05.2 |
| M05.03 | SMS thread list | empty | Registry | Restyle | — | UI-05.2 |
| M05.04 | SMS thread list | failed | Registry | Restyle | — | UI-05.2 |
| M06.01 | SMS conversation | populated | Registry | Restyle | — | UI-05.2 |
| M06.02 | SMS conversation | loading older | Registry | Restyle | D5 | UI-05.2 |
| M06.03 | SMS conversation | retry | Registry | Restyle | — | UI-05.2 |
| M06.04 | SMS conversation | new-message chip | Registry | Restyle | — | UI-05.2 |
| M07.01 | Message send state | sending | Registry | Restyle | — | UI-05.2 |
| M07.02 | Message send state | queued | Registry | Restyle | — | UI-05.2 |
| M07.03 | Message send state | sent | Registry | Restyle | — | UI-05.2 |
| M07.04 | Message send state | failed | Registry | Restyle | — | UI-05.2 |
| M07.05 | Message send state | expired | Registry | Restyle | — | UI-05.2 |
| M08.01 | App notification detail | reply supported | Registry | Restyle | — | UI-05.2 |
| M08.02 | App notification detail | view only | Registry | Restyle | — | UI-05.2 |
| M08.03 | App notification detail | hidden content | Registry | Restyle | — | UI-05.2 |
| M09.01 | Devices | 0 | Registry | Compose | — | UI-05.3 |
| M09.02 | Devices | 1–4 | Registry | Compose | G05 | UI-05.3 |
| M09.03 | Devices | 5 of 5 | Registry | Compose | G05 | UI-05.3 |
| M09.04 | Devices | unavailable | Registry | Compose | — | UI-05.3 |
| M10.01 | Device detail | healthy | Registry | Compose | — | UI-05.3 |
| M10.02 | Device detail | limited | Registry | Compose | — | UI-05.3 |
| M10.03 | Device detail | inactive | Registry | Compose | — | UI-05.3 |
| M11.01 | Remove Source | default | Registry | Restyle | — | UI-05.3 |
| M11.02 | Remove Source | processing | Registry | Restyle | — | UI-05.3 |
| M11.03 | Remove Source | failed | Registry | Restyle | — | UI-05.3 |
| S01.01 | Source status | active | Registry | Compose | — | UI-06.1 |
| S01.02 | Source status | needs attention | Registry | Compose | — | UI-06.1 |
| S01.03 | Source status | disconnected | Registry | Compose | — | UI-06.1 |
| S02.01 | Feature status list | all active | Registry | Compose | — | UI-06.1 |
| S02.02 | Feature status list | mixed | Registry | Compose | — | UI-06.1 |
| S02.03 | Feature status list | unavailable | Registry | Compose | — | UI-06.1 |
| S03.01 | Attention detail | one | Registry | Compose | — | UI-06.1 |
| S03.02 | Attention detail | several | Registry | Compose | — | UI-06.1 |
| S04.01 | Privacy overview | default | Registry | Compose | — | UI-06.2 |
| S05.01 | Selected apps | loading | Registry | Compose | — | UI-06.2 |
| S05.02 | Selected apps | populated | Registry | Compose | — | UI-06.2 |
| S05.03 | Selected apps | empty search | Registry | Compose | — | UI-06.2 |
| S05.04 | Selected apps | failed | Registry | Compose | — | UI-06.2 |
| S06.01 | Content privacy | default | Registry | Investigate | G08 | UI-06.2 |
| S08.01 | Main information | connected | Registry | Adapt | — | UI-06.2 |
| S08.02 | Main information | unavailable | Registry | Adapt | — | UI-06.2 |
| MS01.01 | Main Settings | default | Registry | Compose | — | UI-05.3 |
| MS02.01 | Notification preferences | default | Registry | Investigate | G09 | UI-05.3 |
| MS03.01 | Privacy and appearance | default | Registry | Investigate | G09 | UI-05.3 |
| MS04.01 | Storage and history | default | Registry | Investigate | G10 | UI-05.3 |
| MS05.01 | Account and security | default | Registry | Restyle | — | UI-05.3 |
| MS06.01 | Language | default | Registry | Compose | — | UI-05.3 |
| MS07.01 | Update check | default | Registry | Investigate | G02 | UI-05.3 |
| MS08.01 | Diagnostics | default | Registry | Investigate | G11 | UI-05.3 |
| MS09.01 | Sign out | default | Registry | Restyle | — | UI-05.3 |
| SS01.01 | Source Settings | default | Registry | Compose | — | UI-06.2 |
| SS02.01 | Android permissions | default | Registry | Compose | — | UI-06.2 |
| SS03.01 | Reliability settings | default | Registry | Investigate | G07 | UI-06.2 |
| SS04.01 | Storage and history | default | Registry | Investigate | G10 | UI-06.2 |
| SS05.01 | Language | default | Registry | Compose | — | UI-06.2 |
| SS06.01 | Update check | default | Registry | Investigate | G02 | UI-06.2 |
| SS07.01 | Diagnostics | default | Registry | Investigate | G11 | UI-06.2 |
| SS08.01 | Remove connection | default | Registry | Adapt | D3 | UI-06.2 |
| SS09.01 | Sign out | default | Registry | Investigate | G12 | UI-06.2 |
| SS10.01 | Keys and sync security | current | Spec only | Investigate | G06 | UI-06.2 |
| SS10.02 | Keys and sync security | rotation due | Spec only | Investigate | G06 | UI-06.2 |
| SS10.03 | Keys and sync security | awaiting acknowledgement | Spec only | Investigate | G06 | UI-06.2 |
| SS10.04 | Keys and sync security | recovery required | Spec only | Investigate | G06 | UI-06.2 |
| X01.01 | Snackbar | success | Registry | Shared | — | UI-02.1 |
| X01.02 | Snackbar | neutral | Registry | Shared | — | UI-02.1 |
| X01.03 | Snackbar | warning with action | Registry | Shared | — | UI-02.1 |
| X02.01 | Persistent banner | offline/cached | Registry | Shared | — | UI-02.1 |
| X02.02 | Persistent banner | needs attention | Registry | Shared | — | UI-02.1 |
| X02.03 | Persistent banner | update available | Registry | Shared | G02 | UI-02.1 |
| X03.01 | Inline error row | retry | Registry | Shared | — | UI-02.1 |
| X03.02 | Inline error row | settings action | Registry | Shared | — | UI-02.1 |
| X03.03 | Inline error row | unavailable | Registry | Shared | — | UI-02.1 |
| X04.01 | Empty state | no events | Registry | Shared | — | UI-02.1 |
| X04.02 | Empty state | no Sources | Registry | Shared | — | UI-02.1 |
| X04.03 | Empty state | no selected apps | Registry | Shared | — | UI-02.1 |
| X04.04 | Empty state | no search results | Registry | Shared | — | UI-02.1 |
| X05.01 | Full-page error | authentication required | Registry | Shared | — | UI-02.1 |
| X05.02 | Full-page error | content unavailable | Registry | Shared | — | UI-02.1 |
| X05.03 | Full-page error | unsupported capability | Registry | Shared | — | UI-02.1 |
| X06.01 | Confirmation dialog | normal | Registry | Shared | — | UI-02.1 |
| X06.02 | Confirmation dialog | destructive | Registry | Shared | — | UI-02.1 |
| X06.03 | Confirmation dialog | security-sensitive | Registry | Shared | — | UI-02.1 |
| X07.01 | Reauthentication sheet | default | Registry | Shared | D3 | UI-02.1 |
| X07.02 | Reauthentication sheet | submitting | Registry | Shared | D3 | UI-02.1 |
| X07.03 | Reauthentication sheet | failed | Registry | Shared | D3 | UI-02.1 |
| X08.01 | Skeleton set | form | Registry | Shared | — | UI-02.1 |
| X08.02 | Skeleton set | event rows | Registry | Shared | — | UI-02.1 |
| X08.03 | Skeleton set | device rows | Registry | Shared | — | UI-02.1 |
| X08.04 | Skeleton set | conversation rows | Registry | Shared | — | UI-02.1 |
| X09.01 | Sync status notice | synchronizing | Spec only | Shared | G06 | UI-02.1 |
| X09.02 | Sync status notice | delayed | Spec only | Shared | G06 | UI-02.1 |
| X09.03 | Sync status notice | mailbox expired | Spec only | Shared | G06 | UI-02.1 |
| X09.04 | Sync status notice | security check required | Spec only | Shared | G06 | UI-02.1 |
