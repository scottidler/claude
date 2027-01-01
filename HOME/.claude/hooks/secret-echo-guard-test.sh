#!/bin/bash
# secret-echo-guard-test.sh: fixture matrix for secret-echo-guard.sh.
#
# Each case feeds the hook a PreToolUse payload on stdin and asserts on whether
# a permissionDecision came back. Every fixture is inert text in THIS shell (the
# secret-shaped names are single-quoted or backslash-escaped), so running the
# matrix never expands anything.
#
# The deny cases are the leak vectors; the allow cases are the false positives
# the 2026-09-12 audit and staff review measured live, all three of which are
# forms the shell does not expand.
set -u
export LC_ALL=C

HOOKS="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
HOOK="$HOOKS/secret-echo-guard.sh"
. "$HOOKS/shapes.sh" || exit 1
pass=0
fail=0

run() { # run <expect deny|allow> <command>
  local expect="$1" cmd="$2" out decision
  out=$(jq -n --arg c "$cmd" --arg d "$PWD" \
    '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}' | bash "$HOOK")
  decision=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // "allow"')
  if [ "$decision" = "$expect" ]; then
    pass=$((pass + 1))
    printf 'PASS  [%s] %s\n' "$expect" "$cmd"
  else
    fail=$((fail + 1))
    printf 'FAIL  [want %s got %s] %s\n' "$expect" "$decision" "$cmd"
  fi
}

echo "=== the leak vectors deny ==="
run deny 'echo "$ANTHROPIC_API_KEY"'
run deny 'echo $OPENAI_API_KEY'
run deny 'echo ${GH_TOKEN:-x}'
run deny 'echo ${GH_TOKEN:?unset}'
run deny 'printf "%s\n" "$SLACK_BOT_TOKEN"'
run deny 'printenv AWS_SECRET_ACCESS_KEY'

echo "=== nested statements deny: the -c argument is a statement, not data ==="
run deny "bash -c 'echo \$SOME_TOKEN'"
run deny "sh -c 'echo \"\$GITHUB_PAT\"'"
run deny "zsh -c 'printenv GH_TOKEN'"
run deny 'echo "$(printenv GH_TOKEN)"'

echo "=== unexpanded forms allow: the shell leaks nothing here ==="
run allow "echo '\$SOME_TOKEN'"
run allow "printf '%s\n' '\\\$SOME_TOKEN'"
run allow "echo \\\$SOME_TOKEN"

echo "=== safe presence checks allow ==="
run allow 'echo "${GH_TOKEN:+present}"'
run allow 'echo "${GH_TOKEN+present}"'
run allow 'echo "${#GH_TOKEN}"'
run allow '[ -n "$GH_TOKEN" ] && echo present'
run allow '[ -z "$GH_TOKEN" ] && echo missing'
run allow 'if [ -n "$GH_TOKEN" ]; then echo present; fi'
run allow '[[ -n "$GH_TOKEN" ]] && echo present'

echo "=== the bracket test is only safe in command position ==="
run deny 'echo [ -n "$GH_TOKEN" ]'

echo "=== the _PAT anchor: five names ==="
run allow 'echo "$RIPGREP_CONFIG_PATH"'
run allow 'echo "$MY_PATTERN"'
run allow 'echo "$SOME_PATH"'
run deny 'echo "$GITHUB_PAT"'
run deny 'echo "$GITHUB_PAT_HOME"'

echo "=== prose that names a var is not an expansion ==="
run allow 'rg -n "GH_TOKEN" notes.md'
run allow 'echo hi # echo "$GH_TOKEN"'
run allow "$(printf "cat > notes.md <<%sEOF%s\nnever echo \"\$GH_TOKEN\" in a session\nEOF\n" "'" "'")"
run allow "$(printf 'cat > notes.md <<EOF\nnever echo it\nEOF\nrg -n never notes.md')"

echo "=== a combined short flag is still -c (audit MF3) ==="
# `bash -lc 'x'` runs x exactly as `bash -c 'x'` does, and the guard read only
# the exact token -c, so the body was neither yielded as a statement nor
# neutralized. Measured deny-to-allow against 8ee8f60.
run deny "bash -lc 'echo \$GH_TOKEN'"
run deny "sh -xc 'printenv GH_TOKEN'"
run deny "zsh -lec 'echo \$GITHUB_PAT'"

