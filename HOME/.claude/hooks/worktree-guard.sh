#!/bin/bash
# worktree-guard.sh: PreToolUse(Bash) guard: a worktree is made with worktrunk
# (`wt switch`), never `git worktree add`.
#
# `wt` puts every worktree where ~/.config/worktrunk/config.toml says. A plain
# `git worktree add` ignores that file, so each session picked its own place:
# sibling directories, scratchpads, /tmp (routed/git.md "Worktrees").
#
# The one exception is a detached checkout (`--detach` | `-d`): a throwaway copy
# of an existing commit, which has no branch for `wt` to manage.
#
# Parsing is lib.sh's. The verb is read by argument ROLE off `args`, so a quoted
# commit message that mentions `git worktree add` is one argument and passes.
#
# Emits a PreToolUse "deny" decision (with a reason Claude sees), or {}.
. "$(dirname "$0")/lib.sh" 2>/dev/null || { echo '{}'; exit 0; }

input=$(cat)
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')
[ -z "$cmd" ] && { echo '{}'; exit 0; }

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

# Succeeds when the statement is a `git ... worktree add` that makes a branch
# checkout. git's global options sit between `git` and `worktree`, and these
# four take their value as a separate token.
adds_branch_worktree() { # adds_branch_worktree <masked statement>
  printf '%s' "$1" | args | awk '
    { t[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) if (t[i] == "git" || t[i] ~ /\/git$/) break
      for (i++; i <= NR; i++) {
        if (t[i] == "-C" || t[i] == "-c" || t[i] == "--git-dir" || t[i] == "--work-tree") { i++; continue }
        if (t[i] !~ /^-/) break
      }
      if (t[i] != "worktree" || t[i + 1] != "add") exit 1
      for (j = i + 2; j <= NR && t[j] != "--"; j++)
        if (t[j] == "--detach" || t[j] == "-d") exit 1
      exit 0
    }'
}

while IFS= read -r -d '' stmt; do
  masked=$(printf '%s' "$stmt" | mask_comment)
  printf '%s' "$masked" | cmdword_is git || continue
  adds_branch_worktree "$masked" || continue
  deny "Blocked: \`git worktree add\`. Make worktrees with worktrunk, which puts them in <repo>/.wt/<branch>. New branch: \`wt -C <repo> switch --create <branch> --base origin/main --no-cd\`. Existing branch: \`wt -C <repo> switch <branch> --no-cd\`. For a throwaway checkout of a commit, \`git worktree add --detach <dir> <commit>\` is allowed (routed/git.md)."
done < <(printf '%s' "$cmd" | stmts)

echo '{}'
exit 0
