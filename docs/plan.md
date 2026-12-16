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
| [12](tasks.md#phase-12) | Local release rehearsal | Debug install, upgrade, restart, rollback and recovery pass on the rehearsal candidate |
| [13](tasks.md#phase-13) | Reusable local QA stack | A disposable Compose stack passes an HTTPS account and mail smoke check and removes its resources |
| [14](tasks.md#phase-14) | Android end-to-end automation | Two emulators repeat Source-to-Primary journeys against the local stack |
| [15](tasks.md#phase-15) | Offline recovery and sync | Reconnect after interruption without losing or duplicating accepted events |
| [16](tasks.md#phase-16) | Authorization and privacy | Revocation, role scope and data protection regression checks pass |
| [17](tasks.md#phase-17) | Backend load | Workload, throughput, latency and resource results are reproducible |
| [18](tasks.md#phase-18) | Data durability and recovery | Interrupted services and restore preserve expected delivery state |
| [19](tasks.md#phase-19) | Android lifecycle resilience | Emulator process death, restart and background behavior are verified |
| [20](tasks.md#phase-20) | UX and accessibility | Critical interactions, errors and accessibility pass on emulator targets |
| [21](tasks.md#phase-21) | Local operations | Health and diagnostic signals are useful and exclude secrets and content |
| [22](tasks.md#phase-22) | Local soak and compatibility | Five-minute Compose sampling and teardown pass, along with paired API 35/37 checks |
| [23](tasks.md#phase-23) | Final local Android candidate | Exact candidate gate and accumulated applicable local evidence pass |
| [23A](tasks.md#phase-23a) | [Restore the Android design in Compose](refactor/plan.md) | Approved visual pilot, live Main and Source flows, resolved state inventory and a newly accepted local candidate |
| [24](tasks.md#final-external-validation) | Grouped external validation | Physical Android, carriers, live providers and the authorized host supply target evidence, including a 24-hour backend soak |

Current execution is Android-first. iPhone, iPad, iOS simulator, and
macOS/Desktop work are deferred; phases 9 and 10 are retained as future plans.
The Android path goes directly from 8 to 11, then through phases 12–23
and [Phase 23A](refactor/plan.md) before grouped external validation. Keep the
Phase 23 baseline intact; use the newly accepted candidate for Phase 24.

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