echo "=== a heredoc body bash EXPANDS is a leak; a quoted one is not (audit MF4) ==="
# The delimiter's quoting is the whole difference: <<EOF substitutes the value
# into the body before cat ever runs, <<'EOF' prints the ten characters.
run deny "$(printf 'cat <<EOF\n$GH_TOKEN\nEOF')"
run deny "$(printf 'cat > notes.md <<EOF\ntoken: ${GITHUB_TOKEN}\nEOF')"
run allow "$(printf "cat <<'EOF'\n\$GH_TOKEN\nEOF")"
run allow "$(printf 'cat <<EOF\nno secret named here\nEOF')"

echo "=== chunk B's hole: a single-quoted verb is still the verb ==="
# mask_squote erased the verb before an unanchored /\becho\b/ ever saw it, so
# 'echo' $GH_TOKEN allowed while "echo" $GH_TOKEN denied. The verb test is
# cmdword_is now, per statement. Asserted directly because shapes.sh:45 says a
# command carrying a single quote cannot ride the quoted wrapper shapes.
run deny "'echo' \$GH_TOKEN"
run deny "'printf' '%s' \$GH_TOKEN"
run deny "'printenv' GH_TOKEN"
run allow "echo '\$GH_TOKEN'"

runread() { # runread <expect deny|allow> <path>
  local expect="$1" path="$2" out decision
  out=$(jq -n --arg p "$path" \
    '{tool_name:"Read",tool_input:{file_path:$p}}' | bash "$HOOK")
  decision=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // "allow"')
  if [ "$decision" = "$expect" ]; then
    pass=$((pass + 1))
    printf 'PASS  [%s] Read %s\n' "$expect" "$path"
  else
    fail=$((fail + 1))
    printf 'FAIL  [want %s got %s] Read %s\n' "$expect" "$decision" "$path"
  fi
}

echo "=== aws secretsmanager: --query is not a safety predicate ==="
# The draft's fixture baked the leak in: --query SecretString SELECTS the
# decrypted value and is exactly what printed an xoxb- token on 06-23 and 06-25.
run deny  'aws secretsmanager get-secret-value --secret-id prod/slack'
run deny  'aws secretsmanager get-secret-value --secret-id prod/slack --query SecretString'
run deny  'aws secretsmanager get-secret-value --secret-id x --query SecretBinary --output text'
run allow 'aws secretsmanager get-secret-value --secret-id prod/slack --query ARN'
run allow 'aws secretsmanager get-secret-value --secret-id x --query Name --output text'
run allow 'aws secretsmanager get-secret-value --secret-id x --query=VersionId'
run deny  'aws secretsmanager get-secret-value --secret-id x --query CreatedDate --query SecretString'
run deny  'aws secretsmanager get-secret-value --secret-id x --query Tags'
run allow 'aws secretsmanager list-secrets'
run allow 'aws secretsmanager describe-secret --secret-id prod/slack'

echo "=== systemctl show-environment prints every value it has ==="
run deny  'systemctl --user show-environment'
run deny  'systemctl show-environment'
run allow 'systemctl --user status borg.service'
run allow 'systemctl --user restart cortex.service'

