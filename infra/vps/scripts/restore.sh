#!/usr/bin/env bash
set -euo pipefail
umask 077

if [[ $# != 3 ]]; then
  echo "Usage: $0 IDENTITY_FILE BACKUP.age NEW_DATABASE" >&2
  exit 2
fi
: "${PGHOST:?Set PGHOST explicitly to the isolated recovery server}"
: "${PGUSER:?Set PGUSER explicitly}"
identity=$1
backup=$2
target=$3
[[ -r $identity && -s $identity && -r $backup && -s $backup ]] || {
  echo "Identity or backup missing/empty" >&2; exit 1;
}
# Restrict database names to avoid option/connection-string interpretation.
[[ $target =~ ^[a-z_][a-z0-9_]{0,62}$ && $target != postgres && $target != template* ]] || {
  echo "Invalid or reserved target database name" >&2; exit 1;
}
[[ ${PGDATABASE:-} != "$target" ]] || { echo "Target matches PGDATABASE" >&2; exit 1; }
tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/mirrorline-restore.XXXXXXXX")
trap 'rm -rf -- "$tmpdir"' EXIT
archive=$tmpdir/archive.dump
# age authenticates the complete ciphertext before it returns successfully.
age --decrypt --identity "$identity" --output "$archive" "$backup"
pg_restore --list "$archive" > /dev/null
# CREATE DATABASE fails if the name exists; never drop, clean, or overwrite it.
createdb --maintenance-db=postgres -- "$target"
echo "Created $target; a failed restore leaves it in place for inspection." >&2
pg_restore --exit-on-error --no-owner --no-acl --dbname="$target" "$archive"
echo "Restore completed into $target; verify before any cutover."
