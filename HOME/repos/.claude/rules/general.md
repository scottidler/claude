---
alwaysApply: true
load: always
---

# General Coding Conventions

- Cross-language preferences that apply to all projects

## Naming Conventions

- Universal rule: **lowercase, hyphenated, prefer single words**

### Directories
- `bin/` for scripts and executables, never `scripts/`
- All directories lowercase, hyphenated when multi-word
- Prefer single-word directory names when possible
- Never concatenate words (e.g. `configloader/`) - hyphenate if needed (`config-loader/`) but prefer single words (`config/`)

### Files
- Lowercase, hyphenated for docs, configs, shell scripts, and non-code files
- No spaces in filenames, ever - "drives me bonkers"
- No underscores - hyphens always (except where language convention requires it: Rust/Python source files use snake_case)
- Prefer single-word filenames over compound names
- Examples: `planning-doc.md`, `deploy-config.yml`, `run-tests.sh`

### Source files: decompose compound names into modules
- If a source file name would be compound (two+ words), turn it into a module directory instead
- The first word becomes the module/package directory, the second word becomes a single-word file inside it
- This applies to Rust (.rs) and Python (.py) - see language-specific rules for details
- Example: instead of `config_loader.py` -> `config/__init__.py` + `config/loader.py`
- Example: instead of `config_loader.rs` -> `config.rs` + `config/loader.rs` (never `config/mod.rs`; see `rust.md`)
- If you can't name it in one word, it's probably a module boundary, not a longer filename

### YAML/JSON/config keys
- Hyphens, not underscores (e.g. `log-level`, not `log_level`)
- Language deserializers handle the translation to underscores (e.g. serde `rename_all = "kebab-case"`)

### CLI flags
- Long flags use hyphens: `--log-level`, `--dry-run`, `--preserve-paths`
- Same naming as the corresponding config file field

### Branch names
- Lowercase, hyphenated: `fix-auth-bug`, `add-viewport-support`
- No type prefix and no slash: `feat-add-x` and `feat/add-x` are both wrong

### PR titles
- **NEVER a conventional-commit `type:` / `type(scope):` prefix on a PR title, ticket or no ticket.** Scott hates the format (2026-10-24). That includes the ticket-key-as-scope variant `feat(SRE-3658): ...`.
- Write the outcome for a reviewer, in plain words, sentence case, under ~70 chars. Never restate the branch slug.
  - With a confirmed Jira key: `SRE-4401: Add an Okta admin CLI and MCP server`
  - Without one: `Add an Okta admin CLI and MCP server`
  - Wrong: `feat(cli): add okta cli`, `fix: thing`, `chore(marketplace): pin squad to v0.1.2`
- Enforced by the `pr-title-guard.sh` PreToolUse hook, which denies a prefixed title on `gh pr create`, `gh pr edit --title` and MCP `create_pr`.

### Slugs and generated titles
- Lowercase, hyphenated
- For auto-generated titles, use an LLM to extract 3-5 most significant words, then slugify

## Documentation

- New planning docs and plans go in `docs/plan/YYYY-MM-DD-feature-name.md`, always, whoever writes them and whatever doc or chunk they belong to. Never create a new file under `docs/design/`: it holds older docs only, which stay where they are, and readers match both dirs.
- **`docs/` is markdown and nothing else. NEVER put a script, fixture, corpus, or data file under `docs/` in any repo: no `.py`, `.sh`, `.json`, `.tsv`, `.txt`, `.jsonl`, no `-phase0/`/`-phase3/` artifact directory holding them.** A measurement's numbers get pasted verbatim INTO the `.md`; the harness that produced them does not get committed next to it. If a script is worth keeping it is a tool and belongs in `bin/` or alongside the code it tests; if it is not worth keeping, it dies with the session scratchpad. Scar tissue: 37 such files accumulated under `docs/design/` by 2026-09-21, every one of them dead (nothing in `otto test` or the shipped tree ever executed one), and they were deleted as a class. `otto lint` now fails on any non-`.md` under `docs/`.
- **A durable doc (`AGENTS.md`, `CLAUDE.md`, `README.md`, a runbook) names files and symbols, never line numbers, counts, version pins or account IDs.** A fact that changes when someone edits a source file belongs in the code, not the doc; nobody re-measures a doc. `file:line` anchors are for chat and PR bodies, where the head SHA pins them. Scar tissue: terraform-okta #394/#396, 2026-10-27, a reviewer had to ask for every number to be stripped.
- All doc filenames lowercase, hyphenated
- No ALL CAPS filenames (e.g. `changelog.md` not `CHANGELOG.md`) except `CLAUDE.md`
- NEVER embed expected/future version numbers in doc filenames or content as release predictions: bumping drifts (a commit sneaks in, a different bump level, a skipped release), and readers grepping the version hit the wrong doc
  - Fine: versions that are historical facts when written, e.g. `shakedown-v0.6.4.md` (the shaken-down version already existed)
  - Fine: "the next patch release," "the release that lands these fixes," "the follow-up release"
  - Not fine: filenames or doc bodies that pre-name a release before it is cut
  - To record which version shipped the work, add it after the fact: `Shipped in: v0.6.5` once the tag exists

