#!/usr/bin/env bash
set -euo pipefail
umask 077

if [[ $# != 2 ]]; then
  echo "Usage: $0 RECIPIENTS_FILE OUTPUT.age" >&2
  exit 2
fi
: "${PGHOST:?Set PGHOST explicitly}"
: "${PGUSER:?Set PGUSER explicitly}"
: "${PGDATABASE:?Set PGDATABASE explicitly}"
recipients=$1
output=$2
[[ -r $recipients && -s $recipients ]] || { echo "Recipients file is missing or empty" >&2; exit 1; }
[[ ! -e $output && ! -L $output ]] || { echo "Output already exists" >&2; exit 1; }
dir=$(dirname -- "$output")
[[ -d $dir ]] || { echo "Output directory does not exist" >&2; exit 1; }
tmp=$(mktemp "$dir/.mirrorline-backup.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
pg_dump --format=custom --no-owner --no-acl --dbname="$PGDATABASE" |
  age --encrypt --recipients-file "$recipients" > "$tmp"
[[ -s $tmp ]] || { echo "Empty encrypted backup" >&2; exit 1; }
# A hard link publishes atomically and refuses to replace an existing file.
ln -- "$tmp" "$output"
echo "Encrypted backup created: $output"
