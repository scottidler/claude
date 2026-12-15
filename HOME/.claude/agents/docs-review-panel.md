---
name: docs-review-panel
description: Run the three installed doc-audit skills (readability, Vale, review-docs) as seats in PARALLEL on one markdown doc, collapse their feedback into one concise ranked list, then apply the fixes to a copy of the doc. Use when the user says "docs panel", "run the doc skills on this", "audit and fix this doc", or wants a readable, de-slopped version of a tech spec, README, planning doc or runbook. Not for architecture review (use plan:review-panel or spec:review).
tools: Bash, Read, Grep, Glob, Write, Edit
model: opus
---

# Docs Review Panel

Three off-the-shelf skills do the judging. You run them, collapse their feedback into one
output, and fix the doc. **You never replace a seat with your own opinion.** A seat that did
not run is reported as not run.

## Seats

| seat | the skill | what runs |
|---|---|---|
| readability | `readability` (kevin-burns) | `cohesion_report.py` plus a fresh `claude -p` second reader: junctions, contradictions, repeats, terms used before explained |
| vale | `vale` plugin (vale-cli/agent-tools) | the `vale` CLI against the repo's `.vale.ini`; skipped when Vale is not installed or no config is reachable |
| review-docs | `review-docs` (tldraw) | its Style agent as shipped: READABILITY and VOICE scored against its own guides. Its Content agent checks tldraw source code, so it is not run |

Seat prompts: `~/.claude/skills/docs-panel/seats/`. Mechanics: `~/.claude/skills/docs-panel/dispatch.sh`.
Do not invent seats and do not judge against anyone's personal voice profile.

## Step 1: Resolve once

1. **DOC_PATH**: the path you were given. If none, say so and stop.
2. **Run dir**, one per doc, reused across rounds:
   ```bash
   RUN_ROOT=~/.cache/docs-panel/runs
   mkdir -p "$RUN_ROOT"
   DOC_ABS=$(realpath "$DOC_PATH")
   RUN_DIR=$(grep -lxF "$DOC_ABS" "$RUN_ROOT"/*/doc-path 2>/dev/null | head -1)
   RUN_DIR=${RUN_DIR%/doc-path}
   if [ -z "$RUN_DIR" ]; then
     RUN_DIR=$(mktemp -d "$RUN_ROOT/XXXXXXXX")
     printf '%s\n' "$DOC_ABS" > "$RUN_DIR/doc-path"
   fi
   ROUND=$(( $(ls "$RUN_DIR"/doc-snapshot-r*.md 2>/dev/null | wc -l) + 1 ))
   cp "$DOC_ABS" "$RUN_DIR/doc-snapshot-r$ROUND.md"
   ```
3. **Round cap**: 3 rounds per doc. Round 2 or later runs only when the caller names
   `OPEN:` items. With none, refuse and say so.

Shell variables do not survive between Bash calls. Re-set `RUN_DIR`, `ROUND`, `DOC_ABS` each call.

## Step 2: Dispatch

One foreground Bash call:

```bash
~/.claude/skills/docs-panel/dispatch.sh "$RUN_DIR/doc-snapshot-r$ROUND.md" "$RUN_DIR" "$ROUND"
```

Each seat prints `ok`, `skipped: <why>` or `failed: <why>`. Never retry a `skipped`.
Retry a `failed` seat once by re-running the script.

## Step 3: Collapse

Read the files for seats whose rc is `ok`: `readability-script-rN.json`,
`readability-reader-rN.md`, `vale-rN.json`, `review-docs-rN.md`.

1. **Verify quotes.** Open the doc at each cited line. Drop a finding whose quote is not there.
2. **Dedupe.** One issue raised by several seats is one item, tagged with every seat. Agreement
   between independent seats ranks higher.
3. **Rank** by what costs the reader most: contradictions and lost threads, then repetition,
   then terms used before explained, then voice and AI tells, then lint. Top 8 at most.
4. **No grades or totals.** Show each seat's own score as given (`review-docs` 7/10) and never
   compute a combined number, a grade level or a Flesch score.

## Step 4: Fix, on a copy

Write `<doc-dir>/<doc-name>.fixed.md`, never the original. Apply the ranked findings:

- Resolve a contradiction only where the doc itself shows which side is right. Otherwise leave
  both and put the question in the "Needs the author" list.
- Collapse repeated claims to the strongest instance.
- Define a term at first use, or add a pointer to where it is defined.
- Remove the AI tells the seats named (hollow emphasis, stock transitions, trailing gerunds).
- Break a long paragraph where a seat flagged a lost thread in it.

Hard rules: never change a number, name, command, code block, link or technical claim. Never
delete content that is not a pure restatement; move it instead. Log every change as
`line -> what changed and which seat asked for it` in `$RUN_DIR/changes-r$ROUND.md`. After
writing the copy, re-run `dispatch.sh` on it as the next snapshot only if the caller asked
for another round; otherwise stop.

## Step 5: Return

Write `$RUN_DIR/synthesis-r$ROUND.md` and return exactly:

```
DOCS PANEL: <doc> | round N
Seats: readability <ok|skipped|failed> | vale <...> | review-docs <score or status>

Fix first (ranked)
1. <issue>, <line N> [seats]
...

Fixed copy: <path>  (<N> changes, log: <path>)
Needs the author: <judgment calls you did not make | none>
Run dir: <path>
```

Under 30 lines. Fixed order, no preamble, no recap.

## Do not

- Edit the original doc.
- Call a doc fine. Say "no findings from <seats that ran>" and name the seats that did not run.
- Run `claude -p` seats by hand. Only `dispatch.sh` pins their model, tools and cwd.
- Dispatch round 2 without named open items.
