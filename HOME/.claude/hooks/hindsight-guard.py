#!/usr/bin/env python3
"""hindsight-guard.py: Stop hook that blocks a final reply which says something
was not found, or hands Scott a task, when no Hindsight recall ran that turn.

WHY: 2026-12-29, perf-h2-2026. The model reported goal evidence as "not found"
and handed Scott an AWS login command. The Hindsight work bank held the login
recipe and evidence the reply lacked. Nothing in the setup forced a recall:
hindsight-retain.sh only writes. Scott on a CLAUDE.md line instead: "these are
suggestions. and claude REGULARLY ignores suggestions".

WIRING: registered on Stop in ~/.claude/settings.json. The harness pipes the
stop payload to stdin. Prints {} to let the turn end, or
exits 2 with the reason on stderr to send the model back (the contract
stop-lib.sh documents for the bash guards).

FIRES when BOTH hold:
  1. the final text, outside fenced code, quoted lines and double quotes, carries a claim
       not-found  "Not found: ...", "I couldn't find", "I found no",
                  "no evidence of/for/that", "I don't know"
       hand-off   a `! command` for Scott to run, "run this, then tell me",
                  "tell me when it's done"
  2. no mcp__hindsight-*__recall or __reflect call since Scott's last prompt

STANDS DOWN when stop_hook_active is true (one block per turn, so a dead
Hindsight server cannot trap a session), when the text names hindsight-guard,
and on any unreadable payload or transcript: it fails open.

CLI: hindsight-guard.py --help | --self-test (hindsight-guard-test.sh)
"""
import json
import os
import re
import sys

NOT_FOUND = re.compile(
    r"^\W*not found\b\W*:"
    r"|\bI (?:couldn['’]?t|could not|can['’]?t|cannot|didn['’]?t|did not) find\b"
    # A clean review verdict ("I found no blocker") is a finding, not a gap.
    r"|\bI(?:['’]ve| have)? found (?:nothing\b|no\b(?![^.\n]{0,40}\b(?:blockers?|bugs?|defects?|issues?|problems?|errors?|regressions?)\b))"
    r"|\bno evidence (?:of|for|that|found|on)\b"
    r"|\bI (?:don['’]?t|do not) know\b",
    re.I | re.M,
)
HAND_OFF = re.compile(
    r"`!(?:\s+[a-z~./]|[a-z~/])[^`]*`"
    r"|\brun (?:this|it|these)\b[^.\n]{0,60}\b(?:tell me|let me know)\b"
    r"|\b(?:tell me|let me know) (?:when|once) (?:it['’]?s|it is|you['’]?re|that['’]?s) (?:done|finished|in)\b",
    re.I,
)
RECALL = re.compile(r"^mcp__hindsight-\w+__(?:recall|reflect)$")


def claim(text):
    """Return the first line that makes a claim, or None."""
    text = re.sub(r"^\s*(```|~~~).*?^\s*\1[^\n]*$", "", text, flags=re.S | re.M)
    for line in text.splitlines():
        if line.lstrip().startswith(">"):
            continue
        # A phrase inside double quotes is being cited, not claimed.
        bare = re.sub(r'"[^"]*"|“[^”]*”', '""', line)
        if NOT_FOUND.search(bare) or HAND_OFF.search(bare):
            return line.strip()[:200]
    return None


def is_human_prompt(rec):
    if rec.get("type") != "user" or rec.get("isMeta") or rec.get("isSidechain"):
        return False
    kind = (rec.get("origin") or {}).get("kind")
    if kind:
        return kind == "human"
    content = (rec.get("message") or {}).get("content")
    if isinstance(content, str):
        return not content.lstrip().startswith("<")
    return isinstance(content, list) and not any(
        isinstance(b, dict) and b.get("type") == "tool_result" for b in content
    )


def recalled_this_turn(records):
    """Walk back from the end to Scott's last prompt looking for a recall."""
    for rec in reversed(records):
        if is_human_prompt(rec):
            return False
        content = (rec.get("message") or {}).get("content")
        if rec.get("type") == "assistant" and isinstance(content, list):
            for block in content:
                if (
                    isinstance(block, dict)
                    and block.get("type") == "tool_use"
                    and RECALL.match(block.get("name", ""))
                ):
                    return True
    return False


def load(path):
    records = []
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            try:
                rec = json.loads(line)
            except ValueError:
                continue
            if isinstance(rec, dict):
                records.append(rec)
    return records


def decide(payload):
    text = payload.get("last_assistant_message") or ""
    if payload.get("stop_hook_active") or not text or "hindsight-guard" in text:
        return {}
    line = claim(text)
    if not line:
        return {}
    if recalled_this_turn(load(payload["transcript_path"])):
        return {}
    return {
        "decision": "block",
        "reason": (
            "No Hindsight recall ran this turn, and the reply says something was not found "
            f'or hands Scott a task. Offending line: "{line}". Do this now: load '
            "mcp__hindsight-work__recall and mcp__hindsight-home__recall with ToolSearch, "
            "recall on the exact thing that was missing or handed off, then answer again "
            "with what it returned. If the recall adds nothing, say Hindsight was checked. "
            "If Hindsight is unreachable, say that."
        ),
    }


def main():
    if len(sys.argv) > 1 and sys.argv[1] in ("-h", "--help"):
        print(__doc__)
        return
    if len(sys.argv) > 1 and sys.argv[1] == "--self-test":
        test = os.path.join(os.path.dirname(os.path.realpath(__file__)), "hindsight-guard-test.sh")
        os.execvp("bash", ["bash", test])
    try:
        verdict = decide(json.load(sys.stdin))
    except Exception:  # fail open: a guard bug must never trap a session
        verdict = {}
    if verdict.get("decision") == "block":
        print(verdict["reason"], file=sys.stderr)
        sys.exit(2)
    print("{}")


if __name__ == "__main__":
    main()
