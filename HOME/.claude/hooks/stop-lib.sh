#!/bin/bash
# stop-lib.sh: shared plumbing for the bash Stop / SubagentStop guards.
#
# Sourced, never run:
#   . "$(dirname "$0")/stop-lib.sh" 2>/dev/null || { echo '{}'; exit 0; }
#
# The block contract: exit 2 with the reason on stderr, not {"decision":"block"}.
# settings.json runs each guard's Stop entry with asyncRewake, which wakes the
# model on exit 2 only, and its rewakeSummary replaces the harness's "Stop hook
# reported a problem" label. SubagentStop entries stay synchronous, or the
# subagent would finish before the block landed. hindsight-guard.py follows the
# same contract without sourcing this.

stop_allow() { echo '{}'; exit 0; }
stop_block() { printf '%s\n' "$1" >&2; exit 2; }

# stop_cli "$0" "${1:-}": --help prints the guard's leading comment block,
# --self-test runs <guard>-test.sh beside it.
stop_cli() {
  case "$2" in
    -h|--help) awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "$1"; exit 0 ;;
    --self-test) exec bash "$(cd "$(dirname "$1")" && pwd)/$(basename "$1" .sh)-test.sh" ;;
  esac
}
