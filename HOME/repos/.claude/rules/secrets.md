---
alwaysApply: true
load: always
---

# Secrets and multi-persona credentials

Scott's secrets are age-encrypted, one value per file, in
`~/repos/scottidler/keep/.env/*.age` (env lane) and `~/repos/scottidler/keep/.file/*.age`
(file lane, deployed to disk, never exported). Decrypt on demand. NEVER print,
echo, log, or commit a decrypted value, and never write one into a rule, doc,
config, memory file, or commit message. Companion repo docs:
`~/repos/scottidler/keep/CLAUDE.md`.

## The scheme

- One secret per `.age` file (age x25519). Filename `my-secret-name.age` maps to
  the env var `$MY_SECRET_NAME` (lowercase-kebab becomes UPPER_SNAKE).
- Identity key: `~/.config/manifest/identity.txt` (an age key, NOT an SSH key).
  Lose it and every secret is unrecoverable.
- Decrypt with the `manifest` CLI, never hand-rolled `age`:
  - one secret: `manifest age decrypt ~/repos/scottidler/keep/.env/<name>.age`
  - all env secrets: `manifest -C ~/repos/scottidler/keep/manifest.yml secrets env`
    (a sweep of keep with `age decrypt <dir>` is refused: it would walk `.file/`)
  - Output is `export NAME='value'` lines; `eval "$(...)"` to load, or capture
    only the single value you need.
- An interactive shell already `eval`s the full decrypt at startup (via dotfiles),
  so most secrets are present as env vars there. A spawned / agent / cron session
  may NOT have them, and may have the WRONG ones (see GitHub below). When a call
  fails on a missing or wrong token, decrypt the specific secret explicitly.
- List available secret names:
  `ls ~/repos/scottidler/keep/.env/*.age | sed 's:.*/::;s:\.age$::'`

## AWS, kubectl, ArgoCD: start the login yourself

On missing or expired AWS credentials, do not stop and do not hand Scott a login
command.

- Run with `run_in_background`, as a bare command (no pipes, `&&`, `$(...)` or
  timeout prefix), output redirected to a scratchpad file:
  `aws-vault exec --device-code --stdout -d 12h prod -- true`
- Read `user_code` from that file, then give Scott
  `https://tatari.awsapps.com/start/#/device?user_code=XXXX-XXXX`. It works from
  any machine and lasts 12 hours.
- kubectl: prefix every call with `aws-vault exec -d 12h prod --` and pass
  `--context`. Use `describe secret`, never `get secret -o json`.
- ArgoCD: prefer `kubectl --context ops -n argocd-infra get application <app>`.
- If auto mode denies the login, report the denial. Do not route around it.

Admin roles are different from a login. `prod` is approved. If a read-only
profile (`tatari-ro`) gets `AccessDenied`, ask Scott before switching to another
admin role (`SREAdmin-*`).

## GitHub: pick the token by repo org (the recurring trap)

`gh-token.age` and `github-token.age` are symlinks to `github-pat-work.age`, so
the ambient `$GH_TOKEN` / `$GITHUB_TOKEN` resolve to the WORK account
(`escote-tatari`). Those two env vars OVERRIDE gh's own per-account switching.

`~/bin/gh` (dotfiles `HOME/bin/gh`) is a wrapper ahead of `/usr/bin/gh` on PATH
that picks the token for every caller, typed or `subprocess` (the pr plugin's
`create.py`/`watch.py`, `bump`). Under `~/repos/tatari-tv/` it keeps work;
anywhere else it sets the home PAT. `GH_PERSONA=work|home` (or `gh-work` /
`gh-home`) forces one when cwd and target org differ. Calling `/usr/bin/gh` by
full path skips it and acts as work: `gh pr create` on a `scottidler/*` repo then
fails with "must be a collaborator".

Choose the token from the repo's org under `~/repos/<org>/`:

- `~/repos/scottidler/*` (home persona) uses `github-pat-home` (login `scottidler`)
- `~/repos/tatari-tv/*` (work persona) uses `github-pat-work` (login `escote-tatari`, the ambient default)

