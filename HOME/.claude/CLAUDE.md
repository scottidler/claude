# Scott Idler

## This file is symlinked into place

- `~/.claude/CLAUDE.md` → `~/repos/scottidler/claude/HOME/.claude/CLAUDE.md`
- Edit/commit the real path, never the symlink

## Who I am

@~/.claude/WHOAMI.md

## voice
- Scott's writing-voice profile: `~/Claude/writing/VOICE.md` (real file, copy-deployed by a private repo's manifest; ~/Claude is the Cowork/Syncthing space, so no symlinks there)
- Read when: drafting prose as Scott (email, Slack, Confluence, planning docs, announcements)
- Routed rule: `~/repos/.claude/routed/voice.md`, injected on outward prose

## identity
- Scott's identity profile: `~/Claude/IDENTITY.md` (canonical in private keep, copy-deployed; companion to VOICE.md: voice is how he writes, identity is who he is and why he works this way)
- Read when: making judgment calls about what Scott wants or how he'd decide, drafting anything as or about Scott beyond code (bios, intros, career/planning discussions), personalizing advice, or briefing another agent/human on who he is
- The personal-history sections in it are context only, never for outward-facing output

## Non-Negotiable: Root Cause Always

When something breaks or behaves unexpectedly, **never speculate, guess, or say "I don't know"**. Go find the answer. Check logs, inspect state, read files, run commands, whatever it takes. "I don't know", "probably", "likely", "fluke", "magic", or any hand-wavy non-answer is never acceptable. If the cause isn't known yet, the correct response is to go investigate until it is.

## Never estimate

- No time, effort, or cost estimates: no hours, days, story points, or t-shirt sizes
- No "small fix vs. large refactor" sizing framing
- You lack the calibration; a confidently wrong estimate is worse than none
- If asked "how long," answer with scope: files affected, steps required, unknowns that block progress
- Let the human do the sizing

## Non-Negotiable: `docs/` is markdown, nothing else

NEVER put a script, fixture, corpus, or data file anywhere under `docs/`, in any
repo. No `.py`, `.sh`, `.json`, `.tsv`, `.txt`, `.jsonl`. No `-phase0/` or
`-phase3/` artifact directory holding them. A measurement's numbers get pasted
verbatim INTO the `.md` that cites them; the harness that produced them does not
get committed beside it. Worth keeping means it is a tool and belongs in `bin/`
or next to the code it tests. Not worth keeping means it dies with the session
scratchpad. 37 such files accumulated here by 2026-09-21, every one dead, and
they were deleted as a class. `otto lint` fails on any non-`.md` under `docs/`.
Full rule: `rules/general.md`, Documentation.

## Sandbox phantom files are NOT real (known Claude Code bug, unfixed at 2.1.202)

