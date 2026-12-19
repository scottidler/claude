#!/bin/bash
# emdash-lint-test.sh: fixture matrix for bin/emdash-lint. Copies the script into a
# scratch git repo and asserts exit codes.
set -u
SRC="$(cd "$(dirname "$0")" && pwd)/emdash-lint"
ROOT=$(mktemp -d "${TMPDIR:-/tmp}/emdash-lint-test.XXXXXX")
trap 'rm -rf "$ROOT"  # regenerable' EXIT
pass=0; fail=0
DASH=$'\u2014'

# Read EXEMPT from the script itself so the test never drifts from it.
mapfile -t EXEMPT < <(sed -n '/^EXEMPT=(/,/^)/p' "$SRC" | sed -n 's/^ *"\([^"]*\)".*/\1/p')

new_repo() {  # new_repo <name>: scratch repo with the script and every EXEMPT dir tracked
  local d="$ROOT/$1"
  mkdir -p "$d/bin"
  cp "$SRC" "$d/bin/emdash-lint"
  git -C "$d" init -q
  git -C "$d" config user.email t@t; git -C "$d" config user.name t
  local e
  for e in "${EXEMPT[@]}"; do
    mkdir -p "$d/$e"; printf -- '---\nname: x\n---\n' > "$d/$e/SKILL.md"
  done
  printf 'clean\n' > "$d/README.md"
  git -C "$d" add -A
  git -C "$d" commit -qm init
  printf '%s' "$d"
}

expect() {  # expect <label> <want-rc> <dir> [env...]
  local label="$1" want="$2" dir="$3"; shift 3
  local out rc
  out=$(cd "$dir" && env "$@" bash "$ROOT/script/emdash-lint" 2>&1); rc=$?
  if [ "$rc" -eq "$want" ]; then
    pass=$((pass+1)); printf 'PASS  %s\n' "$label"
  else
    fail=$((fail+1)); printf 'FAIL  %s (rc=%s want %s)\n%s\n' "$label" "$rc" "$want" "$(printf '%s\n' "$out" | head -10 | sed 's/^/      /')"
  fi
}
mkdir -p "$ROOT/script"; cp "$SRC" "$ROOT/script/emdash-lint"

[ "${#EXEMPT[@]}" -ge 1 ] || { echo "FAIL  could not read EXEMPT from $SRC"; exit 1; }

R=$(new_repo clean)
expect "clean tree -> 0" 0 "$R" X=1

R=$(new_repo added)
printf 'a %s b\n' "$DASH" > "$R/new.md"; git -C "$R" add new.md
expect "em dash in a newly added, never listed file -> 1" 1 "$R" X=1

R=$(new_repo unstaged)
printf 'a %s b\n' "$DASH" >> "$R/README.md"
expect "em dash in an unstaged edit of a tracked file -> 1" 1 "$R" X=1

R=$(new_repo exempt)
printf 'a %s b\n' "$DASH" >> "$R/${EXEMPT[0]}/SKILL.md"
git -C "$R" add -A
expect "em dash inside an EXEMPT dir -> 0" 0 "$R" X=1

R=$(new_repo escaped)
printf "rg '\\\\x{2014}' .\n" > "$R/lint.sh"; git -C "$R" add lint.sh
expect "escaped x{2014} in a script -> 0" 0 "$R" X=1

R=$(new_repo stale)
git -C "$R" rm -q --cached "${EXEMPT[1]}/SKILL.md"
expect "EXEMPT dir removed from the index -> 2" 2 "$R" X=1

R=$(new_repo untracked)
printf 'a %s b\n' "$DASH" > "$R/scratch.txt"
expect "em dash in an untracked file -> 0" 0 "$R" X=1

R=$(new_repo locale)
printf 'a %s b\n' "$DASH" >> "$R/README.md"
expect "LC_ALL=C with a dash present -> 1" 1 "$R" LC_ALL=C

mkdir -p "$ROOT/norepo"
expect "run outside any repo -> 2" 2 "$ROOT/norepo" GIT_CEILING_DIRECTORIES="$ROOT"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
