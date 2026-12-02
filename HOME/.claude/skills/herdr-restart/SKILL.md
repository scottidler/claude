---
name: herdr-restart
description: >
  Restart every Claude agent running in herdr so each picks up a Claude Code update, keeping every
  session and its model. Fire when the user says "restart the agents", "restart herdr agents", "restart
  to update", or shows the "Update installed · Restart to update" banner and wants the herdr panes
  updated. Exits each pane's claude, reads the resume command it prints, and re-runs it in place.
---

# herdr-restart

Restarting a Claude Code agent loses nothing: `claude --resume <id>` reloads the session. On exit, Claude
prints the exact resume command, including the `--model` flag the pane was launched with. This skill reads
that line instead of rebuilding the command.

`herdr` is a zsh function (keychain wrapper), and the panes live in a separate server, so every step runs
through the `herdr` CLI. Use `zsh` for the loops.

## Steps

1. List the agents. Keep only `"agent":"claude"` rows. Note each `pane_id` and `agent_status`.
   - `herdr agent list`
2. Find this session's own pane. Run `herdr pane current` and compare its `agent_session.value` with this
   session's id (`mcp__session__info`). If this session runs inside herdr, leave that pane for last and
   tell the user to restart it by hand: exiting it ends this turn.
3. Stop and ask if any pane has `agent_status` of `working` or `blocked`. `/exit` interrupts a running turn.
4. Exit each pane.
   - `herdr pane send-text <pane> "/exit"`
   - `herdr pane send-keys <pane> enter`
5. Wait about 8 seconds, then read each pane's resume command. The line after `Resume this session with:`
   is the command.
   - `herdr pane read <pane> | grep -A1 "Resume this session with:" | tail -1`
6. If a pane has no resume line, the exit did not finish. Read the pane, report what it shows, and skip it.
7. Run each resume command in its pane.
   - `herdr pane run <pane> "<resume command>"`
8. Wait about 12 seconds, then verify with `herdr agent list`. Each pane needs the same
   `agent_session.value` as before and `agent_status` of `idle`.
9. Report one line per pane: pane id, model flag, status. Say "not verified" for any pane you did not read
   after the restart.

## Gotchas

- Do not run `claude --resume <id>` from memory or from `ps`. Panes started with `--model fable` or
  `--model opus` lose the model without the flag.
- Do not touch non-claude agents in the list (`agent` other than `claude`).
- `herdr pane run` needs the pane at a shell prompt. Step 5's resume line proves it is.
