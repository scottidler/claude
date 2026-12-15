# WHOAMI: basic facts about Scott Idler

Durable, load-bearing facts about me. Read at session start (included from
`CLAUDE.md`). Add to this as you learn more; never guess these, they are facts.

## Devices

- **Phone: Google Pixel (Android).** I hate iOS and would NEVER own an iPhone.
  Do not assume a screenshot is iOS; if you see a phone screenshot, it is my
  Pixel unless I say otherwise.
- **talos (formerly `desk`): RETIRED, being repurposed.** Not a work machine.
  Never name it as a host to check, edit, deploy to, or run anything on.
- **Laptop:** `ltl-7007.lan` (`lappy`/`laptop`), used over Tailscale.
- **ripr:** `ripr.lan` (10.10.10.11). The sb daemon host: runs the borg and
  cortex daemons, deploys with `otto deploy`.

## Identity

- Work: Tatari, `scott.idler@tatari.tv`. Work GitHub org: `tatari-tv`.
- Personal GitHub: `scottidler`. Personal repos are the home persona.
- Repos live at `~/repos/<org|user>/<repo>`.

## Tools & workflow

- Heavy Obsidian user; my second brain runs through `sb` (borg/cortex/oracle),
  vault at `~/repos/scottidler/obsidian/`.
- Vault syncs across machines via **Syncthing**; I also pay for **Obsidian
  Sync** for the phone.
- Dotfiles/config are `manifest`-managed and symlinked from
  `~/repos/scottidler/{dotfiles,claude}/HOME/`.

## Vocabulary

Scott's own shorthand, so an agent stops guessing what these mean.

- **rp**: bare-word shorthand for the review panel: `/plan:review`, which dispatches the `plan:review-panel` agent. No slash, so the `/token` matcher in `inline-skill-tokens.py` cannot catch it (parked non-goal, `docs/design/2026-09-17-dm-resolution-and-pipeline-glue.md:97`).
- **panel**: the `plan:review-panel` agent itself (reached through `/plan:review`), dispatches review rounds against a planning doc, capped mechanically by `panel-round-guard.sh`.
- **rmrf**: `rkvr rmrf`, the archival-then-delete subcommand of the `rkvr` CLI. Archives to a three-week recovery bin before removing; the one for anything not regenerable (see `rules/safety.md`).
- **bkup**: `rkvr bkup`, the archive-without-deleting subcommand of the same `rkvr` CLI. `filter-ref` stages candidates for either `rmrf` or `bkup`.
- **lappy**: the laptop, `ltl-7007.lan`, reached over Tailscale (see Devices above).
- **desk**: the retired machine now named `talos` (see Devices above). "desk" in an older doc or note is history, never a live host.
- **ripr**: the host `ripr.lan`, where the sb daemons run (see Devices above).
- **shipit**: the ungated release path (`bump --gates` says none), run by `/plan:release`: commit locally on main, then run `bump release` inline, which pushes, waits for green CI, tags, and installs. Never handed to the `plan:release-driver` agent; a branch-protected repo goes to plan:release-driver instead. Protected -> release-driver, not protected -> shipit (`~/HALL-OF-SHAME.md`, 2026-10-03).
- **bump**: the `bump` CLI, bumps semantic versions, commits, and tags a git repo; `bump --gates` reports branch-protection status; `bump --no-tag` / `bump --tag-only` split the bump for gated repos.
- **sdv**: the `sdv` CLI, reports a Tatari-hosted site's standard endpoints (`/status`, `/deployed`, `/version`) via `sdv probe`.
- **handoff**: the `handoff` skill (`HOME/.claude/skills/handoff/SKILL.md`), which writes a session handoff and resumes from one. Handoffs live at `docs/handoff/<slug>.md` in the repo being worked, one per work item, with a `Branch: <branch>` line. Writing one never commits it and never creates or switches a branch: it rides in whenever Scott commits the work. `handoff-guard.sh` stats that path and points a new session at it; there is no trigger that can fire a skill, so the hook grounds and the model invokes.
