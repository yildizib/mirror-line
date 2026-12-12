# OpenSpec migration inventory

Source paths are relative to the immutable
[`708392774d0a77d3face05610b595c94e5d175bb` tree](https://github.com/yildizib/mirror-line/tree/708392774d0a77d3face05610b595c94e5d175bb/openspec).
Historical rows deliberately use that tree, not a second copied archive.
Live targets carry the surviving requirements and behavior cases. Historical
rows preserve the prior proposal or implementation evidence without treating
it as a current contract.

Graphify removal is limited to repository integration. PO checked the shared
Git configuration: `core.hooksPath` was unset and no active non-sample
Graphify hook matched. This worktree is
`.worktrees/sdlc-migration-285`; no user/global installation, data or hook was
removed or modified.

| Source path under `openspec/` | Class and target / rationale |
|---|---|
| changes/add-server-backed-e2e-sync/design.md | Historical; design at immutable tree. |
| changes/add-server-backed-e2e-sync/proposal.md | Historical; proposal at immutable tree. |
| changes/add-server-backed-e2e-sync/specs/device-key-lifecycle/spec.md | Live; [key lifecycle](../KEY_LIFECYCLE_V1.md). |
| changes/add-server-backed-e2e-sync/specs/security-audit-and-sessions/spec.md | Live; [security history](../SECURITY_HISTORY_V1.md). |
| changes/add-server-backed-e2e-sync/specs/server-api-contract/spec.md | Live; [server API](server-pairing-api.md) and [operations](operations.md). |
| changes/add-server-backed-e2e-sync/specs/server-backed-e2e-sync/spec.md | Live; [relay](../RELAY_MAILBOX_V1.md) and [product](../MIRRORLINE_PRODUCT.md). |
| changes/add-server-backed-e2e-sync/specs/server-mediated-pairing/spec.md | Live; [pairing](server-pairing-api.md). |
| changes/add-server-backed-e2e-sync/tasks.md | Open work/evidence; [F-195](../features/F-195-product-ui/tasks.md), [F-196](../features/F-196-device-parity/tasks.md), [F-197](../features/F-197-production/tasks.md), [F-198](../features/F-198-server-cutover/tasks.md), [F-199](../features/F-199-final-acceptance/tasks.md). |
| changes/address-review-findings-105/design.md | Historical; design at immutable tree. |
| changes/address-review-findings-105/proposal.md | Historical; proposal at immutable tree. |
| changes/address-review-findings-105/specs/production-storage-migration/spec.md | Live; [protected storage](mobile-behavior.md#protected-local-storage). |
| changes/address-review-findings-105/specs/settings-architecture/spec.md | Live; [mobile boundaries](mobile-behavior.md#mobile-boundaries) and [legacy cases](mobile-behavior.md#legacy-behavior-cases). |
| changes/address-review-findings-105/specs/socket-subscription-lifecycle/spec.md | Live while legacy exists; [legacy cases](mobile-behavior.md#legacy-behavior-cases). |
| changes/address-review-findings-105/specs/verification-documentation/spec.md | Live; [product](../MIRRORLINE_PRODUCT.md), [device protocol](../ANDROID_TWO_DEVICE_ACCEPTANCE_196.md); schema 7 superseded by schema 19. |
| changes/address-review-findings-105/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| changes/fix-call-sms-ui-state/.openspec.yaml | Tool metadata; immutable tree. |
| changes/fix-call-sms-ui-state/design.md | Historical; design at immutable tree. |
| changes/fix-call-sms-ui-state/proposal.md | Historical; proposal at immutable tree. |
| changes/fix-call-sms-ui-state/specs/call-ui-state/spec.md | Live; [calls](mobile-behavior.md#calls-sms-and-feeds). |
| changes/fix-call-sms-ui-state/specs/sms-ui-state/spec.md | Live; [SMS](mobile-behavior.md#calls-sms-and-feeds). |
| changes/fix-call-sms-ui-state/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| changes/fix-deleted-paginated-items/design.md | Historical; design at immutable tree. |
| changes/fix-deleted-paginated-items/proposal.md | Historical; proposal at immutable tree. |
| changes/fix-deleted-paginated-items/specs/deleted-paginated-items/spec.md | Live; [feeds](mobile-behavior.md#calls-sms-and-feeds). |
| changes/fix-deleted-paginated-items/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| changes/fix-pairing-runtime-discovery/.openspec.yaml | Tool metadata; immutable tree. |
| changes/fix-pairing-runtime-discovery/design.md | Historical; design at immutable tree. |
| changes/fix-pairing-runtime-discovery/proposal.md | Historical; proposal at immutable tree. |
| changes/fix-pairing-runtime-discovery/specs/pairing-runtime-discovery/spec.md | Live while legacy exists; [connection](mobile-behavior.md#legacy-connection-and-pairing), [cases](mobile-behavior.md#legacy-behavior-cases). |
| changes/fix-pairing-runtime-discovery/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| changes/fix-peer-identity-110/design.md | Historical; design at immutable tree. |
| changes/fix-peer-identity-110/proposal.md | Historical; proposal at immutable tree. |
| changes/fix-peer-identity-110/specs/peer-identity-recovery/spec.md | Live while legacy exists; [identity and cases](mobile-behavior.md#legacy-behavior-cases). |
| changes/fix-peer-identity-110/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| changes/fix-server-socket-reconnect-guard/.openspec.yaml | Tool metadata; immutable tree. |
| changes/fix-server-socket-reconnect-guard/design.md | Historical; design at immutable tree. |
| changes/fix-server-socket-reconnect-guard/proposal.md | Historical; proposal at immutable tree. |
| changes/fix-server-socket-reconnect-guard/specs/server-socket-reconnect/spec.md | Live while legacy exists; [connection](mobile-behavior.md#legacy-connection-and-pairing), [cases](mobile-behavior.md#legacy-behavior-cases). |
| changes/fix-server-socket-reconnect-guard/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| changes/refactor-critical-architecture-109/design.md | Historical; design at immutable tree. |
| changes/refactor-critical-architecture-109/proposal.md | Historical; proposal at immutable tree. |
| changes/refactor-critical-architecture-109/specs/architecture-verification/spec.md | Live; [mobile boundaries](mobile-behavior.md#mobile-boundaries). |
| changes/refactor-critical-architecture-109/specs/domain-presentation-separation/spec.md | Live; [mobile boundaries](mobile-behavior.md#mobile-boundaries). |
| changes/refactor-critical-architecture-109/specs/facade-transport-boundaries/spec.md | Live; [mobile boundaries](mobile-behavior.md#mobile-boundaries). |
| changes/refactor-critical-architecture-109/specs/ui-infrastructure-boundaries/spec.md | Live; [mobile boundaries](mobile-behavior.md#mobile-boundaries). |
| changes/refactor-critical-architecture-109/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| changes/restructure-monorepo-mobile-architecture/design.md | Historical; design at immutable tree. |
| changes/restructure-monorepo-mobile-architecture/proposal.md | Historical; proposal at immutable tree. |
| changes/restructure-monorepo-mobile-architecture/specs/mobile-feature-boundaries/spec.md | Live legacy compatibility in [mobile behavior](mobile-behavior.md#mobile-boundaries); earlier UI-service-to-facade layer model superseded by [five-layer contract](../refactor/plan.md#layer-contract). |
| changes/restructure-monorepo-mobile-architecture/specs/monorepo-boundaries/spec.md | Live roots and protected release in [operations](operations.md); historical hosted automation superseded by ADR-0002. |
| changes/restructure-monorepo-mobile-architecture/specs/server-skeleton/spec.md | Initial health-only product restriction superseded; live readiness, push and isolation in [operations](operations.md). |
| changes/restructure-monorepo-mobile-architecture/tasks.md | Open smoke; [F-196](../features/F-196-device-parity/tasks.md), [F-199](../features/F-199-final-acceptance/tasks.md). |
| changes/security-hardening/.openspec.yaml | Tool metadata; immutable tree. |
| changes/security-hardening/design.md | Historical; design at immutable tree. |
| changes/security-hardening/proposal.md | Historical; proposal at immutable tree. |
| changes/security-hardening/specs/authenticated-peer-transport/spec.md | Live while legacy exists; [legacy cases](mobile-behavior.md#legacy-behavior-cases). |
| changes/security-hardening/specs/secure-local-storage/spec.md | Live; [storage](mobile-behavior.md#protected-local-storage). |
| changes/security-hardening/specs/secure-pairing/spec.md | Live; [legacy cases](mobile-behavior.md#legacy-behavior-cases), [server pairing](server-pairing-api.md#pairing). |
| changes/security-hardening/tasks.md | Historical; no unchecked tasks; completed evidence at immutable tree. |
| config.yaml | Tool configuration; immutable tree. |
| specs/call-ui-state/spec.md | Live; [calls](mobile-behavior.md#calls-sms-and-feeds). |
| specs/sms-ui-state/spec.md | Live; [SMS](mobile-behavior.md#calls-sms-and-feeds). |
