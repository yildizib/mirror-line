# LAN to server product-path inventory (#198 B2)

This maps the current project-local production paths, not physical parity. No
legacy pairing, records or queue migration is planned. Do not remove LAN until
B1's #196 independent-network physical parity and #195 UI gates are met.

| LAN operation and direction | Current producer and consumer | Server equivalent and gap |
| --- | --- | --- |
| `call_incoming`, `call_status`, `call_info`: Source → Main | `features/calls/facade/call_facade.dart` and `features/sync/facade/message_router.dart` | Encrypted mailbox transport exists, but no production call observation/status/info payload, call-specific consent or delivery integration. A strict incoming observation DTO and policy are domain foundations only. |
| `call_rejected`: Main → Source | Call actions service → sync facade → call facade/native telephony | No server command contract or safe external-action execution. Freshness, role, consent, target and durable uncertain-result handling remain necessary. |
| `sms_incoming`, `sms_status`: Source → Main | SMS facade and legacy router | No typed server SMS event/status or authorized production integration. |
| `sms_outgoing`: Main → Source | SMS actions service → legacy router → SMS facade/native send | No server reply command or durable external-action claim/recovery. Never silently send twice after uncertain outcome. |
| `notification_mirrored`: Source → Main | Notification facade and legacy router | `RelayNotificationPayload` and explicitly consented foreground `NotificationRelayCoordinator` support a selected-app encrypted path. It is not background/full-parity evidence. |
| `notification_removed`: Source → Main | Notification facade and legacy router | No corresponding production server removal event is established. |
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