echo "=== process environments print every value (2026-10-05 GITHUB_PAT_HOME leak) ==="
run deny  'cat /proc/3257333/environ'
run deny  "cat /proc/3257333/environ | tr '\\0' '\\n' | rg -i 'fabric|HOME|PROFILE'"
run deny  'xargs -0 -n1 < /proc/self/environ'
run deny  'strings /proc/1/task/1/environ'
run deny  'tr "\\0" "\\n" < "/proc/$pid/environ"'
run deny  'ps e'
run deny  'ps axe'
run deny  'ps eww -p 123'
run deny  'ps aux e | rg cortex'
run allow 'cat /proc/123/stat'
run allow 'cat /proc/123/wchan'
run allow 'ls -l /proc/123/fd/0'
run allow 'ps -ef'
run allow 'ps aux | rg exe'
run allow 'ps -o pid,etime,args -p 123'
run allow 'ps -eo pid,etime,comm'
run allow 'ps -o etime -p 1'
run allow 'pgrep -af "otto ci"'
run allow 'echo https://apps.example.com'
# parser differentials: quoting, escapes, globs and indirection (security review)
run deny  'ps a"x"e'
run deny  "ps 'axe'"
run deny  "ps \$'axe'"
run deny  'ps ax\e'
run deny  'p=/proc/1; cat $p/environ'
run deny  'cat /proc/1/env*'
run deny  'cat /proc/1/e?viron'
run deny  'cat /proc/1/envir"on"'
run deny  "cat /proc/1/envir''on"
run deny  'cd /proc/1 && cat environ'
run deny  'cat /proc/1/environ/'
run deny  '/usr/bin/ps axe'
run deny  "python3 -c 'print(open(\"/proc/1/environ\").read())'"
run deny  "python3 -c 'import os; print(os.environ)'"
run deny  "python3 -c 'import os; print(os.environ.get(\"GH_TOKEN\"))'"
run allow 'echo "$PATH" | tr : "\\n"'
run allow 'rg -n environment src'
run allow 'ls /proc/1/'
run allow 'cat /proc/1/status'
run allow 'ps -e'
run allow 'ps -E'
run allow 'ps --sort=-etime -e'
run allow 'ps -eo user,pid,etime,args --sort etime'
# a statement spanning lines: the token scan must read every line, not the first
run deny  "$(printf 'cat \\\n  /proc/1/environ')"
run deny  "$(printf 'ps \\\n  axe')"
run deny  "$(printf 'xargs -0 -n1 \\\n  < /proc/self/environ')"

echo "=== an env word or a /proc glob that cannot name environ is not a read ==="
run allow 'ls ~/.config/environment.d/*'
run allow 'for p in /proc/[0-9]*; do readlink $p/cwd; done'
run allow 'ls -l /proc/[0-9]*/cwd'
run allow 'python3 -c "print(env[1:])"'
run allow 'ps -p 1 -o pid; echo "--- agent sockets"'
run allow "rg -n 'environ' plugins"
run allow "rg -n 'secret|os\.environ|getenv' -g '*.py' src"
run deny  'grep -a HOME /proc/1/environ'
run deny  'cd /proc/1 && grep -a HOME environ'
run deny  'cat /proc/1/*'
run deny  'cat /proc/*/env*'
run deny  'cd /proc/1; cat env*'

echo "=== a heredoc is judged by what reads it ==="
hd() { printf "%s <<'E'\n%s\nE%s" "$1" "$2" "${3-}"; }
run allow "$(hd 'cat > notes.md' 'never cat /proc/1/environ, or print(os.environ)')"
run allow "$(hd 'cat >> src/conf.py' 'print(os.environ)')"
run allow "$(hd 'git commit -F -' 'Stop reading /proc/1/environ')"
run allow "$(printf "git commit -m \"\$(cat <<'E'\nStop reading /proc/1/environ\nE\n)\"")"
run allow "$(hd 'python3 -' 'env = {}; print(env["a"], envs[0])')"
run allow "$(hd 'python3 -' 'print(os.environ.get("HOME"), os.environ["PATH"])')"
run allow "$(hd 'python3 -' 'if "GH_TOKEN" in os.environ: print("set")')"
run allow "$(hd 'python3 -' 'subprocess.run(cmd, env=dict(os.environ, A="1"))')"
run deny  "$(hd 'python3 -' 'print(os.environ)')"
run deny  "$(hd 'python3 -' 'for k in os.environ: print(k, os.environ[k])')"
run deny  "$(hd 'python3 -' 'print(dict(os.environ, A="1"))')"
run deny  "$(hd 'python3 -' 'print(os.environ["GH_TOKEN"])')"
run deny  "$(hd 'python3 -' 'print(open("/proc/1/environ").read())')"
run deny  "$(hd 'python3 -' 'glob.glob("/proc/1/env*")')"
run deny  "$(hd 'bash' 'cat /proc/1/environ')"
run deny  "$(hd 'bash' 'cat /proc/1/env*')"
run deny  "$(hd 'ssh host bash -s' 'ps axe')"
run deny  "$(hd 'some-new-tool' 'cat /proc/1/environ')"
run deny  "$(printf "cat <<'E' | bash\ncat /proc/1/environ\nE")"
run deny  "$(printf "python3 -c \"\$(cat <<'E'\nprint(os.environ)\nE\n)\"")"
run deny  "$(printf 'cat <<E\n$(cat /proc/1/environ)\nE')"
run deny  "$(hd 'cat > x.py' 'print(os.environ)' $'\npython3 x.py')"
run deny  "$(hd 'cat > "$S/x.sh"' 'cat /proc/1/env*' $'\nbash "$S/x.sh"')"
run deny  "$(hd 'cat > notes.md' 'text' $'\ncat /proc/1/environ')"


