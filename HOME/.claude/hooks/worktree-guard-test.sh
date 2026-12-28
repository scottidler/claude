#!/bin/bash
# worktree-guard-test.sh: fixture matrix for worktree-guard.sh.
set -u
export LC_ALL=C

HOOKS="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
HOOK="$HOOKS/worktree-guard.sh"
. "$HOOKS/shapes.sh" || exit 1
pass=0
fail=0
SQ=\'

run() { # run <expect deny|allow> <command>
  local expect="$1" cmd="$2" out decision
  out=$(jq -n --arg c "$cmd" '{tool_name:"Bash",tool_input:{command:$c}}' | bash "$HOOK")
  decision=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // "allow"')
  if [ "$decision" != "$expect" ]; then
    fail=$((fail + 1))
    printf 'FAIL  [want %s got %s] %s\n' "$expect" "$decision" "$cmd"
    return
  fi
  pass=$((pass + 1))
  printf 'PASS  [%s] %s\n' "$expect" "$cmd"
}

echo "=== a branch worktree made by hand is denied ==="
run deny 'git worktree add ../w'
run deny 'git worktree add ../w existing-branch'
run deny 'git worktree add -b flat-slug ../w origin/main'
run deny 'git -C /some/repo worktree add -q -b flat-slug ../w'
run deny 'git -c core.hooksPath=/dev/null worktree add ../w'
run deny '/usr/bin/git worktree add ../w'
run deny 'cd /some/repo && git worktree add ../w 2>&1'
run deny 'for r in a b; do git -C ~/repos/$r worktree add ~/repos/$r-x; done'

echo "=== every shape bash offers ==="
while IFS= read -r w; do run deny "$w"; done < <(wrap_shapes 'git worktree add ../w')

echo "=== a detached checkout is allowed ==="
run allow 'git worktree add --detach /tmp/w origin/main'
run allow 'git worktree add -d /tmp/w'
run allow 'git -C /some/repo worktree add --detach "$W" origin/main'

echo "=== other worktree verbs, and wt itself ==="
run allow 'git worktree list'
run allow 'git worktree remove ../w'
run allow 'git worktree prune'
run allow 'wt switch --create flat-slug --no-cd'

echo "=== the same words outside git's argument position ==="
run allow 'echo "git worktree add ../w"'
run allow "grep -rn ${SQ}git worktree add${SQ} ."
run allow 'git commit -m "stop using git worktree add"'
run allow 'git log --grep "worktree add"'
run allow '# git worktree add ../w'
run allow "$(printf 'cat > notes.md <<EOF\ngit worktree add ../w\nEOF')"

echo
echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
