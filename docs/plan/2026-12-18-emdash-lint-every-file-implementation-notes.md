## Phase 0: Remove the stale rollback-baseline check
### Design decisions
- Deleted the whole PLAN_BASELINE / PLAN_OLD / PLAN_UNTRACKED block and its comment from the `lint` task in `.otto.yml`: its premise (old pipeline files kept byte-identical) no longer holds.
### Deviations
- None.
### Tradeoffs
- None.
### Open questions
- The `FILES` em-dash check in `otto lint` still prints `rg: ...: No such file or directory` for 10 deleted paths (create-design-doc, release-driver, review-panel, etc.). It does not fail the step; Phase 5 replaces the list.

## Phase 1: Checker and its test
### Design decisions
- bin/emdash-lint captures git grep output in a variable so rc 0/1/other can be told apart and the hit count derived; git's own error text goes to stderr on rc 2.
- bin/emdash-lint-test.sh reads EXEMPT from the script with sed, so the scratch repo always has a tracked SKILL.md for every entry.
- A `git rev-parse --show-toplevel` failure (outside a repo) exits 2 with a message: that is the "git error" case.
### Deviations
- None.
### Tradeoffs
- The summary counts lines of git grep output (matching lines, not occurrences), as the API table specifies.
- The outside-repo case sets GIT_CEILING_DIRECTORIES so a scratch dir under a parent repo cannot be discovered.
### Open questions
- None.

### Phase 1 orchestrator verification
- The worker's break-the-code mutation (`out=$(true)`) only proves the clean cases bite: rc 0 reads as "match", so the must-detect cases still pass. Added the inverse mutation: the grep pattern swapped for `$'\x01\x02'` (never matches, and absent from the script, which the scratch repo tracks). Result `6 passed, 3 failed`: the newly-added-file, unstaged-edit and LC_ALL=C cases fail with `rc=0 want 1`. Script restored, `git diff --quiet bin/emdash-lint` clean, test back to 9/9.

## Phase 2: Clean docs, rules, refs and README
### Design decisions
- Per-site replacement by a script keyed on (file, line, occurrence), each site's replacement chosen by reading the line: default colon where the dash introduced an explanation, comma where it trailed a clause, sentence split in README.md:5, parens in rust.md:299 (two dashes bracketing a list). Not a blanket substitution; no other word changed.
- "what, file, why" notes lines (rule-routing and retro-fixes implementation notes) became `what: file, why`.
- Two lines that opened with a bare dash (comments.md "fix the name", voice-corpus-wiring "still parked") were joined to the previous line's end with a colon, keeping the existing line wrap.
- docs/design/2026-10-08-rule-routing-implementation-notes.md:40 quoted the literal command `rg '<em-dash>'`; reworded to "`rg` for the em-dash character" so the file carries no literal.
- verifier-persona-cli-phase4.md D1-D9 headers: `.** <dash> acceptable` became `.** Acceptable` (capitalized after the sentence end).
- evidence.md: the one dash replaced with a colon and the "Verbatim-fidelity caveat" section rewritten (heading shortened) to record the 2026-12-18 replacement and commit `1bb70e8`.
### Deviations
- None. 21 files changed (README, 10 under docs/, 10 under HOME/repos/.claude/).
### Tradeoffs
- Colon as the default over parens: keeps the lines' shape and word order intact; parens would have needed closing-point judgment on very long lines.
### Open questions
- None.

## Phase 3: Clean skills and bin
### Design decisions
- Per-site replacement, scripted by line shape then reviewed line by line against the full diff: heading, `- \`x\` <em-dash> desc` bullet and file-header `name <em-dash> desc` became `: `; a mid-sentence dash became `, `; a pair of dashes became commas; a dash ending a wrapped line was hand-fixed by meaning (colon, comma, `, which is`, sentence split). A dozen sites were hand-tuned afterward (e.g. `three buckets (**readonly**, ...) plus`, `Mode 1 (Design Review)`).
- Frontmatter sites (every SKILL.md `description:` or other frontmatter line with a dash, including run-via and sys-heat) only got a comma or a sentence split, never `: `. The frontmatter-failure set is identical to baseline (anthropic-usage-report, cargo-install, e2e-v3, install-skills).
- `archetype-report-template.html`: three `"<em-dash>"` missing-data markers became `"n/a"`; the title, `<h1>` and one axis label became `: `.
- `gen-tools`: its own literal strings only (header comment, generated-file banner, two `echo` bullet lines that now emit `` `bin`: desc ``). Run-time imported descriptions untouched.
### Deviations
- None. The plan's "36 files" is 36 skills files plus `gen-tools` = 37 changed files.
### Tradeoffs
- Comma as the default mid-sentence substitute vs colon or parens everywhere: comma reads correctly in most of the ~360 sites; a few read as mild comma splices. Chosen over rewording, which would change words beyond the dash.
### Open questions
- None.