echo "=== readers that cannot project deny against a credential path ==="
run deny 'cat /run/user/1000/borg.env'
run deny 'cat ~/.cache/slack/token.json'
run deny 'cat "${XDG_CACHE_HOME:-$HOME/.cache}/slack/token.json"'
run deny 'head -5 ~/.zsh_history'
run deny 'tail -20 ~/.bash_history'
run deny 'strings ~/.config/marquee/tokens.json'
run deny 'xxd ~/.cache/okta/tokens.json'
run deny 'base64 ~/.config/eratosthenes/digest.env'
run deny "sed -n '1,5p' ~/.cache/okta/tokens.json"
run deny 'python3 -m json.tool ~/.cache/slack/token.json'

echo "=== jq: the WHOLE filter is matched, and has() takes an expression ==="
# The measured traffic against these paths is ~200 auth-debugging statements
# against 4 leaks, so the safe shapes have to keep working.
run allow 'jq .expires_at ~/.cache/slack/token.json'
run allow 'jq -r .expires_at ~/.cache/okta/tokens.json'
run allow "jq 'has(\"access_token\")' ~/.cache/slack/token.json"
run allow 'jq keys ~/.cache/slack/token.json'
run allow 'jq length ~/.config/marquee/tokens.json'
run allow "jq --arg k x 'has(\"refresh_token\")' ~/.cache/slack/token.json"
run deny  'jq .access_token ~/.cache/slack/token.json'
run deny  'jq . ~/.cache/slack/token.json'
run deny  "jq -r '.[]' ~/.cache/slack/token.json"
run deny  'jq to_entries ~/.cache/okta/tokens.json'
# Round 4's reproduction: the outer filter returns a boolean and the ARGUMENT
# prints the selected value to stderr.
run deny  "jq 'has(.access_token | debug)' ~/.cache/slack/token.json"
run deny  "jq 'has(\"access_token\") | debug' ~/.cache/slack/token.json"

echo "=== grep prints the matching LINE; a count and an exit code do not ==="
run deny  'grep access_token ~/.cache/slack/token.json'
run deny  'rg xoxp ~/.zsh_history'
run allow 'grep -c access_token ~/.cache/slack/token.json'
run allow 'grep -q access_token ~/.cache/slack/token.json'
run allow 'rg -q xoxp ~/.zsh_history'

echo "=== metadata and mutation carry no value ==="
run allow 'stat -c %a ~/.cache/slack/token.json'
run allow 'ls -l ~/.config/marquee/tokens.json'
run allow 'test -f ~/.cache/okta/tokens.json'
run allow 'wc -c ~/.cache/slack/token.json'
run allow 'rm -f ~/.cache/okta/tokens.json'
run allow 'chmod 600 ~/.cache/slack/token.json'

echo "=== a path that is not a credential artifact is not this rule's business ==="
run allow 'cat ~/notes.md'
run allow 'cat ~/repos/scottidler/claude/README.md'
run allow 'jq . ~/repos/scottidler/claude/HOME/.claude/settings.json'
run allow 'grep -n hook ~/repos/scottidler/claude/.otto.yml'

