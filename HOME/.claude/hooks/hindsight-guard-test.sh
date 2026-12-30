#!/bin/bash
# hindsight-guard-test.sh: regression matrix for hindsight-guard.py. Feeds
# synthetic Stop payloads plus a transcript and asserts block or allow. Exits
# non-zero on any failure. Run directly, or via: hindsight-guard.py --self-test
set -u
HOOK="$(cd "$(dirname "$0")" && pwd)/hindsight-guard.py"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT   # regenerable: scratch transcripts
pass=0
fail=0

human='{"type":"user","origin":{"kind":"human"},"message":{"role":"user","content":"status?"}}'
notice='{"type":"user","origin":{"kind":"task-notification"},"message":{"role":"user","content":"<task-notification>"}}'
result='{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"a","content":"x"}]}}'
tool() { printf '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"a","name":"%s","input":{}}]}}' "$1"; }
recall=$(tool mcp__hindsight-work__recall)
search=$(tool ToolSearch)

printf '%s\n' "$human" "$search" "$result" >"$TMP/none"
printf '%s\n' "$human" "$recall" "$result" >"$TMP/recalled"
printf '%s\n' "$human" "$recall" "$result" "$human" "$search" "$result" >"$TMP/last-turn"
printf '%s\n' "$human" "$recall" "$result" "$notice" >"$TMP/notified"

# expect <block|allow> <label> <transcript> <final text> [stop_hook_active]
expect() {
  local want="$1" label="$2" transcript="$3" text="$4" active="${5:-false}" out got rc
  out=$(jq -nc --arg t "$text" --arg p "$TMP/$transcript" --argjson a "$active" \
    '{last_assistant_message:$t,transcript_path:$p,stop_hook_active:$a}' | python3 "$HOOK" 2>/dev/null) && rc=0 || rc=$?
  case "$rc" in 0) got=allow ;; 2) got=block ;; *) got="exit-$rc" ;; esac
  if [ "$got" = "$want" ]; then pass=$((pass + 1)); else
    fail=$((fail + 1)); echo "FAIL [$label]: want $want, got $got"; fi
}

# The two 2026-12-29 misses.
expect block "goal evidence not found" none '- Not found: live SLOs, monthly toil report, maturity baselines.'
expect block "bold label" none '- **Not found:** a scored shortlist.'
expect block "aws hand-off" none 'Run this, then tell me when it'"'"'s done:

`! aws-vault exec tatari-ro -- aws sts get-caller-identity`'

expect block "could not find" none "I couldn't find a decision on Mintlify."
expect block "found no" none 'I found no usage reporting in the code.'
expect block "no evidence" none 'There is no evidence of a monthly readout.'
expect block "do not know" none "I don't know the ArgoCD server address."

# A recall in this turn clears it; one in an earlier turn does not.
expect allow "recalled this turn" recalled 'Not found: live SLOs.'
expect block "recalled last turn" last-turn 'Not found: live SLOs.'
expect allow "notification is not a new turn" notified 'Not found: live SLOs.'

# Ordinary text.
expect allow "plain status" none 'All 24 tests pass.'
expect allow "http 404 prose" none 'The endpoint returns 404 not found for a deleted post.'
expect allow "claim inside a fence" none $'Output:\n```\nI found no match\n```\nThe grep is correct.'
expect allow "quoted line" none '> I don'"'"'t know who owns this'
expect allow "inline code without bang" none 'I ran `git status` and it is clean.'
expect allow "negated glob" none 'The filter lists `!.otto.yml` last.'
expect allow "clean review verdict" none 'Safe to approve: I found no plugin defect and no blocker.'
expect allow "cited in double quotes" none 'The hook blocked "I couldn'"'"'t find the launch date" and Claude recalled.'
expect block "claim beside a quote" none 'I found no page titled "Launch plan".'
expect allow "names the hook" none 'hindsight-guard blocks "I found no" replies.'

# Fail open.
expect allow "stop_hook_active" none 'Not found: live SLOs.' true
expect allow "missing transcript" absent 'Not found: live SLOs.'
expect allow "empty text" none ''

echo "hindsight-guard-test: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
