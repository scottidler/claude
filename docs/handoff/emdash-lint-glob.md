# Make the em-dash lint cover every file, not a hand-kept list

Branch: main

## Next action

Write a planning doc in `docs/plan/` with `/plan:create`. A direct switch to a glob fails `otto lint` today on 73 files, so the plan has to pick a scope and clean those files before the glob lands.

## Read first, in order

1. `.otto.yml`, the `lint` task: the `FILES=(...)` list (118 entries) and the `rg -n '\x{2014}' "${FILES[@]}"` check after it. The comment above the task records audit finding M3: 5 edited files escaped because they were not on the list.
2. `docs/design/2026-09-13-setup-audit-program.md`: the baton. The lint list was grown "chunk by chunk" by that program. Check whether this change is already a queued chunk before starting (CLAUDE.md says read the baton before touching hooks, rules, skills, agents or settings).
3. `HOME/.claude/hooks/emdash.sh`, `HOME/.claude/hooks/emdash-test.sh`, `HOME/.claude/skills/voice-guard/spec/emdash-cases.ts`: the files that must hold the character on purpose. See how they pass today (listed, yet the check is green).

## The problem

- The check only reads files someone added to `FILES`. A new or newly edited file is never checked unless it is added by hand.
- That is the "enforced by a list" failure the rest of this repo replaced with mechanical checks.

## Measured state (main at `07dbee7`, 2026-12-18)

- 73 tracked text files contain an em-dash (U+2014). 60 of them are `.md`.
- The rules and refs carry ordinary prose dashes, not deliberate ones. Examples: `HOME/repos/.claude/rules/comments.md` (5), `rust.md` (8), `terraform.md` (7), `yaml.md` (1); `HOME/repos/.claude/refs/refactor.md` (13), `logging.md` (3), `dealing-with-large-files.md` (3).
- Other clusters: `docs/design/` (including a dead `2026-08-02-per-phase-verification-node-phase0-artifacts/` directory), and third-party skills under `HOME/.claude/skills/` (`gh-stack`, `improve-codebase-architecture`, `grill-with-docs`, `staff-engineer`).

Re-measure before trusting these numbers:

```bash
git grep -lI $'\u2014' | wc -l
git grep -lI $'\u2014' | sed 's:/[^/]*$::' | sort | uniq -c | sort -rn
```

## Decisions for the plan

1. **Scope.** Every tracked text file, or only files Scott authors? Third-party skills are upstream content; rewriting them forks them. Their dashes are not Scott's prose. The likely line is an exclude by path for vendored skills, not a per-file list.
2. **Deliberate occurrences.** Fixtures and the dash-detecting hooks need the character. Prefer writing it as an escape (`\x{2014}`, `\u2014`) in those files over an allowlist, so the exclude list does not grow.
3. **`docs/` history.** Old design docs under `docs/design/` are history. Clean them, or exclude `docs/design/`? The dead `-phase0-artifacts/` directory also breaks the "`docs/` is markdown only" rule; check whether it still holds non-`.md` files.
4. **Glob shape.** `git ls-files` (tracked only, honors deletions) beats `rg --files` (also picks up untracked scratch files such as `emm.txt` at the repo root).

## Tests the plan should require

- Plant an em-dash in a new, never-listed file: `otto lint` exits 1. That is the bite check, and it fails today.
- The fixture and hook files that hold the character on purpose: `otto lint` exits 0.
- A clean tree: `otto lint` exits 0.

## Session-scoped notes

- The working tree on `main` is dirty with work that is not part of this handoff: `HOME/.claude/bin/subagent-status` (staged delete), `HOME/.claude/settings.json`, `HOME/.claude/skills/scour/SKILL.md`, untracked `HOME/.claude/skills/agent-row/` and `emm.txt`. Do not stage or commit them with this change. Stage by explicit path.

## Suggested skills

- `/plan:create`, then `/plan:review` (the panel), then `/plan:build`.
- `/plan:release` if this repo ships a version; check `bump --gates` first.