### Phase 3 supplement: comma splices
- Walked every site in 72a080e where a dash became a comma and changed 96 that joined two independent clauses: a colon where the second clause explains, a sentence split (capitalizing the next word) where it is a new thought. Three splices inside unquoted frontmatter (create-repo, install-skills, ls-github-repos) got a split, never `: `.
- Left as commas: lists, appositives, participle and fragment bullets, "if ..., do X" conditionals, and ", so/but" clauses.
- Re-checked: `bin/emdash-lint` lists only the two Phase 4 files, the frontmatter-failure set is the same 4, py_compile and `bash -n` clean, `otto lint` exits 0.

### Correction to a doc claim (orchestrator, 2026-12-19)
- The doc's Resolved Decision says the voice-guard case "a judge that throws fails open" failed "on two runs in a row". It did on 2026-12-18 (two runs, 52s each, `timed out after 5000 ms`), and failed again in the Phase 0, 1 and 2 runs, but PASSED in the Phase 3 run on 72a080e. It is intermittent, not deterministic. The decision (gate on `otto lint`, not `otto ci`) stands: the failure is unrelated to this work either way.

## Phase 4: Clean the hook and settings.json
### Design decisions
- `HOME/.claude/hooks/block-draft-pr.sh` (6 sites): header `, PreToolUse guard:`; `PRs: open them`; `draft), only the opening`; two deny strings split into sentences (`draft:false. Open it`, `--draft/-d. Open it`); comment `prefix), so`. Only the dash and adjacent space changed.
- `HOME/.claude/settings.json` (10 sites, exact-string edits, no reformat): colons for explanatory tails, sentence splits where the tail was an imperative, comma for `(config-derived, not a ...)`.
- soft_deny (prod-namespace rule): `k8s namespaces EMDASH scope to this project's...` became `k8s namespaces). Scope to this project's...`. Only the dash changed (plus the capital S the sentence split needs); every word is intact.
### Deviations
- None. Edits were not denied.
### Tradeoffs
- Sentence split for the soft_deny entry vs a colon: the tail is an instruction, not an explanation; a split keeps it a standalone imperative for the classifier.
### Open questions
- None.

## Phase 5: Wire the checker into lint
### Design decisions
- .otto.yml lint: the hand-kept FILES array and its rg block are replaced by a bare `bin/emdash-lint` call under `set -e`, so a non-zero exit (1 or 2) fails the task and the checker's own output names the offenders.
- Comment block and `help:` rewritten to say lint covers every tracked file, cite audit finding M3, and note vendored skills are exempted inside bin/emdash-lint. No line numbers or counts.

### Deviations
- None.

### Tradeoffs
- Bare call vs wrapping it in an if/echo: the checker already prints the offending file and line, so a wrapper would add noise.

### Open questions
- None.

## Implementation audit fold-in (orchestrator, 2026-12-19)

Panel round 1, Mode 2: `~/.cache/review-panel/runs/cb4f96c0/synthesis.md`. Must-fix 1, cheap-win 4, defer 5.

### Design decisions
- Must-fix (`bin/emdash-lint`): `git grep -I` honors `.gitattributes`, so `*.md binary` or `*.md -diff` hid a dash and the checker exited 0. Replaced with `git ls-files -z` for the list and `LC_ALL=C grep -HnIF --color=never` for the search; regular files only (`[ -f ] && [ ! -L ]`); grep's stderr is no longer merged into the hit list. Commit `549c3b3`. Recorded as a Resolved Decision in the doc.
- Cheap win, output depended on `GIT_TRACE` / `grep.column`: gone with the switch to grep; covered by a test case.
- Cheap win, the test failed under `LC_ALL=C` (`$'\u2014'` is not expanded in that locale): the fixture dash is now `printf '\xe2\x80\x94'`. Suite: 15 passed under both the default locale and `LC_ALL=C`.
- Cheap win, the test could write to the real repo through an inherited `GIT_DIR` / `GIT_INDEX_FILE`: those variables are unset at the top, and a failed `mktemp` aborts.
- Cheap win, comma splices left in prose: the 7 confirmed sites plus the `run-via` semicolon fixed in `65a6d1f`.
- Defer, stale check accepted a directory named `SKILL.md`: fixed anyway (`[ ! -f ]`), with a test case.
- Defer, evidence.md cited `:228`, true only at `1bb70e8`: now reads "line 228 as of `1bb70e8`".

### Deviations
- None from the doc after the Architecture and Resolved Decisions update in this fold-in.

### Tradeoffs
- The file list is passed to one `grep` as arguments, not through `xargs`: `xargs` folds grep's "no match" (1) and "error" (2) into one exit 123. The current tree is far below ARG_MAX; revisit only if the repo grows by orders of magnitude.

### Open questions
- None. Disclosed for the record: `71b6467` (Phase 5) was red when committed, because the Phase 3 notes quoted two literal em-dashes that the new lint caught once the notes were tracked. Fixed in `b1e82e0`. The doc said 8 SKILL.md files had a frontmatter dash; 10 were edited (run-via and sys-heat), already disclosed in the Phase 3 notes.
