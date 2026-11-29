# Production configuration

### Verified app links

On the HTTPS account-link origin, set `MIRRORLINE_ANDROID_SHA256_FINGERPRINTS`
to a comma-separated list of colon-separated SHA-256 fingerprints for the
actual distributed Android signing certificates (including Play App Signing
where applicable). Set `MIRRORLINE_APPLE_APP_IDS` to comma-separated Apple
application identifiers, each in `TEAMID.bundle-id` form. The existing bundle
IDs are `com.example.testApp` (iOS) and `io.github.yildizib.mirrorline` (macOS);
the iOS identifier is a placeholder and requires a real, provisioned app identity.
Only configure IDs and certificates that belong to your deployment.

Empty values disable the corresponding `/.well-known/assetlinks.json` or
`/.well-known/apple-app-site-association` document (404). Invalid values fail
server startup. Verify both documents directly over HTTPS without redirects after
deployment. The association metadata limits Apple links and Android 15+ dynamic
rules to `/v1/auth/reset-password` and `/v1/auth/verify-email`; older Android
versions also depend on the app's manifest path restrictions. Native app
entitlements, signing, and domain verification must independently be configured.

Copy `.env.example` to `.env`, restrict it to the deployment operator
(`chmod 600 .env`), and supply deployment-specific values. Never commit `.env`,
service-account JSON, passwords, or generated keys. Compose interpolates `.env`;
it does not automatically pass every variable to containers.

* `MIRRORLINE_DOMAIN`: public DNS hostname pointing to this host. Open TCP 80
  and TCP/UDP 443 for Caddy and certificate issuance. Caddy provisions and
  renews TLS certificates; keep its `/data` and `/config` volumes persistent.
* `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`: database identity and a
  unique strong password. Compose explicitly supplies the JDBC settings to the
  server. Production startup rejects missing JDBC URL, username, or password;
  development retains its local defaults.
* `MIRRORLINE_PAIRING_CODE_HMAC_KEY`: unpadded base64url of at least 32 random
  bytes, independent for each environment. Store it durably: changing it can
  invalidate existing pairing codes and cursors. Generate it using a trusted
  local cryptographic random generator; never paste production values in logs.
* `FIREBASE_SERVICE_ACCOUNT_FILE`: path to a locally protected Firebase service
  account JSON file, mounted read-only as a Compose secret. Production Firebase
  initialization requires valid application default credentials and fails at
  startup if they cannot be loaded; successful initialization does not prove
  future push delivery. Restrict access to the host file and Docker daemon.
  Compose file-backed secrets are bind mounts, not a secret manager: the
  server's non-root runtime UID must be able to read the host file. Keep it in
  an operator-controlled directory, inaccessible to other host users. On Linux,
  one option is a directory owned by the deployment operator and a dedicated
  group matching the server container's runtime GID, with mode `0710`, and a
  file owned by that operator and group with mode `0640`. Determine the image's
  UID/GID with `docker run --rm --entrypoint id IMAGE` and verify actual access
  as that UID after mounting; UID mapping, rootless Docker, SELinux and Docker
  Desktop can change the required host permissions. Do not make a real
  credential world-readable to work around a failed mount.
* SMTP is optional at startup. To enable it, copy `.env.smtp.example` to
  `.env.smtp`, restrict its permissions, and configure the host, port, username,
  password, authentication, and STARTTLS according to your mail provider.
  The optional `env_file` requires Docker Compose 2.24 or later.
  Without a mail sender, account actions requiring email return unavailable;
  delivery can also fail after startup. Do not send SMTP credentials without
  transport protection.
  Verification emails link to `https://<MIRRORLINE_DOMAIN>/v1/auth/verify-email`.
  The browser asks for explicit confirmation before consuming the one-use code.

Compose passes database, HMAC, and SMTP values in container environment variables:
Docker administrators and inspection tools can read them. Protect host access,
the Docker socket, and deployment environment; Compose file-backed secrets are
not an encrypted secret store. Do not print rendered Compose configuration in
shared logs. Rotate exposed credentials through the relevant providers.

Only `/v1` and its descendants and the explicit health, liveness and readiness
paths are proxied publicly. Other paths, including metrics, return 404 at Caddy.
Do not publish the server or PostgreSQL ports on the host. Container health
checks still use port 8080 directly. The server uses a read-only root filesystem
with writable `/tmp`; Caddy uses persistent `/data` and `/config` and writable
`/tmp`. PostgreSQL retains its persistent data volume and image-required
runtime permissions. Test these assumptions on the target Docker host before
deployment.

Each service uses Docker's `json-file` logging driver with rotation limited to
three 10 MB files per container. Caddy access logging is not enabled. Rotation
limits local disk usage, not access to logs or retention in external systems.

## Isolated smoke test

After building and verifying the runtime image, run
`infra/vps/tests/production-smoke.sh IMAGE_TAG`. The test requires Docker
Compose 2.24.4+, OpenSSL, Python 3, and a JDK with `javac`. It generates a
throwaway RSA key and synthetic Firebase JSON, uses its own random Compose
project and volumes, and removes only those resources on exit. It does not
publish ports or use production credentials, domains, or SMTP settings. It
checks production startup, secret/artifact readability by the non-root user,
private metrics, readiness/liveness through a QA database stop and restart,
and HTTPS through Caddy using its generated local CA. Both QA networks are
internal, so no live FCM or SMTP delivery is possible. A synthetic credential
file is made world-readable only within the ignored, access-restricted QA scratch directory so the
container UID can read the bind mount; this is not a production permission
recommendation. Abrupt termination may require manual cleanup of the printed QA
project and its scratch directory.