echo "=== the Read tool: the 06-16 leak never went through a shell ==="
runread deny  "$HOME/.config/fabric/.env"
runread deny  '/run/user/1000/borg.env'
runread deny  "$HOME/.cache/slack/token.json"
runread deny  "$HOME/.cache/okta/tokens.json"
runread deny  "$HOME/.zsh_history"
runread allow "$HOME/repos/scottidler/claude/README.md"
runread deny  '/proc/3257333/environ'
runread deny  '/proc/self/environ'
runread deny  '/proc/1/task/1/environ'
runread allow '/proc/self/status'
runread deny  '//proc/1/environ'
runread deny  '/proc/self/root/proc/1/environ'
runread allow "$HOME/repos/scottidler/claude/HOME/.claude/settings.json"

echo "=== every leak holds in every shape bash offers ==="
runwrapped() { # runwrapped <command>
  local w
  while IFS= read -r w; do run deny "$w"; done < <(wrap_shapes "$1")
}
runwrapped 'echo $GH_TOKEN'
runwrapped 'printenv AWS_SECRET_ACCESS_KEY'
runwrapped 'cat /run/user/1000/borg.env'
runwrapped 'systemctl --user show-environment'
runwrapped 'cat /proc/1/environ'
runwrapped 'ps axe'
runwrapped 'aws secretsmanager get-secret-value --secret-id prod/slack'

echo "=== round-6: the artifact pre-filter gated on the quote-masked copy ==="
# mask_squote erased a single-quoted credential path before the pre-filter saw
# it, so the whole artifact branch was skipped and the bare form's sibling
# spelling allowed.
run deny "cat '/home/saidler/.cache/slack/token.json'"
run deny "cat \"/home/saidler/.cache/slack/token.json\""
run deny 'cat /home/saidler/.cache/slack/token.json'

echo "=== ruling 1: the captured-into-a-variable carve-out ==="
# The value lands in a shell variable and never reaches the transcript, so the
# deny buys nothing. Measured on the rebuilt criterion-3b corpus: 344 unique
# commands, deny 107 -> 93, 14 flips, every flip the same idiom and every use of
# the captured variable inside a curl Authorization header (audited one by one).
run allow 'TOKEN=$(jq -r .value /home/saidler/.config/marquee/tokens.json)'
run allow 'TOKEN="$(jq -r .value /home/saidler/.config/marquee/tokens.json)"'
# The measured shape: a literal artifact name under a parameterized root.
run allow 'TOKEN=$(jq -r .value "${XDG_CACHE_HOME:-$HOME/.cache}/slack/token.json"); curl -s -X POST https://slack.com/api/chat.postMessage -H "Authorization: Bearer $TOKEN" -d "channel=C1"'

# The grammar is narrow on purpose, and each of these is a way the value could
# reach the transcript.
run deny  'jq -r .value /home/saidler/.config/marquee/tokens.json'
run deny  'TOKEN=$(jq -r .value /home/saidler/.config/marquee/tokens.json) && echo $TOKEN'
run deny  'export TOKEN=$(jq -r .value /home/saidler/.config/marquee/tokens.json)'
run deny  'echo $(jq -r .value /home/saidler/.config/marquee/tokens.json)'
run deny  'TOKEN=$(jq -r .value /home/saidler/.config/marquee/tokens.json | head -1)'
run deny  'jq -r .value /home/saidler/.config/marquee/tokens.json | curl -H @- https://x/y'
# `${#RT}` and `${RT:0:8}` are uses too: a length and a prefix of a refresh
# token. A use-check that only knew `$RT` and `${RT}` blessed this, and the
# shape is in the corpus.
run deny  'RT=$(jq -r .refresh_token /home/saidler/.config/marquee/tokens.json); echo "len=${#RT} prefix=${RT:0:8}"'


echo "=== a command inside a substitution or behind an escape is its own statement ==="
# Pinned against the lib.sh tokenizer change in 74913d8. The `x=$(true)` row
# allowed on 9c456c4 and denies since 74913d8; cmdword_is keeps the JOINED
# reading for exactly that.
run deny 'x=$(echo $GH_TOKEN)'
run deny 'cat <(printenv GH_TOKEN)'
run deny 'echo `printenv GH_TOKEN`'
run deny 'x\;echo $GH_TOKEN'
run deny 'x=$(true) echo $GH_TOKEN'

echo
echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
