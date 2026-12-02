# local-cli/

Local-workstation CLI wrappers for ad-hoc Fabric data exploration. Unlike the notebooks (which run *inside* Fabric), these scripts run on a developer's machine and authenticate via the Azure CLI session — no SAS, no SP, no stored credentials.

These are templates. Copy them into a client repo at `scripts/data/` and use them there.

## Contents

| File | Purpose |
|---|---|
| [sql.sh](sql.sh) | `sqlcmd` wrapper for any AAD-authenticated T-SQL endpoint (see *Supported endpoints* below). Reads named `SQL_ENDPOINT_<NAME>` entries from `.env` (bare host or ADO.NET connection string), then authenticates with the Azure CLI token, running `az login` itself if there isn't a usable one. `-e` picks an endpoint, `-d` overrides the database, `-l` lists what's configured. |
| [lake.sh](lake.sh) | DuckDB wrapper for OneLake Delta tables. Pre-loads the `delta` and `azure` extensions and creates an Azure secret bound to the Azure CLI credential chain, running `az login` itself if there isn't a usable one. |
| [kql.sh](kql.sh) | `curl` + `jq` wrapper around the Kusto query REST API for any AAD-authenticated KQL endpoint — Fabric Eventhouse / KQL database, Azure Data Explorer, Log Analytics ADX proxy. Reads `KUSTO_CLUSTER_URI` and named `KUSTO_DATABASE_<NAME>` entries from `.env`, then authenticates with the Azure CLI token, running `az login` itself if there isn't a usable one. `-e` picks a database entry, `-d` passes a database through raw, `-l` lists what's configured. |
| [dax.sh](dax.sh) | `curl` + `jq` wrapper around the Power BI `executeQueries` REST API — runs DAX against a **published** semantic model and prints the result as a table. Reads `PBI_WORKSPACE_ID` and `PBI_SEMANTIC_MODEL_ID`/`_NAME` from `.env`, then authenticates with the Azure CLI token, running `az login` itself if there isn't a usable one. `-q`/`-i`/stdin take the query, `-m` picks the model by display name or GUID, `-s` runs a canned model-metadata query, `-u` impersonates a user to test RLS, `-l` lists the workspace's models. |
| [fabric-get.sh](fabric-get.sh) | `curl` + `jq` wrapper for one read-only GET on the Fabric REST API, built so a client repo can allow it to an agent by one permission rule, which no rule on `az rest` can safely do (see *why not `az rest`* below). Takes one path relative to `/v1`, or a full `continuationUri` back; any host but `api.fabric.microsoft.com` is refused. `{workspace}` in the path is replaced from `PBI_WORKSPACE_ID`, `-E` picks the environment, `-l` lists the workspaces you can see. Authenticates with the Azure CLI token, running `az login` itself if there isn't a usable one, and prints the response body for `jq`. |
| [report-png.sh](report-png.sh) | `curl` + `jq` wrapper around the Power BI `exportToFile` REST API — renders a **published** report's pages to PNG (or PDF) files server-side, no Power BI Desktop involved. Reads `PBI_WORKSPACE_ID` from `.env`, then authenticates with the Azure CLI token, running `az login` itself if there isn't a usable one. `-r` picks the report by display name or GUID, `-p` a single page, `-f PDF` the format fallback, `-l` lists the workspace's reports. Built as the visual-verification step of an AI-driven report-authoring loop: publish PBIR edits → export PNGs → the agent reviews the rendered pages. |
| [ido.sh](ido.sh) | `curl` + `jq` wrapper around the Infor ION REST IDO API — a read-only probe against a Syteline (CloudSuite Industrial) entity, the interactive half of [integration/nb_syteline_ingest.ipynb](../integration/nb_syteline_ingest.ipynb). Reads ION connection details and `KEY_VAULT_URI` from `.env` and the four ION credentials from Key Vault. With no `-p`/`-f`/`-o` it reconstructs the *registered* request from the notebook's `ingest.Control` table, so a bare `ido.sh <Entity>` is the production read rather than an approximation of it. `-n` caps rows, `-w` windows by change date, `-c` finds which property the IDO is rejecting, `-i` reads the IDO's definition (its key and every property) instead of rows, `-r` emits raw JSON, `-l` lists registered entities. |
| [cosmos.sh](cosmos.sh) | `curl` + `jq` wrapper around the Cosmos DB REST API — a read-only reader of a **live** Cosmos DB in Fabric container: queries, point reads, container listings. Reads named `COSMOS_DATABASE_<NAME>` entries (item display names) from `.env` and looks each item's endpoint up through the Fabric API, then authenticates with the Azure CLI token, running `az login` itself if there isn't a usable one. `-c` picks the container, `-p`/`-P` scope to a partition key, `-k` reads one item by id, `-n` caps the items read, `-t` prints a table, `-r` the raw pages, `-l` lists entries and containers. Prints one JSON document per line and the RU total on stderr. |
| [.env.sample](.env.sample) | Template for the client repo's `.env` — every key the scripts read, with placeholder values. Copied to the **client repo root** (not `scripts/data/`) and filled in. |

### sql.sh — supported endpoints

The wrapper is just a transport: anything `sqlcmd --authentication-method ActiveDirectoryAzCli` can connect to is fair game. That includes:

One script covers all of them deliberately — a Fabric workspace exposes a single SQL host, and the "database" is just the item display name (the same host serves the Warehouse and the Lakehouse SQL endpoint), so per-endpoint-type scripts would be this file with a different `-d`. Multiple endpoints across hosts are handled by named `.env` entries instead (see deployment step 4).

