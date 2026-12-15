# MirrorLine V1 roadmap

Source of product decisions: [V1 decision record 001–201](memory://main/projects/yildizib/mirror-line/mirror-line-v1-ana-karar-kaydi-001-201).
Deliver vertical slices with the affected client, server, and tests together.

| Phase | Goal | Completion criterion |
| --- | --- | --- |
| [0](tasks.md#phase-0) | Flutter archive and clean Kotlin setup | Legacy reference is traceable; V1 records, skeleton, and local gate are verified |
| [1](tasks.md#phase-1) | Architecture, security, early platform feasibility planning | Architecture rules verified locally, security decisions recorded, and device protocol ready for a working feature |
| [2](tasks.md#phase-2) | Accounts and sessions | Registration, verification, recovery, and revocation verified |
| [3](tasks.md#phase-3) | Pairing and authorization | Primary-approved pairing and revoked-device rejection verified |
| [4](tasks.md#phase-4) | E2EE, delivery, ACK, and sync | Encrypted delivery, restart recovery, and replay handling verified |
| [5](tasks.md#phase-5) | Android Source → Primary SMS | Supported SMS flows verified on Android |
| [6](tasks.md#phase-6) | Calls | Supported call flows verified on Android |
| [7](tasks.md#phase-7) | App notifications | Consent and notification privacy verified |
| [8](tasks.md#phase-8) | Battery and connectivity | Background, reconnect, and battery behavior measured on devices |
| [9](tasks.md#phase-9) | iOS Primary | Supported Primary flows verified on iOS |
| [10](tasks.md#phase-10) | Desktop Companion | Authorized flows verified on supported desktop targets |
| [11](tasks.md#phase-11) | Security, performance, and physical verification | Feature-level physical checks completed and required release-candidate evidence reviewed |
| [12](tasks.md#phase-12) | Release readiness | Release rehearsal and readiness evidence accepted |

Current execution is Android-first. iPhone, iPad, iOS simulator, and
macOS/Desktop work are deferred; phases 9 and 10 are retained as future plans.

V1 uses KMP and Compose Multiplatform with Android first, and a Kotlin Spring
Boot server. The hub-and-spoke model keeps message content end-to-end encrypted.
JSON is the sole wire format. Push carries only a sync signal; clients fetch
content over HTTPS (decision 033).
