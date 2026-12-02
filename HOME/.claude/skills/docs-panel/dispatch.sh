#!/usr/bin/env bash
# Usage: dispatch.sh <snapshot.md> <run-dir> <round>
# Runs the three installed doc-audit skills as seats, in parallel:
#   readability  (cohesion script + fresh reader, per the readability skill)
#   vale         (vale CLI, when installed and configured)
#   review-docs  (the skill's Style agent, as shipped; its Content agent checks
#                 tldraw source code and does not apply, so it is not run)
# Each seat writes its output and rc-<seat>-r<N> ("ok", "skipped: <why>", "failed: <why>").
# Exits 0 always: the caller reads the rc files, so a dead seat is never silent.
set -uo pipefail

snap=$(realpath "$1")
run=$(realpath "$2")
round=$3
here="$HOME/.claude/skills/docs-panel"
review_docs_root="${REVIEW_DOCS_ROOT:-$HOME/repos/tldraw/tldraw}"
cohesion="$HOME/.claude/skills/readability/scripts/cohesion_report.py"
reader_model="${DOCS_PANEL_READER_MODEL:-sonnet}"
judge_model="${DOCS_PANEL_JUDGE_MODEL:-opus}"

rc() { printf '%s\n' "$2" > "$run/rc-$1-r$round"; }

headless() {
  local seat=$1 prompt_file=$2 model=$3; shift 3
  local out="$run/$seat-r$round.md" prompt
  prompt=$(sed -e "s|__SNAPSHOT__|$snap|g" -e "s|__REVIEW_DOCS_ROOT__|$review_docs_root|g" "$here/seats/$prompt_file.md")
  if (cd "$run" && timeout 600 claude -p --model "$model" --no-session-persistence \
        --allowedTools Read --add-dir "$run" "$@" -- "$prompt" > "$out" 2> "$run/$seat-r$round.log") \
     && [ -s "$out" ]; then
    rc "$seat" ok
  else
    rc "$seat" "failed: see $run/$seat-r$round.log"
    rm -f "$out"
  fi
}

seat_readability() {
  if python3 -I "$cohesion" "$snap" --json > "$run/readability-script-r$round.json" 2> "$run/readability-script-r$round.log"; then
    rc readability-script ok
  else
    rc readability-script "failed: see $run/readability-script-r$round.log"
  fi
  headless readability-reader readability-reader "$reader_model"
}

seat_vale() {
  local dir; dir=$(dirname "$snap")
  if ! command -v vale >/dev/null 2>&1; then rc vale "skipped: vale not installed"; return; fi
  if ! (cd "$dir" && vale ls-config >/dev/null 2>&1); then rc vale "skipped: no .vale.ini"; return; fi
  if (cd "$dir" && vale --output=JSON "$snap" > "$run/vale-r$round.json" 2> "$run/vale-r$round.log"; [ $? -le 1 ]); then
    rc vale ok
  else
    rc vale "failed: see $run/vale-r$round.log"
  fi
}

seat_review_docs() {
  if [ ! -r "$review_docs_root/VOICE.md" ] || [ ! -r "$review_docs_root/skills/shared/docs-guide.md" ]; then
    rc review-docs "skipped: review-docs guides not found under $review_docs_root"; return
  fi
  headless review-docs review-docs-style "$judge_model" --add-dir "$review_docs_root"
}

seat_readability &
seat_vale &
seat_review_docs &
wait

for f in "$run"/rc-*-r"$round"; do printf '%s: %s\n' "$(basename "$f")" "$(cat "$f")"; done
