# ADR 0003 — Compose presentation and feature state

Status: accepted, 2026-12-15. Extends [ADR 0001](0001-feature-boundaries.md)
for the client. Amended 2026-12-16 with the user's approval: Application may
use `kotlinx.coroutines`; Domain stays on the Kotlin standard library.

## Context

The Android account walkthrough has reusable Compose controls and synthetic
screen state. Connecting registration to the server introduces asynchronous
work, validation feedback, retries and lifecycle concerns. A shared
`BaseService` / `UiService` inheritance chain would couple these behaviors
across features; a full reducer framework would add more structure than
the current flows need.

## Decision

Use feature-based Clean Architecture with MVVM and unidirectional data flow
for screens that coordinate asynchronous work or own meaningful UI state.

1. A route wires the screen to its feature ViewModel, collects state with
   lifecycle awareness and handles navigation. A screen renders immutable
   `UiState` and sends user actions through callbacks or a small action type.
2. The ViewModel owns presentation state and calls application entry points.
   Map domain outcomes and transport failures to UI messages at the boundary.
   Keep transient visual state local to Compose. A simple screen can use
   direct state and callbacks without a dedicated ViewModel or action type.
3. Application calls Domain and declares ports for required effects. Domain
   is Pure Kotlin: it uses the Kotlin standard library only, without
   `kotlinx.coroutines` or a JSON library. Application uses the standard
   library and may use `kotlinx.coroutines` types such as `Flow`. It does not
   choose `Dispatchers` or create a `CoroutineScope`; the outer layer that
   owns the lifetime starts and cancels the work. Android,
   Compose, lifecycle classes, HTTP/JSON DTOs, JSON libraries and ORM types
   remain outside both layers. Implement ports in
   adapters and wire dependencies by constructor injection at the app entry
   point. The server continues as the feature-based Spring Boot modular
   monolith described in ADR 0001.
4. Share the theme and genuinely reusable Compose controls by composition.
   Extract shared logic only when it represents the same responsibility or
   rule. Add folders, modules and patterns as concrete needs appear.

Flow: `Screen → action → ViewModel → Application → port → adapter`.
Results return through the ViewModel as state; the core never references the
adapter. Keep credentials and OTPs out of saved state and logs. Present
loading, validation and retry states explicitly; prevent duplicate submits.

## Consequences and verification

State transitions can be tested separately from rendering. Route ownership
keeps navigation outside business logic. Existing demo screens can be moved
behind the feature boundary as they become live, preserving the emulator
coverage. Keep the existing [quality profile](../../quality-profile.md):
verify the Kotlin dependency boundary, test state and failure transitions,
and run the emulator flow and server integration checks for each live slice.
