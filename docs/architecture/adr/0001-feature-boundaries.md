# ADR 0001 — Feature boundaries and dependency direction

Status: accepted for V1 design; enforcement is tracked in [V1-298](../../features/F-298-v1-architecture-feasibility/tasks.md).

## Decision

Organize by product feature. Use the following dependency direction inside
and across features:

| Layer | Owns | May depend on |
| --- | --- | --- |
| Domain | Business invariants and domain types | Pure Kotlin and explicit domain contracts |
| Application | Use cases, orchestration, and ports for needed effects | Domain, explicit application contracts, and `kotlinx.coroutines` |
| Infrastructure | Persistence, transport, crypto library adapters, native integration | Domain, application ports, and external libraries |
| Presentation | UI state, rendering, and API request/response mapping | Application entry points and presentation-level libraries |
| Composition root | Configuration and wiring | The pieces it assembles |

Domain is Pure Kotlin: the Kotlin standard library only. Application may also
use `kotlinx.coroutines`. Both rules apply to the client and the server.
Domain and Application do not import Android, Compose, Room, Spring, JPA,
JSON libraries, transport clients, or platform APIs. Expected business outcomes use explicit
types; infrastructure failures retain their cause. Framework entities, HTTP
DTOs, and persistence pagination objects stay at their boundaries. Changes to
one feature reach another via its explicit contract.

Use constructor injection. Assemble dependencies at client and server
composition roots. Do not start a framework for a domain or application unit
test. Keep KMP shared code platform-neutral; Android implementations belong
in Android source sets or the Android host.

See [ADR 0003](0003-compose-presentation.md) for Compose presentation, state
ownership, and navigation.

## Verification

- Compile a valid common feature path through the Android build.
- Reject a Domain fixture that imports a platform or framework type.
- Reject an Application fixture that references a feature's implementation
  adapter; allow the same dependency on a declared application port.
- Keep the Spring entry point and Compose bootstrap as outer-layer code.

Use compiler/module boundaries where they can enforce the rule and targeted
architecture checks where they cannot. Introduce separate modules when a real
dependency boundary needs enforcement; avoid empty interface and adapter
layers in the bootstrap.

Detekt checks imports in `domain` and `application` paths, matching the
package layout. Import checks do not cover fully qualified references.
Server ArchUnit checks resolved bytecode dependencies. Add compiler-visible
core boundaries as the first feature modules are introduced.
