# MirrorLine VPS stack

The production-shaped stack exposes only Caddy on ports 80/443. Caddy and
the Spring server share the edge network; the server and PostgreSQL share
the internal data network. Neither the server nor PostgreSQL publishes a
host port.

1. Copy `.env.example` to `.env` and replace every placeholder. Set
   `MIRRORLINE_PAIRING_CODE_HMAC_KEY` to the unpadded base64url encoding of at
   least 32 cryptographically random bytes. It is a production secret used to
   derive retry-safe pairing transfer codes; do not commit it.
2. Put the Firebase service-account JSON at the configured secret path.
3. Validate with `docker compose config --quiet`.
4. Start with `docker compose up --build -d` only on the target VPS.

No deployment is performed by repository CI.

Operational procedures: [production configuration](CONFIGURATION.md),
[health, metrics and logs](OBSERVABILITY.md), [backup and recovery](RECOVERY.md),
and [incident response](INCIDENTS.md). Backups and off-host copies are not scheduled
or configured by this stack; an operator must arrange and monitor them.
