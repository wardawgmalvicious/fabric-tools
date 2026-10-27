---
status: open
priority: 2
needs: []
blocked-by: []
written: 2026-10-27
work-model: sonnet
work-effort: high
---

# Handoff: add a GET-only Fabric REST wrapper an agent can be allowed to run

- **Written**: 2026-10-27, from one inbox note of 2026-10-26 by a session
  in a client Fabric repo whose `scripts/data/` wrappers are copies of
  `local-cli/`. Re-measured against the repo at `0a5fe3f`, which has no
  such wrapper.
- **Kind**: an edit, a new template plus the places that list the
  others. **The script is drafted in full, in the private inbox note**
  `~/handoff-inbox/fabric-tools/2026-10-26-fabric-get-wrapper.md`, kept
  there as its source: it is to be copied byte for byte, so the client
  copy stays a plain copy, and a public brief does not carry a note's
  text. Delete that note, on the user's yes, once this lands.

## Why it exists

**No Claude Code permission rule on `az rest` is safe**, so every Fabric
read an agent makes prompts; the note counted about 40 `az rest --method
get` calls in 50 recent sessions on 2026-10-26. A rule such as
`Bash(az rest --method get *)` fails two ways:

- `az rest` keeps the **last** `--method`, so the rule also approves a
  command that appends `--method post`. Measured here 2026-10-27:
  `az rest --method get --method post` logged `Request method: 'POST'`
  under `--debug`.
- `--resource` attaches the Fabric token to whatever `--url` names, so a
  real GET can still send it to another host.

`fabric-get.sh` is always GET, sends no body and no header but the
bearer, pins the host to `https://api.fabric.microsoft.com/` with the
trailing slash load-bearing, takes one path as its only input, and hands
the token to curl on stdin. A client repo can then allow
`Bash(scripts/data/fabric-get.sh *)`; the header says a flag changing the
method, host or headers would reopen the hole. It also replaces
`{workspace}` from `<ENV>_PBI_WORKSPACE_ID`, the key `dax.sh` and
`report-png.sh` read, takes `-E` for the environment and `-l` to list
workspaces, and accepts a full `continuationUri` back.

## How far it has been checked

- **By the note's session**, in the client repo on 2026-10-26: shellcheck
  clean; a lookalike host, a userinfo host, another host, `--method
  post`, a path with a space or a quote, and two paths each refused with
  exit 1; `-l` listed workspaces; `{workspace}` resolved under the
  default environment and `-E dev`, returning Git status and a typed item
  list; a bad workspace GUID printed Fabric's `BadRequest` and exited 1.
- **Here**, 2026-10-27, on the note's bytes and no tenant: shellcheck
  clean; the same refusals plus `{workspace}` with no `.env` and `-l`
  with a path, 9 cases, each exit 1 before any login; `-h` printed the
  header and exited 0.

## Where it lands

- `local-cli/fabric-get.sh`, new, with mode `100755`: the permission
  rule needs it run directly. The folder is mixed today, with only
  `cosmos.sh` at `100755` (2026-10-27).
- [local-cli/README.md](../../../local-cli/README.md): a Contents row
  beside `dax.sh`, and a short section if the cell cannot carry the
  reason; the audience table; the sentence listing who hands its bearer
  to curl by `--config -`; the copy list; the `-E` sentence; a usage
  section; the list of wrappers near the end.
- `local-cli/.env.sample`: the `PBI_WORKSPACE_ID` comment names
  `fabric-get.sh` among its readers. No new key.
- [CLAUDE.md](../../../CLAUDE.md) § Architecture, the `local-cli/`
  paragraph, which lists every wrapper and its audience.
- The root `README.md` tree.

Delete this brief in the commit that lands it.

## Not checked

This run made no call to a tenant: the success paths, `-l` and
`{workspace}`, stand on the note's run alone.

## Re-measure before acting

```bash
ls ~/handoff-inbox/fabric-tools/2026-10-26-fabric-get-wrapper.md    # present on 2026-10-27
ls local-cli/fabric-get.sh 2>&1    # absent on 2026-10-27
grep -n 'cosmos.sh' README.md CLAUDE.md local-cli/README.md | wc -l    # the places that list wrappers
```
