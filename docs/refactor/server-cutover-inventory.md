# LAN to server product-path inventory (#198 B2)

This maps the current project-local production paths, not physical parity. No
legacy pairing, records or queue migration is planned. Do not remove LAN until
B1's #196 independent-network physical parity and #195 UI gates are met.

| LAN operation and direction | Current producer and consumer | Server equivalent and gap |
| --- | --- | --- |
| `call_incoming`, `call_status`, `call_info`: Source → Main | `features/calls/facade/call_facade.dart` and `features/sync/facade/message_router.dart` | Encrypted mailbox transport exists and strict v1 observation/status/info DTOs are unwired foundations. No production call payload integration, call-specific consent or delivery exists. |
| `call_rejected`: Main → Source | Call actions service → sync facade → call facade/native telephony | An unwired proposed command DTO exists, but no authorized server command or safe external-action execution. Freshness, role, consent, target and durable uncertain-result handling remain necessary. |
| `sms_incoming`, `sms_status`: Source → Main | SMS facade and legacy router | No typed server SMS event/status or authorized production integration. |
| `sms_outgoing`: Main → Source | SMS actions service → legacy router → SMS facade/native send | An unwired DTO and pure admission policy check explicit trusted context and caller-supplied freshness; no real consent source, server command integration or durable external-action claim/recovery exists. Never silently send twice after uncertain outcome. |
| `notification_mirrored`: Source → Main | Notification facade and legacy router | `RelayNotificationPayload` and explicitly consented foreground `NotificationRelayCoordinator` support a selected-app encrypted path. It is not background/full-parity evidence. |
| `notification_removed`: legacy Source → Main | The native listener only clears its local dedup cache and does not forward removals; the legacy router still accepts this type, and both native and received removal handlers intentionally keep history. See `android/app/src/main/kotlin/io/github/yildizib/mirrorline/notifications/MirrorLineNotificationListener.kt`, `features/sync/facade/message_router.dart` and `features/notifications/facade/notification_facade.dart` (issue #59). | No active product equivalent is needed: preserve history. Remove the obsolete no-op LAN route with legacy transport in B9; no server removal DTO or deletion behavior is implied. |
| Pairing handshake and discovery | Pairing facade/dispatch, UDP discovery and socket manager | Server pairing gateway/facade and compared trust exist; the former LAN transport remains live. |
| ACK, ping/pong and queue | LAN socket protocol and `LegacyOutboundFacade`/sync queue | Server mailbox uses a different signed opaque envelope, recipient pull/ACK and replay retention; these are not equivalent transport control frames. |

Server `RelayAdmissionFacade` verifies signed metadata, same-account active
paired devices and key versions while storing opaque ciphertext. It cannot
inspect product payloads or infer consent. Mobile `EncryptedRelayFacade` and
key lifecycle facades provide cryptography and replay foundations, not an
implicit grant for each product operation. Current notification foreground
consent must not be reused as call/SMS consent. Freshness, trusted session,
role, target, explicit purpose-specific consent and capability must be checked
from trusted context before a product event or command is accepted.

The call observation v1 domain policy is intentionally unwired. It neither
sends or receives events nor authorizes call rejection, SMS or any OS action.
The sender/receiver freshness window and real consent/capability sources must
be selected and wired in later work. Production push and physical evidence
remain separate #197 and #196 gates.

## B5 observation persistence boundary

Current `call_event` and `sms_message` tables lack account/device owner columns,
and their DAOs replace an existing row with the same global ID. Their read
methods are unscoped. The deterministic
`apps/mobile/test/features/sync/base/legacy_observation_storage_boundary_test.dart`
characterizes both properties; it does not simulate account authentication.
Consequently these legacy DAOs must not be used as the commit target for
server observations merely by routing a decrypted envelope to the LAN handler.

The notification path is narrower: `SyncPersistenceDao.completeNotificationInbox`
commits an owner-scoped notification and replay tombstone in one SQLite
transaction, with session checks around commit; the mailbox ACK follows commit.
Generic `EncryptedRelayFacade.pullNext` instead durably claims an external
dispatch and records uncertain outcomes, and is not an atomic history insert.

A future call/SMS observation store needs an explicit design before wiring:
owner account and recipient device must scope every read, write and deletion;
authenticated sender device and message identity must prevent cross-Source and
cross-account collisions; encrypted observation data and replay completion
must commit atomically before ACK. Distinguish event updates from new events,
and retain existing legacy history and identity without implicit migration or
reset. A separate owner-scoped store versus a compatible schema extension and
the required scoped history UI integration remain decisions, not implemented
behavior. Real purpose-specific consent, current session/trust, capability and
freshness must be enforced before such a transaction is reached.
