# MirrorLine V1 architecture

MirrorLine has a Compose Multiplatform client with an Android host and a
Kotlin Spring Boot modular monolith. Both organize code by product feature.
The client renders feature state and calls the server through transport
adapters. The server invokes pure Kotlin use cases and uses adapters for
PostgreSQL, mail and cryptography. Device trust and encrypted message delivery
follow ADR 0002.

| Decision | Status |
| --- | --- |
| [ADR 0001 — Feature boundaries and dependency direction](adr/0001-feature-boundaries.md) | Accepted |
| [ADR 0002 — Trust and delivery boundaries](adr/0002-trust-and-delivery.md) | Accepted |
| [ADR 0003 — Compose presentation and feature state](adr/0003-compose-presentation.md) | Accepted |
| [ADR 0004 — Device link lifetime](adr/0004-link-lifetime.md) | Accepted (90 days; expired-link presentation and renewal not decided) |
