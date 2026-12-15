---
name: docs-panel
description: Run the three installed doc-audit skills (readability, Vale, review-docs) on one markdown doc, get one concise ranked list, and get a fixed copy. Use for "docs panel", "audit and fix this doc", "run the doc skills on this". Dispatches the docs-review-panel agent. For architecture review of a planning doc, use /plan:review.
user-invocable: true
allowed-tools: [Agent, Read, Bash]
---

# Docs Panel

`/docs-panel <path-to-doc> [OPEN: <item>]`

1. Resolve the path. If none was given, ask for it.
2. Dispatch the `docs-review-panel` agent with the absolute path and any `OPEN:` lines, verbatim.
3. Relay its output as returned. Do not summarize or add to it.

The agent writes `<doc>.fixed.md` beside the original and never edits the original. Round 2
and later run only when the caller names open items. Cap is 3 rounds per doc.
