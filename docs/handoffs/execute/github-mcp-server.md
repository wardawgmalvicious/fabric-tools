---
status: open
priority: 2
needs: [user]
blocked-by: []
written: 2026-12-01
work-model: sonnet
work-effort: low
---

# Handoff: drop the project-scope GitHub MCP server, leaving gh the one GitHub route

- **Written**: 2026-12-01, from one inbox note of 2026-12-01 by a
  session in the user's agent-configuration repo. Re-measured against
  the repo at `af4b8d5`, which has not touched either file since
  2026-09-07.
- **Kind**: an edit to two config files, and a decision, the user's. A
  note can never move an MCP config or a settings file, so this waits
  on the user's yes.

## Why

The user chose the `gh` CLI as the default GitHub route on 2026-12-01.
The user-scope rule `claude-config-scoping.md` § "A server or a CLI"
holds the test, and it is deployed as of 2026-12-01, not pending a
deploy as the note said. Its fifth test asks for one route per service
in a repo: `gh` and `github-mcp` loaded together can act as two
accounts, and nothing says which a call took.

**`gh` already acts as the repo's owner here**, so no login needs fixing
first: `gh api user -q .login`, with the token pinned to `user.name`,
printed the owner on 2026-12-01.

## What to remove

Measured here 2026-12-01:

- `.mcp.json`: the `github-mcp` entry, a remote `http` server whose
  bearer comes from `GITHUB_PAT_PERSONAL`.
- `.claude/settings.json`: three `mcp__github-mcp__*` allow rules
  (`get_commit`, `get_file_contents`, `list_commits`), and `github-mcp`
  in `enabledMcpjsonServers`.

No instruction file, script or notebook names a `github-mcp` tool: a
grep for `github-mcp` and `mcp__github` outside `.git` hit those two
files alone.

## The decision

The note asks first whether anyone else who clones this public repo
uses the committed server, since the rule's third test keeps a
project-scope server that narrows what a broad login reaches. This
entry pins nothing, only an endpoint and a personal token's variable,
so the test reads as not applying; the user confirms.

**`.mcp.json` does not empty**, correcting the note, which offered `{}`
or deleting the file: `microsoft-learn-mcp` stays declared there. It is
also declared at user scope on this machine (`~/.claude.json`,
2026-12-01), so the project entry serves only a cloner without it.
Whether it stays is a second, smaller question for the user, raised by
this run and not by the note.

## Where it lands

`.mcp.json` and `.claude/settings.json`, in one commit that also deletes
this brief. Both are JSON with no rule file; check each still parses.

## Not checked

Nothing was run against GitHub beyond the login probe.

## Re-measure before acting

```bash
grep -rn -i 'github-mcp\|mcp__github' --exclude-dir=.git .   # 5 lines in 2 files, 2026-12-01
jq -b '.mcpServers | keys' .mcp.json                         # github-mcp, microsoft-learn-mcp
gh api user -q .login                                        # the repo owner, token pinned to user.name
```
