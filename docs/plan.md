# MirrorLine V1 roadmap

Source of product decisions: [V1 decision record 001–201](memory://main/projects/yildizib/mirror-line/mirror-line-v1-ana-karar-kaydi-001-201).
Deliver vertical slices with the affected client, server, and tests together.
Follow the [architecture decisions](architecture/README.md) when connecting
Android screens to each live slice.

| Phase | Goal | Completion criterion |
| --- | --- | --- |
| [0](tasks.md#phase-0) | Flutter archive and clean Kotlin setup | Legacy reference is traceable; V1 records, skeleton, and local gate are verified |
| [1](tasks.md#phase-1) | Architecture, security, early platform feasibility planning | Architecture rules verified locally, security decisions recorded, and device protocol ready for a working feature |
| [2A](tasks.md#phase-2) | Android UI and navigation | On an emulator, navigate from welcome through account screens to the empty home screen using test data |
| [2B](tasks.md#phase-2) | Registration and first login | Android registers, verifies email and signs in against the local server |
| [2C](tasks.md#phase-2) | Sessions and account security | Session rotation, revocation, recovery, security settings and deletion verified |
| [3](tasks.md#phase-3) | Pairing and authorization | Primary-approved pairing and revoked-device rejection verified |
| [4](tasks.md#phase-4) | E2EE, delivery, ACK, and sync | Encrypted delivery, restart recovery, and replay handling verified |
| [5](tasks.md#phase-5) | Android Source → Primary SMS | Supported SMS flows verified on Android |
| [6](tasks.md#phase-6) | Calls | Supported call flows verified on Android |
| [7](tasks.md#phase-7) | App notifications | Consent and notification privacy verified |
| [8](tasks.md#phase-8) | Battery and connectivity | Background, reconnect and battery flows verified with emulators and fixtures; physical measurements deferred to Phase 11 |
| [9](tasks.md#phase-9) | iOS Primary | Supported Primary flows verified on iOS |
| [10](tasks.md#phase-10) | Desktop Companion | Authorized flows verified on supported desktop targets |
| [11](tasks.md#phase-11) | Android security, performance, infrastructure hardening and physical verification | Begin hardware verification only after Phase 8 and completion of all in-scope Android V1 screens |
| [12](tasks.md#phase-12) | Release readiness | Release rehearsal and readiness evidence accepted |

Current execution is Android-first. iPhone, iPad, iOS simulator, and
macOS/Desktop work are deferred; phases 9 and 10 are retained as future plans.
The Android path goes directly from 8 to 11, then 12.

Build infrastructure only as a working feature needs it. Use emulators and
local fixtures until all in-scope Android V1 screens and their flows are
complete. Verify physical devices, including hardware-specific Doze and OEM
behavior, in Phase 11. Add push when sync needs it. Reserve broad load tests
for Phase 11 and production mail and deployment preparation for Phase 12. Keep the
existing quality checks and test each slice as it lands.

V1 uses KMP and Compose Multiplatform with Android first, and a Kotlin Spring
Boot server. The hub-and-spoke model keeps message content end-to-end encrypted.
JSON is the sole wire format. Push carries only a sync signal; clients fetch
content over HTTPS (decision 033).
