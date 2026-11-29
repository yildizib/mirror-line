# MirrorLine Server

Kotlin/Spring Boot service for server-mediated MirrorLine account, device, and
pairing workflows. It exposes health probes, opaque-session account APIs,
device enrollment/revocation, and authenticated server-mediated pairing. Relay
mailbox delivery remains a separate capability.

## Terms provisioning

`GET /v1/legal/terms?locale=en` (or `tr`) is public. It returns JSON with
`version` (positive integer), `locale`, `title`, and `body`; the latter two are nonblank plain text, not
HTML or executable markup. Clients must render them as text. A missing or
unsupported locale returns 400 `TERMS_LOCALE_UNSUPPORTED`; no published version
or no translation for the published version returns 404 `TERMS_NOT_AVAILABLE`.
There is no language or older-version fallback.

Flyway seeds initial general-purpose English and Turkish terms as version 1
on an empty terms database. Review and replace this starting text as needed
before production use. An authorized database operator can publish revised
English and Turkish titles and plain-text paragraph bodies in PostgreSQL. Use
parameterized statements or psql variables and a privileged, secure deployment
channel; do not commit credentials to the repository. In a single
transaction, insert a new unique positive integer `version` into `legal_terms_versions` with
`published = false`, insert one row per locale into `legal_terms_translations`
with that version, verify both texts, set the previously published row to
`false`, then set the new row to `true` and commit. The partial unique index
prevents multiple published versions; transaction rollback preserves the
previous publication on failure. Treat published version text as immutable;
to correct it, publish a new version. Verify both public GET responses after
deployment.

## Local checks

```bash
./gradlew clean build --no-build-cache
docker build --tag mirrorline-server:local .
test "$(docker image inspect mirrorline-server:local --format '{{.Config.User}}')" = "mirrorline"
docker run --rm --entrypoint /bin/sh mirrorline-server:local \
  -c 'test "$(id -u)" -ne 0 && test -r /app/app.jar'
```

The Gradle build runs formatting checks, compilation, unit tests, Spring context
tests, and the Testcontainers PostgreSQL/Flyway integration test. The container
checks build both Docker stages and verify that the runtime image can read the
application artifact without running as root.

### Local Docker builder

From the repository root (or invoke the script by path from any directory):

```bash
apps/server/scripts/docker-build-local.sh
apps/server/scripts/docker-build-local.sh --refresh
MIRRORLINE_GRADLE_WORKERS=2 \
MIRRORLINE_GRADLE_JVMARGS='-Xmx1g -XX:MaxMetaspaceSize=512m' \
  apps/server/scripts/docker-build-local.sh
# Lower-memory example
MIRRORLINE_GRADLE_WORKERS=1 \
MIRRORLINE_GRADLE_JVMARGS='-Xmx512m -XX:MaxMetaspaceSize=256m' \
MIRRORLINE_BUILDER_MEMORY=1g \
  apps/server/scripts/docker-build-local.sh
```

This optional shortcut builds a dedicated JDK 21 image when its tag is absent,
then reuses that image on subsequent runs. To deliberately replace or update the
default dedicated image after changing its Dockerfile or base image, run from
`apps/server`:

```bash
docker build --pull --tag mirrorline-server-builder:local \
  --file scripts/Dockerfile.builder scripts
```

Use the corresponding dedicated tag if `MIRRORLINE_BUILDER_IMAGE` is overridden.
This does not remove images or touch other workloads. The builder uses the
checked-in Gradle wrapper (currently 9.6.1). The per-UID Docker volume
`mirrorline-server-gradle-local-<uid>` persists wrapper distributions and
dependency caches. `--refresh` passes Gradle's `--refresh-dependencies`: it
revalidates dependencies rather than deleting the cache or necessarily
downloading everything again. Override `MIRRORLINE_GRADLE_VOLUME` and
`MIRRORLINE_BUILDER_IMAGE` to isolate runs. The volume persists until explicitly
removed; do not use Docker's global prune commands.

The container runs as the invoking UID/GID, and initializes only the dedicated
volume's root ownership. Existing checkout outputs must be writable by that
user; Docker Desktop and rootless/user-namespace mappings can affect ownership.
The worker limit defaults to 2. JVM arguments configure Gradle's JVM, not a
container-wide memory limit; Kotlin and other processes can use additional
memory. Optionally set `MIRRORLINE_BUILDER_MEMORY` to a Docker memory limit;
the script sets both the memory and memory-plus-swap limits to that value.
A limit that is too small can fail the build rather than consume the host's
remaining memory. Kotlin compilation runs in the Gradle process instead of a separate
Kotlin daemon. The script verifies the actual `bootJar` archive's Spring Boot launcher
and application entry point, then prints its exact repository-relative path.
Outputs remain under the ignored `build/` directory.

This produces a bootable JAR, not a runtime image, and does not run the full
test suite. It does not replace the independent production Dockerfile, CI, or
the full local checks above.

The application expects PostgreSQL. Production also requires
`MIRRORLINE_PUBLIC_DOMAIN`, Application Default Credentials for Firebase, and
`MIRRORLINE_PAIRING_CODE_HMAC_KEY`: the unpadded base64url encoding of at least
32 cryptographically random bytes. This HMAC key is validated at startup and
must be supplied only through environment/secret management, never source or
logs.
