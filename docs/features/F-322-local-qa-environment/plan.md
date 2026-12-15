# Phase 13 — Reusable local QA stack

Issue: [#322](https://github.com/yildizib/mirror-line/issues/322).

| Check | Local acceptance |
| --- | --- |
| Q1 | Start the real server JAR, PostgreSQL, Mailpit and Caddy under a unique Compose project. |
| Q2 | Verify certificate trust, registration, mail delivery, email verification, and a signed-in session with synthetic data. |
| Q3 | Tear down the project's containers, networks and volumes and verify their removal. |
| Q4 | Run the repository quality gate on the exact candidate and retain the stack smoke log. |

Build and run the fixture locally with Docker Compose v2 or newer:

```sh
./gradlew :apps:server:bootJar
tools/qa/run-local-stack --jar apps/server/build/libs/server.jar
```

Add `--keep-open` to reuse the stack in an emulator session. The script
prints the Mailpit address and temporary TLS certificate path. The Android
debug client expects host ports 8080 (HTTP) and 18443 (HTTPS delivery
fixture) through `10.0.2.2`. To run host-only checks with different ports,
set `QA_HTTP_PORT` and `QA_HTTPS_PORT`.

All published ports bind to loopback. SMTP is internal to the Compose
network, delivery is captured by Mailpit, and keys are generated for each
run. Fake FCM and debug wake remain separate fixtures; this stack uses no
live provider account or token. Phase 13 proves the host stack and account
journey. Paired emulator automation follows in Phase 14.