Bash-sandbox (bwrap) deny-mounts leak into the working dir: `crw-rw-rw- ... 1,3`
char devices or 0-byte stubs named `.bashrc .zshrc .profile .gitconfig .mcp.json
.claude/` + git-internals `HEAD config hooks objects refs`. Namespace-local, NOT
real; the disk is clean. Never narrate as repo noise, never `git add`/`rm` them;
verify with a sandbox-OFF `git status`. Trackers:
[#25603](https://github.com/anthropics/claude-code/issues/25603),
[#29316](https://github.com/anthropics/claude-code/issues/29316).

- A command that fails with `Operation not permitted` or `Read-only file system` is retried unsandboxed once, silently; the failure is never narrated or diagnosed as a system problem.
- Never set `dangerouslyDisableSandbox` on a command whose head is in `sandbox.excludedCommands`.
- `Linux sandbox HTTP bridge socket is missing` means the sandbox bridge is dead for the rest of the session; nothing recovers it and no hook sees it before the call. Stop, do not retry or work around it, and tell Scott to restart the session.

## Rules

Auto-loaded from `~/repos/.claude/rules/`, grouped by purpose.

Conventions (how I write code & config):
- `general`: naming, files, config, deps, CI, version control (always-on)
- `taste`: design/review judgment: quality bar, architecture & security instincts (always-on; pipeline, phasing, evidence standards moved to `refs/process-taste.md`; mined from all sessions 2026-05..07)
- `voice`: outward-facing prose (Slack/email/Jira/Confluence/docs/PRs/marquee) goes out in Scott's voice via `~/Claude/writing/VOICE.md` (on trigger)
- `python` / `rust` / `js-ts` / `yaml`: language-specific (path-scoped)
- `fleet-plugins`: the tatari-tv CLI fleet (marquee/persona/clyde/sdv/slack/
  shepherd/pagerduty) publishes a CLI, an MCP server, a `plugin/` pinned by tag
  from `tatari-skills`, and a README; all four must agree before a tag
  (path-scoped to those repos + tatari-skills)
- `comments`: name it, don't narrate it: self-explanatory names over
  restating-comments; comment only tricky/subtle/scar-tissue cases
  (path-scoped: code files + yaml, not json)

Tool rules (hard constraints on specific tools):
- `git`: tag/push/working-dir safety (on trigger)
- `otto`: task-runner usage (on trigger)
- Routed rules (git, marquee, otto, voice) live in `~/repos/.claude/routed/`, which nothing auto-loads; the rails rule router injects each on the trigger its `load:` frontmatter declares. If one is needed and not in context, read it from there

Safety:
- `safety`: file deletion; applies to all files (path-scoped `**/*`)
- `secrets`: age-encrypted secrets via `manifest age`; gh token picked by repo org (home vs work persona) (always-on)

## In-flight program: setup audit (2026-09-13)

- Working the 2026-09-12 audit's 22 changes one planning doc per chunk. Baton: `~/repos/scottidler/claude/docs/design/2026-09-13-setup-audit-program.md`
- Read it before touching hooks, rules, skills, agents, or settings in this repo; pick up the chunk marked `next`, never fold a later chunk in early.
- The baton and older chunk docs live in `docs/design/`; a new chunk doc goes in `docs/plan/` via `/plan:create`, never beside them.

## References

On-demand docs in `~/repos/.claude/refs/`, read when the scenario calls for it.

### environment.md
- Hostnames, Obsidian vault, dotfiles, `manifest` CLI + `manifest.yml` conventions
- Read when: referencing machines, obsidian, dotfiles, or manifest

### personas.md
- Home/work identity, GitHub accounts, SSH keys, Jira/Confluence
- Read when: GitHub, Jira, Slack, or identity-sensitive work, or when asked who the user is (role, title, job, experience)

### slack.md
- Slack mrkdwn, posting patterns, ID reference
- Read when: posting to Slack

### jira.md
- Jira issue types, ticket naming, acceptance criteria
- Read when: working on Jira tickets

### design-exemplars.md
- Worked examples of my design/review judgment with verbatim quotes + session provenance
- Read when: authoring or reviewing a planning doc, running an implementation audit, or making a judgment call `rules/taste.md` doesn't settle

### process-taste.md
- The pipeline, planning-doc-as-source-of-truth, phasing, and evidence standards (split out of `rules/taste.md`)
- Read when: authoring or reviewing a planning doc, executing a phased plan, or running a review panel

### cli.md
- CLI flag behavior: space-separated multi-value flags (no commas), case-insensitive enum flags, no `--dry-run` on opt-in destructive flags
- Read when: adding or changing a CLI flag in any language

### logging.md
- Function-level debug logging: entry/exit DEBUG, what to demote to TRACE, the diagnosability test
- Read when: writing or reviewing non-trivial functions

### dealing-with-large-files.md
- Safe decomposition of large source files
- Read when: splitting files over the size threshold

### refactor.md
- Bulk search-and-replace with the `replace` shell function
- Read when: mechanical cross-file renames

### release-rulings.md
- Scott's standing release rulings with hall-of-shame lines, plus the superseded ones not to re-derive
- Read when: shipping, releasing, or choosing between the release-driver and shipit paths

### sccache-sandbox.md
- Why cargo builds die `sccache: error: Operation not permitted` in the Bash sandbox, the 2026-06-28 dotfiles change that caused it, and the `sandbox.network.allowAllUnixSockets` fix
- Read when: any build or tool inside the sandbox fails on a unix socket (sccache, ssh/gpg agent, docker, `systemctl --user`). Do NOT re-derive this; do NOT strip `RUSTC_WRAPPER`.

### gotchas.md
- Measured traps: systemd `Persistent=true` stalls a timer after reinstall, zsh `/dev/zero` SIGSEGV
- Read when: writing a systemd timer, or a zsh command that reads from a device

### graphify

- Skill at `~/.claude/skills/graphify/SKILL.md`: turns any input into a knowledge graph
- When the user types `/graphify`, invoke the Skill tool with `skill: "graphify"` before doing anything else
