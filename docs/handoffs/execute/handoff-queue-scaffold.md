---
status: open
priority: 3
needs: [user]
blocked-by: []
written: 2026-10-27
work-model: sonnet
work-effort: high
---

# Handoff: swap the hand-copied queue convention for audit-repo's scaffold

- **Written**: 2026-10-27, from one inbox note of 2026-10-24 by a session
  in the payload repo, landing the work that made the handoff queue a
  scaffold. Re-measured against the repo at `0a5fe3f`; the same triage
  then corrected the hand copy in place (below).
- **Kind**: an edit to CLAUDE.md and to this repo's git hooks, the
  user's call because it adds a hook. The scaffold's templates are
  drafted; how its hook fits this repo is not.

## What the scaffold is

`/audit-repo` step 8 offers a handoff queue as four parts, its
`references/scaffolds.md` giving the order and `assets/scaffolds/` the
templates: a `.claude/rules/handoff-briefs.md` rule on
`docs/handoffs/**` holding the frontmatter keys, a two-line pointer in
root CLAUDE.md, a `lint-briefs` pre-commit hook that runs
`handoff-status.py --check`, and the inbox directory, which exists here
already. This repo's CLAUDE.md § Handoff briefs is a hand copy of the
convention from before it was a scaffold.

**The hand copy is current as of 2026-10-27.** That day's triage
corrected its queue-view command, which named a script path that no
longer exists, and added the optional `work-model` and `work-effort`
keys, both in CLAUDE.md. `--check` found 0 findings that day, so nothing
in the queue has drifted from the copy either.

## The correction: the scaffold's hooks cannot install here

The note expected step 8 to offer the pre-commit baseline (gitleaks and
identity-guard) first, then `lint-briefs`, both as pre-commit framework
config. **pre-commit refuses to install while `core.hooksPath` is
set**: `pre-commit install` printed *Cowardly refusing to install hooks
with `core.hooksPath` set* and exited 1 (pre-commit 4.6.2, a scratch repo,
2026-10-27). This repo arms `.githooks/` through `core.hooksPath`
(CLAUDE.md § Commands), and its hooks already run identity-guard at
pre-commit, commit-msg and pre-push. The finding went to the payload
repo's inbox the same day, for audit-repo.

For the user:

1. **Run the check from `.githooks/pre-commit`**, when a staged path is
   under `docs/handoffs/`, skipping rather than failing where the script
   or `uv` is absent, as the identity-guard call does. The likely choice.
2. **Move to the pre-commit framework** and drop `core.hooksPath`, which
   means re-plumbing the notebook scrubber and all three identity-guard
   stages. Large, for one check.
3. **Keep the hand copy** and no hook, running `--check` by hand as
   CLAUDE.md now says.

Gitleaks is a separate question: nothing here runs it, and
`.githooks/commit-msg` notes that it reads no commit message.

## What the root section keeps

The scaffold's pointer sends a session to the rule, but a `paths:` rule
loads on a Read under `docs/handoffs/`, or on a Write or Edit only once
the file exists, so a session writing a new brief by Write alone never
loads it. The inbox README records a cold session given only a pointer
line inventing its brief's frontmatter, on 2026-09-30, and one given the
full root section writing it correctly. So the pointer must tell a
session to Read the rule before writing a brief, or the keys stay in
root. Keep what is this repo's own in root either way: briefs are
public, so scrub by kind, and `docs/handoffs/execute/README.md`
declares the direction.

## Where it lands

Root CLAUDE.md § Handoff briefs; `.claude/rules/handoff-briefs.md`, new,
from the template; `.githooks/pre-commit` under option 1;
`docs/handoffs/execute/README.md` only if the template's wording is
taken. Delete this brief in the commit that finishes it.

## Not checked

The scaffold's own step 8 was not run here, and whether its rule
template's wording suits a repo with a hook other than `lint-briefs` was
not weighed.

## Re-measure before acting

```bash
git config core.hooksPath    # .githooks on 2026-10-27
ls .pre-commit-config.yaml .claude/rules/ 2>&1    # both absent on 2026-10-27
uv run --no-project ~/.claude/skills/triage-inbox/scripts/handoff-status.py . --check --no-inbox
```