Run gh as the home persona by hand (the wrapper's job, for a shell without it):

```bash
eval "$(manifest age decrypt ~/repos/scottidler/keep/.env/github-pat-home.age)"
GH_TOKEN="$GITHUB_PAT_HOME" GITHUB_TOKEN= gh <args>   # clear the work token so home wins
unset GITHUB_PAT_HOME
```

Confirm identity without leaking the token: append `api user --jq .login` (prints
just `scottidler` or `escote-tatari`). `github-pat-service` is a third,
service-account PAT; use it only when a task explicitly calls for the bot identity.

## ssh to a host (ripr.lan etc.): the remote string's shape decides sandboxing

`sandbox.excludedCommands` lists `ssh *`, but it only runs the command
unsandboxed when the harness reads the whole line as a simple command. A line
it reads as compound runs sandboxed, where there is no DNS and no route, and
fails with `Could not resolve hostname ripr.lan: Temporary failure in name
resolution` (`Network is unreachable` when given the IP). That error means the
shape is wrong, not that the host is down.

Measured 2026-10-06, desk to `ripr.lan`, same flags, only the remote string changed:

- Works: a plain command, quoted `;`, quoted `|`, quoted `&&`, quoted `||`,
  quoted `for ... do ... done`, a remote glob, a trailing `2>&1`
- Fails: `$(...)` or backticks inside the remote string, a `<` stdin redirect,
  a heredoc on stdin
- Untested: other shapes; do not assume they work

After a resolve or unreachable error from `ssh`, fix the shape, never the
sandbox:

- Rewrite the remote string with no `$(`, backticks, `<` or heredoc: use remote
  globs, `grep -H`, or a script already on the host, called bare
- Never set `dangerouslyDisableSandbox` on an `ssh` command; `ssh` is in
  `sandbox.excludedCommands`, so the override is the wrong fix

Also, the `rails` hook rejects any Bash call that puts another command on the
same line as an `ssh` call (`run them as separate Bash calls`).

## git over SSH: the persona is automatic, but ONLY outside the sandbox

`core.sshCommand = ~/.gitconfig-ssh` picks the key per call: any ssh argument
containing `tatari` gets the work key (`escote-tatari`), everything else the home
key (`scottidler`). It exports `GITCONFIG_SSH_KEY`, which makes `~/.ssh/config`
drop its default github.com `IdentityFile`, so exactly one key is eligible and
ssh-agent load order cannot pick the account (that order is what pushed
tatari-tv as `scottidler` on 2026-09-23). Remotes stay `git@github.com:...`;
never propose a `github-work` host alias or URL rewrite. Plain `ssh
git@github.com` defaults to the home key.

- **The Bash sandbox is off** (`settings.json` `sandbox.enabled: false`, since
  `1484c4a`), so git network ops authenticate in any shape: `cd repo && git
  push`, `git push ... | tail`, and `git -C <other-repo> push` all work.
  `git -C <other-repo> push` is the way to push a repo other than the cwd.
- `intent-guard.sh`'s GIT-NET rule denies a `-C` that resolves (symlinks
  followed) to the cwd, since it is redundant, and every override below.
- **Never hand-roll the key.** No `GIT_SSH_COMMAND=... -i`, no
  `GIT_CONFIG_*`/`-c url.*.insteadOf` injection, no HTTPS remote swap: auto mode
  denies these as credential exploration or bypass, and they are unnecessary.
- Verify identity without pushing: `git push --dry-run origin HEAD:refs/heads/<unused>`
  (unsandboxed); `* [new branch]` means auth and write access are good.
- If the plain unsandboxed command still fails, report the exact error; do not
  try variants.

The gh token does not affect SSH pushes. Only the gh API surface (PRs, issues,
comments, API calls) needs the persona handling above.

### The live mechanism: the `gh()` function keyed on `$PWD` (plus `GH_PERSONA`)

`.zshenv` wraps `gh` in a function that picks the persona automatically:
`~/repos/tatari-tv/*` -> work, everything else -> home. This is per-invocation
(an env-var swap, not `gh auth switch`), so it is safe under the many parallel
shells / cron / agent sessions Scott runs: no shared mutable state that one
context can flip out from under another. Do NOT replace it with
`gh auth login` / `gh auth switch` without solving that concurrency problem.

The explicit override is `GH_PERSONA`, a plain `work`/`home` toggle that beats
the `$PWD` guess for a single call:

```bash
GH_PERSONA=work gh api repos/tatari-tv/marquee   # force work, regardless of $PWD
GH_PERSONA=home gh api user                      # force home
gh-work api repos/tatari-tv/marquee              # terse wrappers, same effect
gh-home api user
```

`GH_PERSONA` is deliberately not a token/secret-shaped name, so it reads clearly
in transcripts and does not trip `secret-echo-guard.sh`.

### Troubleshooting: a gh call 404s or authenticates as the wrong account

The `$PWD` heuristic answers "which dir am I in," but the real question is "which
org does this call target." They diverge whenever a call hits a `tatari-tv`
resource from OUTSIDE `~/repos/tatari-tv/*` (a notes folder, a scratch dir,
anywhere) -- the function takes the home branch, forces the home token, and a
private work repo comes back `404 Not Found`, which looks exactly like "no
access" rather than "wrong identity."

When a `gh` call inexplicably 404s or acts as the wrong account, FIRST suspect
this PWD miss and prepend `GH_PERSONA=work` (or `GH_PERSONA=home`). Confirm with
`gh api user --jq .login`. Do NOT start guessing at raw tokens or cycling auth
methods -- rapid-fire auth attempts trip Claude Code's auto-mode credential
classifier. One hypothesis, one deliberate test.

### The rails plugin now does this for you (do not hand-roll it)

`~/.claude/skills/rails` is a function-hooks plugin (`rails@skills-dir`). Its
`tool.call` hook injects `GH_PERSONA=work|home` into every `gh` invocation the
Bash tool runs, so a session never has to remember the persona:

- cwd under `/repos/tatari-tv` -> `work`; anywhere else -> `home`.
- An org named in the gh arguments BEATS the cwd, which is exactly the PWD miss
  above: `gh api repos/tatari-tv/philo` from `/tmp` gets `work`.
- A command that names both orgs, or that already sets `GH_PERSONA`, `GH_TOKEN`
  or `GITHUB_TOKEN`, is left alone.
- The transcript records the model's original command, not the rewrite; only
  `clyde permit log` and the tool result's context line show the prefixed
  command and why.

So do NOT wrap `gh` in a manual `eval "$(... decrypt ...)"` + `GH_TOKEN=` dance,
and do not prepend `GH_PERSONA=` yourself: the hook has it. Setting it by hand
still wins (the hook stands down), which is the escape hatch.

Off switch: `claude plugin disable rails@skills-dir`, or
`pluginConfigs.rails.options.gh_persona: false` in settings.json.
Verbose decisions: same options block, `debug: true`.
