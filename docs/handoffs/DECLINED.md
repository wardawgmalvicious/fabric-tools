# Declined

Learnings that reached this repo's inbox and were refused. `/triage-inbox`
reads this before it gives a verdict, and is its only writer. Entries
are dated and never corrected in place: a learning that comes back with
new evidence gets a verdict, or a new entry.

## 2026-12-01 — replace this repo's dangling skill junctions with a catalog plugin

- **From**: a note of 2026-11-17, by a session in the user's
  agent-configuration repo.
- **Why not**: every path it touches is ignored here (`.claude/*`, bar
  `settings.json`): the 19 junctions under `.claude/skills/`, all
  dangling on 2026-12-01, and `.claude/settings.local.json`, where the
  plugin would be enabled. No commit can carry it, so it is one-off
  local setup, handed to the user, and its settings half is a kind a
  note can never move. The junctions were removed locally on
  2026-12-01 on the user's yes.
- **Would change it**: the repo choosing to track its skill or plugin
  wiring in `.claude/settings.json`.