- Fabric SQL Database (`*.database.fabric.microsoft.com`)
- Fabric Warehouse / Lakehouse SQL endpoint (`*.datawarehouse.fabric.microsoft.com`)
- Cosmos DB in Fabric's SQL analytics endpoint, over the item's OneLake
  copy: the same `*.datawarehouse.fabric.microsoft.com` host, the item's
  display name as the database, and `[<item>].[<container>]` as the table,
  with no `dbo`. It counted the same items as the live container on
  2026-10-01, but how far it trails the container has not been measured;
  [cosmos.sh](#cosmossh--the-live-container-and-the-gateway-rule) reads the
  live one.
- Azure SQL Database (`*.database.windows.net`)
- Azure SQL Managed Instance
- Synapse dedicated SQL pool

These wrappers live in `fabric-tools` because Fabric is the primary use case, but Azure SQL DB is a common Fabric mirroring source, so cross-platform usage is expected. T-SQL surface differs by endpoint (Fabric Warehouse has restrictions Azure SQL DB doesn't, and vice versa) — that's a query concern, not a wrapper concern.

### kql.sh — how it works

There is no `sqlcmd` equivalent for Kusto, so `kql.sh` posts to the
cluster's REST endpoints directly with `curl` and formats the JSON response
into a table with `jq`. Management commands (leading dot, e.g.
`.show tables`) are routed to `/v1/rest/mgmt` automatically; everything
else goes to `/v1/rest/query`. A refused query, such as a syntax error or a
table that does not exist, answers HTTP 400 with an `error` object in the
body
([Kusto.Data exceptions](https://learn.microsoft.com/kusto/api/netfx/kusto-data-client-errors)),
and the script prints Kusto's message from it on stderr and exits 1.

A query can also come back with a result and still be wrong, and then the
script exits **3**. Kusto flags such a result beside it rather than
replacing it with an error: a QueryStatus row of Severity 3 (a warning)
or less, or, after a
[partial failure](https://learn.microsoft.com/kusto/concepts/partial-query-failures)
such as a truncated result, an `{"Exceptions": [...]}` object where the
next row belongs. The script still prints what arrived, as a table
without the `Exceptions` object or raw with `-r`, and writes each flag to
stderr as `kusto <severity>: <text>`. Warnings count too: the one that
prompted the check, from a `range` whose `from` was past its `to`,
returned no rows and read *Results may be incorrect or incomplete
(E_INVALIDARG)* (measured against a Fabric Eventhouse, 2026-10-01).

So 0 is a clean result, 3 a flagged one, and any other status means there
is no result: 1 when Kusto refused the query or answered without a result,
or when a login, `.env` entry or query is missing; otherwise the code of
whichever step failed, such as curl's when the request never completed.
Without an `error` object, the answer must still carry a 2xx status and a
`Tables` array. A 401 is why: it is the one error status Kusto does not
promise a JSON body for
([HTTP response](https://learn.microsoft.com/kusto/api/rest/response)),
and with an empty body it would otherwise print nothing and exit 0, as
though the query had matched no rows.

### dax.sh — why executeQueries and not XMLA

`dax.sh` reads the **model**, not the model's sources. The other three wrappers hit the warehouse, the lakehouse files, and the Eventhouse — everything upstream of the semantic layer. This one runs DAX against the published model, so what comes back has already been through the relationships, calculated columns, filter context, and measure logic. That's the number a report will actually show, which is what you want when writing a measure, sanity-checking a total, or deciding whether a column's scale and type suit a format string.

Two documented Microsoft routes into a semantic model were considered and rejected for this shape:

- **[XMLA endpoint](https://learn.microsoft.com/fabric/enterprise/powerbi/service-premium-connect-tools)** — the full-fidelity path (DAX, MDX, DMVs, TMSL, no row caps, refresh, tracing), but clients *"don't communicate directly with the XMLA endpoint"*; they go through the MSOLAP/ADOMD client libraries. A wrapper would need a .NET stack rather than `curl`, and DAX Studio, Tabular Editor and SSMS already occupy that niche. It remains the escape hatch for anything below.
- **[Semantic link / SemPy](https://learn.microsoft.com/fabric/data-science/read-write-power-bi-python)** (`fabric.evaluate_dax`, the `%%dax` magic) — documented as *"supported only within Microsoft Fabric."* It's a notebook library, not a local tool, and it's XMLA underneath anyway. Worth having as a notebook under `utilities/`; not a candidate here.

`executeQueries` is plain HTTP on the same audience `report-png.sh` already uses, so it costs no new toolchain and no new login.

Limits are the price ([API reference](https://learn.microsoft.com/rest/api/power-bi/datasets/execute-queries-in-group)): one query per call and one result table per query (`DEFINE MEASURE … EVALUATE …` is fine, two `EVALUATE`s aren't); 100,000 rows or 1,000,000 values, whichever comes first, and 15 MB; 120 requests/minute/user. Two service-side prerequisites, both one-time: the tenant setting **Dataset Execute Queries REST API** (Integration settings) and Build permission on the model. Models hosted in or live-connected to Azure Analysis Services aren't supported.

As with `kql.sh`, a bad query is a real HTTP 400 — but a query that *ran* and then blew a service limit comes back **200 with the error in the body**, so the script checks both channels.

`-s tables|columns|measures|relationships` runs a canned `INFO.VIEW.*` query projected down to the columns worth reading in a terminal — `-s columns` gives table/column/data type/summarize-by across the whole model, which is the fastest answer to "what exists and how is it typed". Note a doc-vs-reality gap here: the executeQueries reference lists INFO functions as unsupported on this endpoint, but that sentence is stale — `INFO.VIEW.*` queries are accepted and return normally (verified against a Direct Lake model on a Fabric capacity). The real constraint is permissions: INFO functions need semantic model admin rights, and `INFO.VIEW.*` blanks `[Expression]` for users without write permission — a measures listing with empty formulas means read-only access, not an empty model. If `-s` does fail, suspect permissions before support, and fall back to the Fabric `getDefinition` (TMDL) route.

### fabric-get.sh — why not `az rest`

**No Claude Code permission rule on `az rest` is safe**, so every Fabric
read an agent makes through it prompts. A rule such as
`Bash(az rest --method get *)` fails two ways:

- `az rest` keeps the **last** `--method` it is given, so the rule also
  approves a command that appends `--method post`:
  `az rest --method get --method post` logged `Request method: 'POST'`
  under `--debug` (measured 2026-10-27).
- `--resource` attaches the Fabric token to whatever `--url` names, so
  even a real GET can send that token to another host.

`fabric-get.sh` closes both. The method is always GET, with no body and
no header but the bearer; the host is pinned to
`https://api.fabric.microsoft.com/`, and the trailing slash is
load-bearing, since without it `…microsoft.com.example.com` and
`…microsoft.com@host` would pass; the only input is one path; and the
token reaches `curl` on stdin. A client repo can then allow
`Bash(scripts/data/fabric-get.sh *)` in its `.claude/settings.json`.
**Keep it that narrow**: a flag that changes the method, the host or the
headers reopens the hole, as the script's header says. Writes stay on
`az rest`, where they prompt.

How far this has been checked: in a client repo on 2026-10-26, `-l`
listed workspaces, and `{workspace}` resolved under the default
environment and `-E dev`, returning Git status and a typed item list; a
bad workspace GUID printed Fabric's `BadRequest` and exited 1. Here, with
no tenant, shellcheck passes and nine inputs are refused with exit 1
before any login: a lookalike host, a userinfo host, another host,
`--method post`, a path with a space, one with a quote, two paths,
`{workspace}` with no `.env`, and `-l` with a path (2026-12-01).

### ido.sh — the registered request, not an approximation of it

The odd one out: every other wrapper here queries a Microsoft endpoint, and this one queries a customer's ERP. It exists because a metadata-driven ingest notebook's *read* side has no interactive equivalent — every question about what the source actually returns ("does this IDO expose that property", "what shape is that date", "does the filter match anything") otherwise costs a notebook edit, a run, and a log read.

What makes it worth more than a `curl` wrapper is that it rebuilds the request the pipeline actually issues. With no `-p`/`-f`/`-o`, the properties, filter and orderBy come from the entity's row in `ingest.Control` — the same control table the notebook reads — so a registration that has drifted from the live IDO fails *here*, in seconds, the way it would fail the run. The properties are derived from the `FieldMap`'s **sources**, not its field list: the set asked of the IDO is the sorted, deduplicated `Name` across every `P(Name)`, so a field built only from literals adds a column and asks the ERP for nothing.

That matters because of a failure mode with no error anywhere on the path: a malformed source is silently a literal. `P(Item` or a bare `Item` is rejected by nothing — not the registration proc, not the notebook's own parse — and the column then carries that same text on every row while the property is never requested. The table fills successfully with the wrong data. `ido.sh -r <Entity>` shows what actually came back, which is the only place that shows up.

Three ION-specific traps the script handles, all of which cost real debugging time to find:

- **A rejected load answers HTTP 200.** Mongoose reports a bad property, a malformed filter and an unknown IDO alike as `200` with `Items` null and the reason in `Message`. The status code cannot be the test, so the script inspects the payload and exits non-zero with the ERP's own message. `-c` then adds the properties back one at a time until the load flips, naming the offender.
- **The response carries more than it was asked for.** Rows can come back with properties in no `FieldMap` — an `_ItemId` is the common one. A notebook reading the `P(...)` sources and nothing else never notices, but it surprises anyone diffing a raw response against a registration.
- **Change timestamps are server-local, not UTC.** `-w` converts before building the window clause, and `SYTELINE_TIMEZONE` is required with no default — a wrong guess produces a filter that looks correct and silently matches the wrong window. The conversion runs in Python rather than `date` because a Windows box has no IANA tzdata, so `TZ=America/… date` quietly answers in GMT and would produce exactly that filter.

`-i` reads the IDO's definition instead of its rows: its key, and every
property it exposes with data type, domain and length, from Mongoose's
`ido/info` endpoint. That answers the question behind any registration
change, what else this IDO could send, and a load cannot answer it:
`properties=*` can run past two minutes, or be rejected outright by an IDO
that binds a property to a missing table. `-i` loads nothing and answers in
seconds. The `Registered` column marks what the entity's `ingest.Control`
row requests, read through the same live lookup as a load, and the summary
names any requested property the IDO no longer exposes, which is `-c`'s
answer in one call. An unregistered IDO prints with nothing marked.

Compare the key `-i` reports with the key the downstream merge dedups on.
Stock `SLJobs` keys on `Job + Suffix`, and a merge keyed on `Job` alone
keeps one row per job number wherever a suffix splits it, with no error
anywhere. The info endpoint shares the load's first trap, answering an
unknown IDO with `200` and the reason in `Message`. `ReadOnly` does not
separate derived properties from stored ones, so the table does not claim
to (measured 2026-09-27).

`-E`/`-e` pick which SQL endpoint the *registration* is read from, nothing more. There is typically one ION tenant behind every Fabric stage, so the rows come from the same ERP whichever environment is active — the flag changes where the request is looked up, never which system is asked.

The control lookup shells out to `sql.sh` rather than reimplementing the `SQL_ENDPOINT_<NAME>` convention, so the bash scripts share one reader of it; the only other is git-sync's deploy report, in PowerShell ([parity table](../git-sync/warehouse-checks.md#one-env-convention-two-readers)). Copy both, or pass `-p` to skip the lookup entirely and probe an unregistered IDO.

### cosmos.sh — the live container, and the gateway rule

Cosmos DB in Fabric has no `sqlcmd`-style client and needs none. Fabric
serves Gateway mode only, and Gateway mode is the documented Cosmos DB REST
API over HTTPS, so `cosmos.sh` is `kql.sh`'s shape: `curl` and `jq`, an
Azure CLI token, no SDK. Three things differ from the other REST wrappers.
The token goes in Cosmos's own `Authorization` form,
`type=aad&ver=1.0&sig=<token>` URL-encoded, not as a bearer. Every request
carries `x-ms-date` and `x-ms-version`. And errors are real HTTP statuses,
where `kql.sh` must also read a 200's body for the warnings and partial
failures Kusto reports there.

**The endpoint is looked up by name on every run.** An entry holds the
item's display name, which is also its database name, and the Fabric API
supplies the host. The host carries the item's GUID, so stored in `.env` it
would need an `<ENV>_` line per stage, and a stale one would read the
previous stage's database without complaint. The lookup costs a second
audience, a Viewer role on the workspace and time: on Windows on
2026-10-01 a run took 15 to 28 seconds through it and 7 to 15 without.
`-H <host>` skips it, for a caller with only the item's Read permission
or a run that should not wait. Fabric hands the host back as
a URL (`https://<item-id>.z<xy>.sql.cosmos.fabric.microsoft.com`) although
its REST reference shows a bare host, so the script takes either.

**The gateway refuses some queries across partitions, and the script does
not merge.** TOP, ORDER BY, OFFSET LIMIT, aggregates, DISTINCT and GROUP BY
come back `400`, *The provided cross partition query can not be directly
served by the gateway*, and on 2026-10-01 they did so on a container with a
single partition key range. An SDK fetches a query plan, runs it per range
and merges the results. `cosmos.sh` never merges: TOP per range overruns
its limit, and an AVG or a GROUP BY does not add up, so the output would
look right and be wrong. On that 400 it reads the container's partition
key ranges instead. With one, that range is the whole container, so it
re-runs the query on it and says so on stderr. With more, it fails and
names the ways out: `-p` for one partition key value, or `sql.sh` for the
whole container. The ranges are read again on every such run, so a
container that splits makes it fail loudly rather than go quietly wrong.

**Aggregates over a whole container belong on `sql.sh`.** The item's
OneLake copy has a SQL analytics endpoint (see
[supported endpoints](#sqlsh--supported-endpoints)), and `cosmos.sh` is the
operational reader: the live container, by key, at request-unit cost. Every
run prints its RU total on stderr, and a point read (`-k`, with its
partition key) is the cheapest read there is. The total covers every
request the run made, so leaving `-c` off adds the listing that finds the
one container: on 2026-10-01 a point read of a 10 KB item cost 1.33 RU, and
the listing 2.00 more.

Items are nested JSON rather than rows, so each prints as one compact line
that pipes into `jq` or `grep`; `-t` makes a table, which suits only a flat
projection, and `-r` prints the raw response pages. Results arrive in pages
and print as they come: `-n` caps the items read, 100 by default, and
`-n 0` follows every page. A request that fails with a transient status
is retried, up to four attempts in all, waiting as long as a 429 asks;
`COSMOS_RETRY_STATUS` in the script lists the statuses and why each. A
page that still fails ends the run with exit 1, and stderr says the items
already printed are only part of the answer.

`-p` sends the partition key as a string, and Cosmos compares typed
values, so a number, a boolean or a hierarchical key takes `-P` with a
JSON array (`-P '[5]'`).

Read-only by construction, like `ido.sh`: the only verbs are `GET` and the
query `POST`.

How far this has been checked: every request shape was probed live on
2026-10-01 against a portal sample container with one partition key range,
and later that day the script ran end to end against such a container:
`-l`, paging, the gateway refusal and the single-range re-run (COUNT,
DISTINCT, GROUP BY, TOP with ORDER BY), `-p`, `-k`, `-P`, `-H`, non-ASCII
text and the error paths. Forced into five-item pages, re-run answers
spanning several came back exact too: DISTINCT and GROUP BY over 4 pages,
ORDER BY over 167. Those pages were cut by item count; a container big
enough for Cosmos to cut a scan on time or throughput has not been tried.
Retries ran live against failures injected into real answers: a page
retried after a 503 or a 429 resumed exactly where it stopped, and four
500s in a row gave up as designed. It also runs against a local mock of
both APIs, real `curl` included. Not yet seen live: a container with
several ranges, a typed or hierarchical partition key, an expired token, a
service principal, and macOS or Linux.

## Required CLI tools

Install once per workstation:

```powershell
winget install Microsoft.Sqlcmd     # modern Go-based sqlcmd (not the legacy ODBC tool)
winget install DuckDB.cli           # duckdb on PATH
winget install Microsoft.AzureCLI   # provides `az login` and credential chain
winget install jqlang.jq            # jq 1.7+, used by every curl-based script (curl ships with Windows)
```

> Verify the `Microsoft.Sqlcmd` package id with `winget search sqlcmd` if the install fails — Microsoft has historically shipped sqlcmd under a few different package names.

## Auth model

All scripts piggyback on your Azure CLI session. Each needs a token for a *different* audience:

| Script | Token audience | How it gets one |
|---|---|---|
| `sql.sh` | `https://database.windows.net/` | passes `--authentication-method ActiveDirectoryAzCli` to sqlcmd, which reads the cached `az` session |
| `kql.sh` | the cluster URI itself (not a fixed resource string) | `az account get-access-token --resource <cluster-uri>` |
| `lake.sh` | `https://storage.azure.com/` | DuckDB secret with `PROVIDER credential_chain, CHAIN 'cli'` |
| `report-png.sh` | `https://analysis.windows.net/powerbi/api` | `az account get-access-token --resource <audience>` |
| `dax.sh` | `https://analysis.windows.net/powerbi/api` | `az account get-access-token --resource <audience>` |
| `fabric-get.sh` | `https://api.fabric.microsoft.com` | `az account get-access-token --resource <audience>` |
| `ido.sh` | `https://vault.azure.net` (plus `https://database.windows.net/` via `sql.sh` for the control lookup) | `az account get-access-token --resource <audience>`; the Azure token only *fetches* the ION credentials, which mint a separate ION bearer |
| `cosmos.sh` | `https://cosmos.azure.com` (plus `https://api.fabric.microsoft.com` for the endpoint lookup) | `az account get-access-token --resource <audience>`, sent in Cosmos's `type=aad` `Authorization` form rather than as a bearer |

No SAS keys, no service principal secrets, no connection-string passwords.

`ido.sh` is the one script with a credential that is not an Azure token — the ERP's own OAuth2 service-account keys. They are never stored locally: the Azure CLI session reads them from Key Vault at run time, they reach `curl` on stdin rather than through argv (a process list is world-readable), and the variables holding them are unset as soon as they are spent.

The Azure bearers take the same route: `kql.sh`, `dax.sh`,
`fabric-get.sh`, `report-png.sh` and `cosmos.sh` hand theirs to `curl`
in a `--config -` block on stdin, along with any request body, so no
token appears in a process list or in a log of process starts.

### All of them log you in automatically

Each probes for a token against its own audience before doing any work, and if the cached session can't produce one it starts an interactive login:

```bash
az login --allow-no-subscriptions --scope <audience>/.default
```

So there is nothing to run first — invoke the script and answer the browser prompt if it appears. This matters most when an AI coding tool drives the script: without the probe, the failure surfaces as sqlcmd's generic login error, a bare `ERROR: Please run 'az login'`, or (for `lake.sh`) an opaque DuckDB failure part-way through a query — none of which a tool can act on.

`lake.sh` is the case the probe helps most: DuckDB fetches the token internally through the credential chain, so there is no exit code to react to and a bad session fails deep inside the query rather than up front.

Two details of that command are deliberate:

- **`--allow-no-subscriptions`** — a Fabric-only tenant has no Azure subscription attached, and without the flag `az login` fails with *No subscriptions found* before minting anything. The tokens these scripts need are tenant-scoped, so nothing is lost by allowing it.
- **`--scope <audience>/.default`** — the audience is requested explicitly rather than relying on a default ARM-scoped login, which is what makes the Conditional Access case below work rather than 401.

The probe asks for the specific audience rather than checking `az account show`, because under Conditional Access a session can be valid while still unable to mint a token for the target — `az account show` succeeds and the query still fails.

`cosmos.sh` needs two audiences, and each `az` call is a Python start-up
(about 2.8 s on Windows, measured 2026-10-01), so it drops the separate
probe: it mints each token and treats a failure as the probe, and it mints
the Cosmos token in the background while the Fabric lookup runs.

Knobs, both optional:

- `AZURE_TENANT_ID` — passed as `--tenant`. Read from the environment first, then from `.env`. Only needed for an account that is a guest in more than one tenant, where an unqualified login lands in the home tenant and mints a token the endpoint rejects. (`lake.sh` reads nothing else from `.env` and runs fine without one.)
- `SKIP_AZ_LOGIN=1` in the environment — suppresses the login prompt and lets the underlying tool fail with its own error. For CI, or a headless box where an interactive login would hang.

On a headless box, log in once by hand instead and the probe will pass from then on — one login per audience you use:

```bash
az login --use-device-code --allow-no-subscriptions --scope https://database.windows.net/.default
az login --use-device-code --allow-no-subscriptions --scope https://storage.azure.com/.default
az login --use-device-code --allow-no-subscriptions --scope "https://<cluster>.<region>.kusto.fabric.microsoft.com/.default"
az login --use-device-code --allow-no-subscriptions --scope "https://analysis.windows.net/powerbi/api/.default"
az login --use-device-code --allow-no-subscriptions --scope https://vault.azure.net/.default
az login --use-device-code --allow-no-subscriptions --scope https://cosmos.azure.com/.default
az login --use-device-code --allow-no-subscriptions --scope https://api.fabric.microsoft.com/.default
```

## Deployment into a client repo

1. Copy the files into the client repo:

   ```
   <client-repo>/scripts/data/sql.sh
   <client-repo>/scripts/data/lake.sh
   <client-repo>/scripts/data/kql.sh
   <client-repo>/scripts/data/report-png.sh
   <client-repo>/scripts/data/dax.sh
   <client-repo>/scripts/data/fabric-get.sh
   <client-repo>/scripts/data/ido.sh          # only for a Syteline/ION source; needs sql.sh beside it
   <client-repo>/scripts/data/cosmos.sh       # only for a Cosmos DB in Fabric item
   ```

   (All scripts assume this exact two-deep location — they resolve the repo root via `SCRIPT_DIR/../..` to find `.env`.)

2. Make them executable: `chmod +x scripts/data/*.sh` (no-op on Windows but matters if anyone clones on macOS/Linux).

3. Copy [.env.sample](.env.sample) to the **client repo root** as `.env` and fill in the values (per-key details in the next two steps). The scripts resolve `.env` two levels above `scripts/data/`, so the repo root is the one location that works. Check the client repo's `.gitignore` covers `.env` — the sample is committable, the filled-in copy never is.

4. For `sql.sh`, define one `SQL_ENDPOINT_<NAME>` entry per endpoint (name them whatever you like):

   ```env
   SQL_ENDPOINT_WAREHOUSE=<xxx>.datawarehouse.fabric.microsoft.com/<WarehouseName>
   SQL_ENDPOINT_LAKEHOUSE=<xxx>.datawarehouse.fabric.microsoft.com/<LakehouseName>
   SQL_ENDPOINT_DATABASE=Server=tcp:<server>.database.windows.net,1433;Initial Catalog=<database>;Encrypt=True;
   ```

   Both value shapes are accepted because the portal hands out both: Fabric Warehouse / Lakehouse SQL endpoint gives a bare host with no database — the database is the **item display name**, which the portal never puts in the string, so append it yourself as `<host>/<database>` (or pass `-d` at run time). Fabric SQL Database and Azure SQL give a full ADO.NET string; only `Server=` and `Initial Catalog=`/`Database=` are parsed, the rest is ignored. `SQL_ENDPOINT_DEFAULT` names the endpoint used when `-e` isn't passed; with exactly one endpoint defined it's optional. `sql.sh -l` lists what's configured.

5. **If the client repo already has a legacy `SQL_CONNECTION_STRING`**, it still works — the script falls back to it with a note on stderr suggesting the rename. Rename it to `SQL_ENDPOINT_<NAME>` when you want more than one endpoint.

   **Multi-environment repos** (dev/test/prod workspaces behind deployment pipelines): prefix any connection key with an environment name and pick the environment per run:

   ```env
   ENV_DEFAULT=DEV
   DEV_SQL_ENDPOINT_WAREHOUSE=<xxx>.datawarehouse.fabric.microsoft.com/<WarehouseName>
   PROD_SQL_ENDPOINT_WAREHOUSE=<yyy>.datawarehouse.fabric.microsoft.com/<WarehouseName>
   DEV_KUSTO_CLUSTER_URI=https://<cluster-d>.<region>.kusto.fabric.microsoft.com
   PROD_KUSTO_CLUSTER_URI=https://<cluster-p>.<region>.kusto.fabric.microsoft.com
   KUSTO_DATABASE_NAME_1=<KqlDatabaseName>
   KUSTO_DATABASE_DEFAULT=NAME_1
   DEV_PBI_WORKSPACE_ID=<workspace-guid>
   PBI_SEMANTIC_MODEL_NAME=<SemanticModelName>
   ```

   The environment is chosen by `-E <env>` on `sql.sh` / `kql.sh` / `report-png.sh` / `dax.sh` / `fabric-get.sh` / `cosmos.sh`, else the `FAB_ENV` environment variable, else `ENV_DEFAULT` in `.env`; with none of the three set only bare keys are read (single-environment behavior, fully backward compatible). Lookup is `<ENV>_<KEY>` first, bare `<KEY>` as fallback — deployment pipelines keep item *display names* identical across stages, so typically only hosts, cluster URIs, and workspace GUIDs get prefixed while name-valued keys (`KUSTO_DATABASE_<NAME>` entries, the `/<database>` suffix inside each endpoint value) are written once. Environment names are alphanumeric only (no underscores — the key parse would be ambiguous). Point `ENV_DEFAULT` at the safe environment so reaching prod always takes an explicit `-E prod`. `lake.sh` has no environment flag — its connection details are inline in each ABFSS URL. `kql.sh` additionally accepts `-e <name>` to pick another database on the same cluster (a logging database beside the operational one), and `-d <database>` to pass one through without an entry.

6. For `kql.sh`, fill in the cluster URI and one entry per KQL database:

   ```env
   KUSTO_CLUSTER_URI=https://<cluster>.<region>.kusto.fabric.microsoft.com
   KUSTO_DATABASE_NAME_1=<KqlDatabaseName>
   KUSTO_DATABASE_NAME_2=<KqlDatabaseName>
   KUSTO_DATABASE_DEFAULT=NAME_1
   ```

   The Query URI is on the KQL database's detail page in the Fabric portal (or the ADX cluster overview blade). Entry values take the database display name; the item GUID also works.

   **One Eventhouse exposes one query URI, shared by every KQL database under it** — so a second database isn't a second endpoint, it's another name against the same host. That's the shape `SQL_ENDPOINT_<NAME>` already solves, so `kql.sh` uses the same mechanism rather than a second one: name the entries, pick one per run with `-e`, list them with `-l`. Names are yours to choose (`NAME_1`/`NAME_2` above are illustrative, exactly like `WAREHOUSE`/`LAKEHOUSE`); `KUSTO_DATABASE_DEFAULT` picks the one used when `-e` is omitted, and is optional with exactly one entry defined.

   The original single-slot `KUSTO_DATABASE` is still read, so an existing `.env` needs no edit. It also still *wins* over an auto-picked sole named entry — deliberately, so a repo that adds one named extra beside an existing `KUSTO_DATABASE` keeps resolving to `KUSTO_DATABASE` instead of silently switching. `-d <database>` is unchanged too: it bypasses `.env` entirely and passes the value straight through, for a one-off database with no entry.

7. `lake.sh` takes no connection details from `.env` — workspace, lakehouse, schema, and table go inline in each ABFSS URL. The only key it reads is the optional `AZURE_TENANT_ID`, and it runs fine with no `.env` at all.

8. For `report-png.sh` **and `dax.sh`**, fill in the workspace GUID (from the workspace URL — `app.powerbi.com/groups/<GUID>/...`). Both scripts read the same key, so define it once; `fabric-get.sh` reads it too, for a path's `{workspace}`:

   ```env
   PBI_WORKSPACE_ID=<workspace-guid>
   ```

   The report itself is picked per run with `-r <display-name-or-guid>` (`-l` lists what's in the workspace). Two service-side prerequisites, both one-time: the workspace must be on a Fabric/Premium capacity, and PNG export needs the tenant setting **"Export reports as image files"** enabled (off by default — until then `-f PDF` works, as PDF export is on by default).

9. For `dax.sh`, optionally name the semantic model it queries when `-m` isn't passed:

   ```env
   PBI_SEMANTIC_MODEL_NAME=<SemanticModelName>
   ```

   …or `PBI_SEMANTIC_MODEL_ID=<guid>` if you'd rather pin the GUID; `_ID` wins when both are set. `dax.sh -l` lists what's in the workspace, and leaving both out means every call needs `-m`. One service-side prerequisite: the tenant setting **"Dataset Execute Queries REST API"** (Integration settings) must be enabled, and the caller needs Build permission on the model.

   **The `_ID`/`_NAME` suffix is a rule, not a label.** A GUID is stage-specific, so an `_ID` key must carry an `<ENV>_` prefix; a display name survives dev/test/prod promotion unchanged, so a `_NAME` key is written once, bare. That is why the suffix belongs in the key: it tells the next person whether to prefix it. Prefer names where a script accepts them — they keep `.env` reviewable (a GUID diff tells you nothing about what it points at), and a wrong name fails loudly with "not found" where a stale GUID silently queries the previous target. Reach for a GUID where one is required (`PBI_WORKSPACE_ID`) or where two items share a display name. `dax.sh` warns on stderr if a value lands in the key of the wrong type, since that means the prefix rule is being applied to the wrong thing.

10. For `cosmos.sh`, add one entry per Cosmos DB item, valued with the
    item's display name:

    ```env
    COSMOS_DATABASE_MAIN=<CosmosDbItemName>
    COSMOS_DATABASE_DEFAULT=MAIN
    ```

    The display name is also the database name: Fabric sets one from the
    other at creation, makes it read-only, and does not rename the item,
    so an entry is written once, bare, like any name-valued key. The
    endpoint is looked up in `PBI_WORKSPACE_ID`'s workspace, which suits
    items that sit beside the reports; set `COSMOS_WORKSPACE_ID` when they
    live elsewhere. Either is `<ENV>_`-prefixed per stage, and `-w` passes
    another workspace for one run. `cosmos.sh -l` lists the entries and the
    resolved database's containers with their partition key paths, or,
    with no entry yet, the workspace's Cosmos DB items. Reading needs the
    item's Read permission, and the lookup a Viewer role on the workspace;
    `-H <host>` with `-d <ItemName>` skips the lookup and needs no `.env`.

11. **Optional: tell the repo's AI tools the wrappers exist.** Drop the [snippet below](#ai-tool-instruction-snippet) into whichever instruction file your AI tool of choice reads. The same markdown content works for all of them.

   | Tool | File path |
   | --- | --- |
   | Claude Code | `<client-repo>/CLAUDE.md` |
   | GitHub Copilot (in-IDE: VS Code, JetBrains, Visual Studio) | `<client-repo>/.github/copilot-instructions.md` |
   | OpenAI Codex CLI / Cursor / Aider / GitHub Copilot coding agent / many others | `<client-repo>/AGENTS.md` (repo root) |

   `AGENTS.md` is an open cross-tool convention adopted by Codex, Cursor, Aider, Devin, Junie, Zed, Warp, the GitHub Copilot coding agent, and others — see [agents.md](https://agents.md). Note that GitHub Copilot reads `.github/copilot-instructions.md` for in-IDE completions but its coding-agent variant also reads `AGENTS.md`. If you only want one file, `AGENTS.md` has the broadest reach.

## Usage

### sql.sh

```bash
# One-shot query against the default endpoint
scripts/data/sql.sh -Q "SELECT TOP 5 * FROM <schema>.<Table>"

# Pick a named endpoint from .env
scripts/data/sql.sh -e database -Q "SELECT 1"

# Pick an environment (multi-env .env; defaults to ENV_DEFAULT / FAB_ENV)
scripts/data/sql.sh -E prod -Q "SELECT 1"

# Same host, different item (e.g. the Lakehouse SQL endpoint on a Fabric host)
scripts/data/sql.sh -d <LakehouseName> -Q "SELECT 1"

# List configured endpoints (* marks the default)
scripts/data/sql.sh -l

# Run a .sql file
scripts/data/sql.sh -i path/to/script.sql

# Pipe from stdin
echo "SELECT 1" | scripts/data/sql.sh

# Any other flags are passed through to sqlcmd
scripts/data/sql.sh -Q "SELECT @@VERSION" -h -1 -W
```

`-e`/`-d`/`-l` are consumed by the wrapper; everything else goes straight to sqlcmd. `-d` keeps sqlcmd's own meaning (database), so there is nothing new to remember.

### lake.sh

```bash
# One-shot query against a OneLake Delta table
scripts/data/lake.sh -c "SELECT COUNT(*) FROM delta_scan('abfss://<workspace>@onelake.dfs.fabric.microsoft.com/<lakehouse>.Lakehouse/Tables/<schema>/<table>')"

# Interactive REPL — extensions and azure secret are already loaded
scripts/data/lake.sh
```

### kql.sh

```bash
# One-shot query
scripts/data/kql.sh -q "<Table> | count"

# Run a .kql file
scripts/data/kql.sh -i path/to/query.kql

# Pipe from stdin
echo "<Table> | take 5" | scripts/data/kql.sh

# Pick a named database entry from .env (* marks the default in -l)
scripts/data/kql.sh -e name_2 -q "<Table> | count"
scripts/data/kql.sh -l

# -d passes a database name/GUID straight through, no .env entry needed
scripts/data/kql.sh -d <OtherKqlDatabase> -q "<Table> | count"

# Management commands (leading dot) route to /v1/rest/mgmt automatically
scripts/data/kql.sh -q ".show tables"

# -r emits the raw Kusto JSON response instead of a table, for piping to jq
scripts/data/kql.sh -r -q "<Table> | take 1" | jq '.Tables[0].Rows'
```

### dax.sh

```bash
# One-shot DAX against the default model
scripts/data/dax.sh -q "EVALUATE TOPN ( 5, 'Sales' )"

# Evaluate a measure — the model's answer, not the source table's
scripts/data/dax.sh -q 'EVALUATE ROW ( "Total", [Total Sales] )'

# Test a measure before it exists in the model
scripts/data/dax.sh -q 'DEFINE MEASURE Sales[Margin %] = DIVIDE ( [Profit], [Revenue] )
EVALUATE SUMMARIZECOLUMNS ( Date[Year], "Margin %", [Margin %] )'

# What exists and how is it typed (canned INFO.VIEW queries)
scripts/data/dax.sh -s tables
scripts/data/dax.sh -s columns | grep -i amount
scripts/data/dax.sh -s measures
scripts/data/dax.sh -s relationships

# Pick a model / environment / another workspace
scripts/data/dax.sh -m "Sales Model" -q "EVALUATE INFO.VIEW.TABLES()"
scripts/data/dax.sh -E prod -q "EVALUATE ROW ( \"n\", COUNTROWS ( 'Sales' ) )"
scripts/data/dax.sh -l                       # list the workspace's models

# Run a .dax file, or pipe from stdin
scripts/data/dax.sh -i path/to/query.dax
echo 'EVALUATE ROW ( "n", 1 )' | scripts/data/dax.sh

# Impersonate a user to check an RLS role while authoring it
scripts/data/dax.sh -u analyst@contoso.com -q 'EVALUATE ROW ( "n", [Total Sales] )'

# -r emits the raw JSON response instead of a table, for piping to jq
scripts/data/dax.sh -r -q "EVALUATE INFO.VIEW.MEASURES()" | jq '.results[0].tables[0].rows'
```

Rows come back keyed by fully-qualified column name (`Sales[Amount]`), which is what the table header shows. The request always sets `includeNulls: true` — with it off the API omits null-valued keys from a row object, so rows in one result carry different key sets and the columns silently misalign; blanks render as empty cells instead.

### fabric-get.sh

```bash
# The workspaces you can see (id, type, name)
scripts/data/fabric-get.sh -l

# Items in this environment's workspace, by type
scripts/data/fabric-get.sh 'workspaces/{workspace}/items?type=DataPipeline' | jq -r '.value[].displayName'

# Another environment's workspace: its Git status
scripts/data/fabric-get.sh -E dev 'workspaces/{workspace}/git/status'

# Any GET path, with or without the leading /v1
scripts/data/fabric-get.sh /v1/workspaces/<guid>/items/<guid>/jobs/instances

# The next page of a list: pass its continuationUri straight back
scripts/data/fabric-get.sh "$(scripts/data/fabric-get.sh workspaces | jq -r '.continuationUri // empty')"
```

A non-2xx answer prints Fabric's `errorCode: message` on stderr and
exits 1. To let an agent run it unprompted, allow
`Bash(scripts/data/fabric-get.sh *)` in the client repo's
`.claude/settings.json`; see
[why not `az rest`](#fabric-getsh--why-not-az-rest).

### report-png.sh

```bash
# List reports in the configured workspace (id + name)
scripts/data/report-png.sh -l

# Export every page of a report to PNG (files land in report-pages/<Report>/,
# named by page display name; paths printed to stdout)
scripts/data/report-png.sh -r "Sales"

# Single page, by display name or internal ReportSection name
scripts/data/report-png.sh -r "Sales" -p "Overview"

# PDF fallback when the PNG tenant setting is off
scripts/data/report-png.sh -r "Sales" -f PDF

# Custom output dir / other workspace
scripts/data/report-png.sh -r "Sales" -o out/ -w <workspace-guid>
```

The export is asynchronous server-side rendering (progress on stderr, ~seconds for small reports). Multi-page PNG exports arrive as a zip; the script extracts it and renames the files from internal `ReportSection…` ids to page display names. Typical AI loop: edit PBIR → publish (Git sync or REST) → `report-png.sh` → the agent reads the PNGs and iterates.

### ido.sh

```bash
# List the entities registered in ingest.Control
scripts/data/ido.sh -l

# The registration's own request, 5 rows — the production read, not an approximation
scripts/data/ido.sh <Entity>

# More rows
scripts/data/ido.sh -n 50 <Entity>

# Rows changed in the last 7 days (needs SYTELINE_TIMEZONE and the registered watermark)
scripts/data/ido.sh -w 7 <Entity>

# Explicit properties / filter / orderBy — for exploring, not for reproducing.
# -p alone is enough to probe an IDO that has no registration yet.
scripts/data/ido.sh -p <PropertyA>,<PropertyB> <Entity>
scripts/data/ido.sh -f "<Property> = '<Value>'" <Entity>

# Which property is the IDO rejecting? (adds them back one at a time)
scripts/data/ido.sh -c <Entity>

# Raw response, for piping — the only view that shows unrequested properties
scripts/data/ido.sh -r <Entity> | jq '.Items[0]'

# The IDO's key and every property it exposes, marked where the registration
# requests it. Loads no rows, and needs no registration.
scripts/data/ido.sh -i <Entity>
scripts/data/ido.sh -i -r <Entity> | jq '.Keys'

# Read the registration from another stage's control table
scripts/data/ido.sh -E prod <Entity>
```

Read-only by construction: the only verbs are an OAuth token request, an IDO load and an IDO info read. There is no flag that writes to the ERP, and the control table is only ever read.

### cosmos.sh

```bash
# The entries, and the default database's containers with their partition keys
scripts/data/cosmos.sh -l

# A query; one JSON document per line, the RU total on stderr
scripts/data/cosmos.sh -c <container> -q "SELECT * FROM c WHERE c.status = 'open'"

# Every page rather than the first 100 items, piped on
scripts/data/cosmos.sh -c <container> -n 0 -q "SELECT VALUE c.id FROM c" | jq -r .

# An aggregate: on a one-range container the script re-runs it on that range
scripts/data/cosmos.sh -c <container> -q "SELECT VALUE COUNT(1) FROM c"

# Scoped to one partition key value, where the whole query surface works
scripts/data/cosmos.sh -c <container> -p <value> -q "SELECT TOP 5 * FROM c ORDER BY c._ts DESC"

# A point read by id and partition key, the cheapest read there is
scripts/data/cosmos.sh -c <container> -p <value> -k <id>

# A typed or hierarchical partition key
scripts/data/cosmos.sh -c <container> -P '[5]' -k <id>
scripts/data/cosmos.sh -c <container> -P '["<tenant>", "<day>"]' -q "SELECT * FROM c"

# A flat projection as a table, or the raw response pages
scripts/data/cosmos.sh -c <container> -t -q "SELECT c.id, c.status FROM c"
scripts/data/cosmos.sh -c <container> -r -q "SELECT * FROM c" | jq '.Documents | length'

# Another entry, environment, item or workspace
scripts/data/cosmos.sh -e main -E prod -c <container> -q "SELECT VALUE COUNT(1) FROM c"
scripts/data/cosmos.sh -d <ItemName> -w <workspace-guid> -l

# Skip the Fabric lookup, given the endpoint from the item's settings
scripts/data/cosmos.sh -H <item-id>.z<xy>.sql.cosmos.fabric.microsoft.com -d <ItemName> -l
```

On a container with more than one partition key range, a cross-partition
aggregate, TOP, ORDER BY, OFFSET LIMIT, DISTINCT or GROUP BY fails with the
ways out rather than a merged answer; see
[the gateway rule](#cosmossh--the-live-container-and-the-gateway-rule).

## AI tool instruction snippet

Paste this into whichever AI instruction file the client repo uses (`CLAUDE.md`, `.github/copilot-instructions.md`, `AGENTS.md` — see the deployment-step table above). The content is the same for all three.

It is an index, not a manual. Every session in the repo loads it, so it
names the wrappers and when to reach for each, and leaves flags to `-h`
wherever a script has one: `-h` prints the header of the copy the repo
actually has, where a pasted flag list goes stale as soon as a script
changes.

```markdown
## Local data wrappers (scripts/data/)

Bash scripts that query this repo's data, configured from `.env` at the
repo root. On Windows, run them in Git Bash, not PowerShell. Every
wrapper but `sql.sh` and `lake.sh` prints its flags, usage and `.env`
keys with `-h`; read that rather than guess at a flag.

- `sql.sh` — T-SQL endpoints through sqlcmd: `-Q "<query>"`, `-i <file>`
  or stdin; `-e <name>` picks an endpoint, `-d <database>` another item on
  the same host, and every other flag goes to sqlcmd, `-h` included.
- `lake.sh` — OneLake Delta tables through DuckDB, or a REPL with no
  arguments:
  `scripts/data/lake.sh -c "SELECT ... FROM delta_scan('abfss://<workspace>@onelake.dfs.fabric.microsoft.com/<lakehouse>.Lakehouse/Tables/<schema>/<table>')"`
- `kql.sh` — KQL databases (Eventhouse, Azure Data Explorer).
- `dax.sh` — DAX against a published semantic model, after relationships,
  calculated columns and measures apply: what a report will show, where
  `sql.sh` and `lake.sh` read the tables beneath it. Run `-s columns` or
  `-s measures` before writing a measure.
- `fabric-get.sh` — one GET on the Fabric REST API, read-only: a path
  relative to `/v1`, `{workspace}` for this environment's workspace. Use
  it rather than `az rest --method get`.
- `report-png.sh` — a published report's pages as PNG files; run it after
  publishing a report edit, then read the PNGs.
- `ido.sh` — a Syteline IDO through ION, read-only. `ido.sh <Entity>`
  sends the entity's registered request, and `-i <Entity>` lists the
  IDO's key and properties: check it before adding one to a registration.
- `cosmos.sh` — a live Cosmos DB in Fabric container, read-only; `-l`
  lists containers and partition keys, to check before writing a query.
  A whole-container aggregate goes to `sql.sh` instead, on the item's SQL
  analytics endpoint: the item's name as the database,
  `[<item>].[<container>]` as the table.

Every wrapper but `lake.sh` lists what this repo has configured or can
reach with `-l`, and takes `-E <env>` for an environment other than the
default. Each runs `az login` itself when it has no usable token, so
don't log in first or treat the prompt as an error.

Prefer these wrappers for ad-hoc data exploration when the user asks to
inspect, sample, count, or query repo data — and default to running them
unprompted whenever a question about the data's contents blocks a
decision (a column's scale or units, nullability, cardinality, row
counts). Check the data and report what you found instead of asking the
user to check or hedging on an assumption. Read-only queries against the
default environment need no confirmation.
```

Delete the line of any wrapper the repo did not copy; nothing else needs
filling in. Copies pasted before 2026-10-12 are the long form, which
spells out every flag and has `<list-…>` placeholders that `-l` now
answers. Replace one with this, and move anything repo-specific it held
that `-l` cannot list, such as which schema holds what, into the repo's
own docs.
