# Runtime boundary requirements

- Flutter and server applications live under `apps/mobile` and `apps/server`.
  Local quality and release commands run in their owning application directory.
- VPS Compose exposes only Caddy ports 80 and 443. PostgreSQL remains on an
  internal network, with persistent storage, a healthcheck and no host port
  mapping; the server depends on database health.
- `/actuator/health/readiness` reports ready only after PostgreSQL and Flyway
  are ready. The historical initial server restriction forbidding all product
  APIs is superseded by the implemented versioned product API.
- Push carries only an opaque sync signal and targeting token, without calls,
  SMS, notifications, commands, keys or encrypted mailbox payloads. See
  [push and retention](../PUSH_RETENTION_V1.md).
- The historical release automation is superseded by
  [ADR-0002](../architecture/adr/0002-yerel-dogrulama-ve-surum-provasi.md).
  Release validation is performed when applicable; it does not authorize
  modifying or committing `pubspec.yaml` on `main`, tagging or publishing.
