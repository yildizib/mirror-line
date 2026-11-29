# Backup and recovery

## Scope and preparation

This is a logical, single-database snapshot, not continuous archiving or
point-in-time recovery. Writes after the snapshot are lost. Initial operating
targets: daily backups, recovery point up to 24 hours plus detection delay,
and recovery within 4 hours; these are objectives, not guarantees. Measure and
adjust after drills. `pg_dump` is consistent at its snapshot, even with live
writes. Roles, cluster configuration, other databases, Caddy state, host
configuration and secrets are **not** included.

Use PostgreSQL client tools at least as new as the server major version
(currently 18), `age`, and Bash on a trusted operator environment. The
database is on the Compose internal data network and is not published on the
host: provide a secure, temporary connection from an authorized operator
environment to that network, without publishing PostgreSQL to the Internet.
Do not reuse the production network for recovery. Use a restricted `.pgpass`
(mode 0600), TLS where crossing hosts, and the documented libpq `PGHOST`,
`PGPORT`, `PGUSER`, `PGDATABASE`, and optionally `PGPASSFILE` settings.
Never put passwords in command arguments, logs or committed files.

Generate an age identity in a secure, offline operator environment with
`age-keygen -o identity.txt`; store multiple protected recovery copies in an
independent secret vault/offline custody, **not** on the VPS or with the
backups. Record authorized custodians and test access. Put only its public
recipient (from `age-keygen -y identity.txt`) in a recipients file, one
recipient per line, accessible to the backup operator. Protect backups as
sensitive data even though encrypted. Losing all identities makes backups
unrecoverable. For rotation, add a new recipient, create and test new backups,
retain old identities until every backup encrypted for them expires.

## Create and retain

Run from repository root in the authorized environment. Paths below are
operator-supplied placeholders, not repository files:

```sh
export PGHOST='AUTHORIZED_DATABASE_ENDPOINT' PGPORT=5432
export PGUSER='AUTHORIZED_BACKUP_USER' PGDATABASE='mirrorline'
export PGPASSFILE='ABSOLUTE_PATH_TO_PRIVATE_PGPASS'
bash infra/vps/scripts/backup.sh RECIPIENTS_FILE BACKUP_DIRECTORY/backup-UTC-TIMESTAMP.dump.age
```

Use a unique UTC timestamp on each run. The database role must read all
application tables, sequences and schema objects. The script streams directly
into age, fails on dump/encryption errors and atomically publishes without
overwriting. A successful dump is not proof of recoverability.

Copy the encrypted file to an independently administered off-host location
using an authenticated, encrypted transport; confirm the remote size and
SHA-256 against the local file and monitor copy failures and backup age.
Store hashes separately from the backup where possible. Hashes detect transfer
errors, not malicious replacement; age authenticates ciphertext, but public
recipients alone do not authenticate the sender. Restrict write/delete access
and use immutable/versioned storage. Never copy the identity with the archive.
Keep 7 daily, 4 weekly, and 12 monthly verified off-host copies; after
verified transfer retain at most 7 daily local copies. Apply retention at the
storage layer, not in these scripts. Do not delete the last known recoverable
copy or its identity. Alert when backup or off-host verification fails or no
successful copy exists within 26 hours.

## Restore drill and host loss

At least monthly, and after major upgrades or key rotation, restore to a fresh,
isolated PostgreSQL instance with compatible server/client versions. Use only
synthetic data for routine drills. Block application clients, FCM, SMTP and
outbound Internet access; use a separate network, volumes and credentials.
Confirm the selected endpoint and identity independently before running:

```sh
export PGHOST='ISOLATED_RECOVERY_ENDPOINT' PGPORT=5432
export PGUSER='RECOVERY_ADMIN'
export PGPASSFILE='ABSOLUTE_PATH_TO_RECOVERY_PGPASS'
unset PGDATABASE
bash infra/vps/scripts/restore.sh IDENTITY_FILE BACKUP_FILE.age recovery_drill
```

`age` authenticates the complete archive and `pg_restore --list` checks its
format before `createdb`. The database must not already exist; the script never
drops or overwrites one, even with opt-in. A failed restore can leave a partial
new database; investigate and remove it only after independently confirming
its identity and authorization. Restore needs permission to create databases
and objects, including `pgcrypto`. Dumps omit ownership and grants; provision
the application role and least-privilege grants separately. The decrypted
archive temporarily exists in a private directory under `TMPDIR` (default
`/tmp`); use a private encrypted filesystem with sufficient space and secure
swap, and account for crash leftovers. Never use a shared or untrusted temp
directory. A backup from an untrusted source is executable SQL: inspect its
origin and restore only in an isolated environment.

Verify, without exposing production rows or tokens in logs:

```sh
psql -X -v ON_ERROR_STOP=1 -d recovery_drill -c "SELECT version, success FROM flyway_schema_history ORDER BY installed_rank;"
psql -X -v ON_ERROR_STOP=1 -d recovery_drill -c "SELECT count(*) AS users FROM users; SELECT count(*) AS devices FROM devices; SELECT count(*) AS sessions FROM sessions;"
psql -X -v ON_ERROR_STOP=1 -d recovery_drill -c "SELECT to_regclass('public.users'), to_regclass('public.devices'), to_regclass('public.sessions');"
```

Compare migration versions/success, schema constraints and representative
counts to independently recorded snapshot expectations, allowing for normal
live-write timing differences; for synthetic drills verify known fixture IDs
and relationships as well. Check application compatibility and a controlled
read/write smoke test with external integrations disabled. Record archive
timestamp, restore duration, checks, discrepancies, and operator. Do not call
a successful command alone a successful drill.

For total host loss, retrieve an off-host copy, separately retrieve its key,
and rebuild a fresh isolated host, database, configuration and secrets from
independent custody. Validate as above before a separately approved cutover:
quiesce writers, assess data loss since the snapshot, provision the real
application credentials and configuration, test integrations deliberately,
then update routing. Preserve the old evidence and report the recovery point.
This process cannot recover changes newer than the backup or recover missing
secrets from the dump.

## Synthetic Docker exercise

Coordinate a quiet window with the shared Docker host's operator before
running. From the repository root, provide an already-built and verified
MirrorLine runtime image from the desired revision:

```sh
RECOVERY_SERVER_IMAGE=mirrorline-server:qa \
  bash infra/vps/scripts/test-recovery-docker.sh
```

The exercise builds a temporary PostgreSQL 18 client image (requires registry
and Alpine package access), creates a uniquely named internal network and
starts synthetic source PostgreSQL, the supplied server image in its non-prod
profile to apply Flyway migrations, and a client. It then removes the server
and source database before starting a fresh target. It verifies migrations,
fixture relationships, a foreign key and application readiness on the restored
database, along with wrong-key, truncated archive and existing-target failures.
Archive and disposable identity are in
separate client tmpfs mounts; the off-host copy is simulated, not an actual
off-host storage or custody test. No host ports, production credentials or
production data are used.

The test consumes Docker VM memory and disk, may pull base images, and uses
your current Docker context: verify that context and available capacity first.
It removes only resources it created by their unique names, including anonymous
database volumes and the temporary client image; it never prunes. Interrupted
or forcibly killed runs may leave resources named `mirrorline-recovery-qa-*`;
inspect and remove only the specific orphaned resources after confirming they
belong to the drill. Run `bash infra/vps/scripts/test-backup-restore.sh` for
lightweight mock coverage without Docker.