## Config Files

- YAML for human-readable config - never TOML (except where tooling mandates it like Cargo.toml, pyproject.toml)
- Config lives at `~/.config/<project>/<project>.yml`
- Config precedence: CLI flags > environment variables > config file > defaults
- Config defines WHAT rules look like, not WHETHER they run - scope is controlled via CLI flags
  - **Carve-out: selecting which algorithm/methodology is *active* is legitimate config.** The rule above forbids gating whether a fixed *governance rule* runs (that is CLI-flag scope). It does NOT forbid choosing the system's behavior - e.g. which retrieval methods/stages a server composes for a query. Selecting the active methodology IS the shape of the config, and an explicit `enabled: true/false` per method is the clearest expression of it. This applies when there is no per-invocation CLI surface to carry the choice (e.g. an MCP server whose queries arrive over the protocol, not the command line). Reference: `second-brain/docs/design/2026-06-06-configurable-retrieval-pipeline.md`.

## Dependencies

- Never add dependencies from LLM training memory - always use the package manager's add command to get the latest version
  - Rust: `cargo add`
  - Python: `uv add`
  - JS/TS: whatever the project uses (npm/pnpm/yarn)

## CI

- Use `otto ci` for full CI pipeline
- `whitespace -r --check` in every lint task across all project types (bare `whitespace -r` rewrites files and exits 0, so it can never fail lint)

## Shell: Bash tool runs zsh

- The Bash tool's shell is **zsh**, not bash. An unquoted `$var` is NOT split into words.
- `for f in $files` loops once over the whole string; `ls $files` gets one argument. This fails every time.
- Use an array: `files=(a b c); ls "${files[@]}"`.
- Or split on purpose: `${=var}`, or `${(f)var}` (split on newlines).
- Or pipe: `printf '%s\n' $list | xargs ls`, or `while read -r f; do ...; done`.
- Never write bash-style `for f in $var` / `cmd $var` on a multi-word variable. Do not rediscover this by failing first.
- Other bash-only syntax that differs in zsh: `read -a` (use `read -A`), `${!var}` (use `${(P)var}`), and arrays start at index 1.

## ToolSearch

- `select:` takes **exact**, comma-separated names (`mcp__server__tool` for MCP), from the session's own deferred-tool list, never memory - not a fuzzy bare query. Harness prompts use this form: memory tools, artifact tool, `EndConversation`.
- Guidance: fold a known-needed tool like `SendMessage` into an existing `select:` call, not standalone.

## Models

- **NEVER code with Haiku. Sonnet is the floor** for any agent, subagent, role or config that writes, edits or reviews code, in any repo. No exception for cost, or for a plan that says "cheap implementer". (Scott, 2026-12-24)
- If a setup needs two different models, go up from Sonnet (Sonnet implements, Opus reviews), never down.
- Scar tissue: loopr `python-api` run, 2026-12-24. A Haiku implementer claimed "All the acceptance criteria are met" in the same reply as the test command, before any output existed, and the Plan stalled.

## Version Control

- Commit messages: concise, focused on the "why"
- Use `bump` for version bumping
- NEVER write AI attribution into a commit message or PR body: no `Co-Authored-By: Claude ...`, no `noreply@anthropic.com`, no "Generated with Claude Code". The Bash tool's built-in text says to end commits with attribution lines "when one is present". None is ever present here (`attribution` is `""` in `settings.json`), so write none. Scott's commits carry his name only. Hall of shame: marquee `be8ceeb`, 2026-11-13.
