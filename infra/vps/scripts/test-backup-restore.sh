#!/usr/bin/env bash
# Fast, synthetic command-mock tests. No database, Docker, or network access.
set -euo pipefail
root=$(cd "$(dirname "$0")/../../.." && pwd)
work=$(mktemp -d "$root/infra/vps/scripts/.test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin" "$work/tmp"
export LOG="$work/log" TMPDIR="$work/tmp"
export PGHOST=isolated-test PGUSER=test_user PGDATABASE=source_test
export PATH="$work/bin:$PATH"
: > "$LOG"
cat > "$work/bin/mock" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
name=${0##*/}
printf '%s\n' "$name $*" >> "$LOG"
case $name in
  pg_dump)
    [[ ${FAIL_DUMP:-0} != 1 ]] || exit 1
    printf synthetic-archive
    ;;
  age)
    if [[ $1 == --encrypt ]]; then
      printf authenticated:
      cat
    else
      [[ ${FAIL_AUTH:-0} != 1 ]] || exit 1
      [[ $4 == --output && $5 == "$TMPDIR"/mirrorline-restore.*/archive.dump ]]
      printf synthetic-archive > "$5"
    fi
    ;;
  pg_restore)
    [[ ${FAIL_LIST:-0} != 1 || $1 != --list ]] || exit 1
    ;;
  createdb)
    [[ ${EXISTS:-0} != 1 ]] || exit 1
    ;;
esac
EOF
chmod +x "$work/bin/mock"
for cmd in pg_dump age pg_restore createdb; do ln -s mock "$work/bin/$cmd"; done
printf 'synthetic-recipient\n' > "$work/recipients"
printf 'synthetic-identity\n' > "$work/identity"
backup="$root/infra/vps/scripts/backup.sh"
restore="$root/infra/vps/scripts/restore.sh"
bash "$backup" "$work/recipients" "$work/backup.age"
[[ $(cat "$work/backup.age") == authenticated:synthetic-archive ]]
if bash "$backup" "$work/recipients" "$work/backup.age"; then exit 1; fi
if FAIL_DUMP=1 bash "$backup" "$work/recipients" "$work/failed.age"; then exit 1; fi
[[ ! -e $work/failed.age ]]
: > "$LOG"
if FAIL_AUTH=1 bash "$restore" "$work/identity" "$work/backup.age" recovery_test; then exit 1; fi
! grep -q '^createdb ' "$LOG"
: > "$LOG"
if FAIL_LIST=1 bash "$restore" "$work/identity" "$work/backup.age" recovery_test; then exit 1; fi
! grep -q '^createdb ' "$LOG"
: > "$LOG"
if EXISTS=1 bash "$restore" "$work/identity" "$work/backup.age" recovery_test; then exit 1; fi
[[ $(grep -c '^pg_restore ' "$LOG") == 1 ]]
: > "$LOG"
if bash "$restore" "$work/identity" "$work/backup.age" source_test; then exit 1; fi
[[ ! -s $LOG ]]
bash "$restore" "$work/identity" "$work/backup.age" recovery_test
[[ $(grep -c '^pg_restore ' "$LOG") == 2 ]]
[[ -z $(find "$TMPDIR" -mindepth 1 -print -quit) ]]
echo "Mock backup/restore tests passed"
