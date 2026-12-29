# Fake FCM (test-only)

A stand-in for the FCM HTTP v1 send endpoint, used only by the local QA stack (`tools/qa/run-local-stack`). It is never a production endpoint: it holds no credential and talks to no Google address.

## Contract for the server slice (P2)

- **Send address** on the Compose network: `POST http://fake-fcm:8080/v1/projects/{project}/messages:send`.
- **Bearer:** any non-empty `Authorization: Bearer <token>` is accepted, with token characters `A-Za-z0-9._~+/=-`. The fake checks presence and format only and validates no credential.
- **P2 must enforce** the `demo-*` project rule and the host allow-list itself. The fake does not. Fake mode must refuse any host other than `fake-fcm` or loopback.
- **Control API:** port `8081`, test-only. P2 must never call it. Host ports are loopback-only and random.
- **Records:** `GET /_requests` on port 8081 holds a 12-hex SHA-256 prefix of the token, never the token, the bearer or the body. Paths are recorded as the template `/v1/projects/{project}/messages:send` or `other`. Methods outside GET, POST, PUT, DELETE and HEAD are recorded as `other`. Extra key names are recorded only when they are known FCM fields; any other key is recorded as `unknown#<hash>`. At most eight names are listed, plus a count.
- **Body to compare against:** `wake-request.json`. The only accepted shape is `{"message":{"token":T,"data":{"wake":"1"}}}`, with `T` matching `[A-Za-z0-9_:-]{1,4096}`. Any other key returns 400.
- **Replies:** 200 `{"name":...}`; 404 with an `FcmError` detail `UNREGISTERED`; 429 with `Retry-After: 1`; 503 `UNAVAILABLE`; a timeout after 5 s, against the sender's 3 s limit.
- **Logs:** the container logs only sequence, verdict and status. The check script fails if they contain a token or the bearer.

Source: `FakeFcm.java`. The accepted size exception is recorded in `docs/quality-profile.md`.
