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
| [8](tasks.md#phase-8) | Battery and connectivity | Background, reconnect and battery flows verified locally; physical measurements deferred to final external validation |
| [9](tasks.md#phase-9) | iOS Primary | Supported Primary flows verified on iOS |
| [10](tasks.md#phase-10) | Desktop Companion | Authorized flows verified on supported desktop targets |
| [11](tasks.md#phase-11) | Local security, performance and infrastructure hardening | Local hardening and operations checks pass |
| [12](tasks.md#phase-12) | Release rehearsal and final external verification | Local rehearsal passes first; the final external validation group is required for release acceptance |

Current execution is Android-first. iPhone, iPad, iOS simulator, and
macOS/Desktop work are deferred; phases 9 and 10 are retained as future plans.
The Android path goes directly from 8 to 11, then 12.

Build infrastructure only as a working feature needs it. Complete every
locally reproducible check with JVM tests, isolated emulators, Docker and
local service fixtures. Run broad local load checks in Phase 11 and
rehearse release and operations locally in Phase 12. Run the
[final external validation group](tasks.md#final-external-validation)
after that local work. Physical Android, live provider, and VPS evidence
remain prerequisites for release where applicable. Keep the existing
quality checks and test each slice as it lands.

V1 uses KMP and Compose Multiplatform with Android first, and a Kotlin Spring
Boot server. The hub-and-spoke model keeps message content end-to-end encrypted.
JSON is the sole wire format. Push carries only a sync signal; clients fetch
content over HTTPS (decision 033).
