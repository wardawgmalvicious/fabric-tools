---
status: open
priority: 3
needs: [user, origin repo]
blocked-by: []
written: 2026-10-27
work-effort: xhigh
---

# Handoff: decide whether a coupled medallion platform belongs here

- **Written**: 2026-10-27, from one inbox note of 2026-09-22, re-measured
  by its author on 2026-10-13, by a session in the client estate repo
  that [integration/nb_syteline_ingest.ipynb](../../../integration/nb_syteline_ingest.ipynb)
  was ported from. Re-measured against the repo at `0a5fe3f`, which
  had already fixed one thing the note asked for (§ Not checked).
- **Kind**: a decision, the user's, then a port that needs the origin
  repo's files open beside this one. Nothing is drafted.

## The decision: a second kind of artifact

What the note proposes porting, with the sizes it measured in the
origin on 2026-09-22 and 2026-09-23:

- a silver and a gold transform notebook, both PySpark, of 1,829 and
  1,393 lines, and a date-dimension notebook of 627 lines;
- the warehouse control plane they read: an ingest schema of about 260
  lines (a control table, a run log, 2 procs, 4 views) and a transform
  schema of about 1,000 (3 tables, 5 views, 6 procs);
- two pipelines: a micro-batch of 2,541 lines, about 1,050 of them live,
  and an Until-loop driver of 230.

**Neither transform notebook names an entity anywhere.** Object grain
comes from a control table and column grain from a column-map table, so
forked without the control plane they do nothing: the first cell raises.
That makes the unit a platform, not four more files, and it contradicts
§ What this repo is in [CLAUDE.md](../../../CLAUDE.md): "Treat each file
as a standalone deliverable". The note's recommendation is to admit the
category openly: one directory (it suggests `medallion/`; the name is the
user's), a README carrying the stand-up order (control plane, register an
entity, bronze table, shortcut, silver, gold) and the exit values passed
between notebooks, and amendments saying there are now two kinds of
thing here, to CLAUDE.md § What this repo is and § Architecture and to
the root README's structure block and *Design Principles*.

The date notebook touches no control-plane table and would stand alone,
but a pipeline branch calls it, so the note includes it.

For the user, in order:

1. **Take the platform at all**, or decline it on the record.
2. **Ship the control plane as SQL files**, which the note recommends
   (a 333-line column-map validation proc is logic, not a sketch, and
   three notebooks would otherwise carry overlapping contract cells), or
   notebooks only, with contract cells like the one `nb_syteline_ingest`
   has, and a README that says that is architecture documentation.
3. **Move `nb_syteline_ingest`** into the platform directory, since it
   already reads the ingest control table and is the bronze third of the
   system. That leaves `integration/` holding `nb_salesforce_ingest`
   alone, with a pointer row to recover discoverability.
4. **Where the ingest control plane sits.** Since 2026-10-12 the origin
   runs a second notebook on it, pulling mail data from Microsoft Graph
   into a KQL database of its own, with no silver or gold behind it
   (the note's re-measure of 2026-10-13). So the ingest schema may
   belong beside the platform directory rather than inside it. Its
   control table is shaped for the ERP in places: the Graph notebook
   keeps each route's path, headers, select list and re-read window in
   code, keyed by the row's object name, and a port presenting the table
   as generic should say so.

Two objections survive the note's own argument. **There is no install
story**: no `.sqlproj`, no apply script, and the origin's own runner is
out of scope, so one has to be written as part of the work. This run
notes, without having checked it fits, that
[git-sync/warehouse-build.ps1](../../../git-sync/warehouse-build.ps1)
already builds a warehouse `.sqlproj`. **A published copy of a live
schema drifts** with no CI here to notice; the mitigation is a dated
provenance line in the README calling it a snapshot, not a mirror.

On 2026-09-23 the owner was weighing making this repo private, which
would make entity-name genericization and stranger-facing prose worth
less, and leave the identity scrub exactly as needed. It is **PUBLIC**
as of 2026-10-27 (`gh repo view`).

## The ingest seam: `changedEntities`

The origin's ingest notebook puts a `changedEntities` list in its exit
value. The pipeline hands it to silver's changed-source parameter, and
silver emits its own onward for gold's. It is also in the condition that
gates the whole silver branch, so without it silver never runs unless the
count of failed transforms is non-zero.

**`nb_syteline_ingest` on `main` does not emit it**: 0 hits for
`changedEntities` or `changed_entities`, measured here 2026-10-27, as the
note found on 2026-10-13. Either restore the key in the ingest notebook,
or strip changed-entity filtering from the ports and say in the README
that the incremental skip was left behind. Not half-wired.

## What the port keeps

**Conventions the ingest port set**, per the note: `.ipynb` nbformat 4.5;
PySpark top-level metadata copied from
[maintenance/nb_lh_optimize.ipynb](../../../maintenance/nb_lh_optimize.ipynb),
not from the pure-Python ingest notebook; the parameters-cell tag, which
the scrub drops, replaced by the markdown cell `nb_syteline_ingest` uses
to tell the importer to toggle it; the two Variable Library names the
ingest port already genericized, which are the only two the transform
notebooks read; `**Usage:**`, `**Auth:**` and `**Scheduling:**` blocks;
angle-bracket placeholders.

**Design content not to flatten.** Each item below is a failure that
gave a plausible wrong answer rather than an error, as the note read the
notebooks:

- **Why gold exists**: Direct Lake needs the one-side key unique, SCD2
  repeats every business key, and report filters run after relationship
  evaluation, so no current-row filter repairs the cardinality. Silver
  keeps history; gold serves current state under the same names, so the
  model rebinds by a schema-name flip.
- **The SCD2 double-row MERGE** unions the source with itself, once keyed
  and once NULL-keyed. The NULL branch must be filtered to keys that
  already have an open version; without it a first load doubles, opening
  exactly 2× the staged rows and closing none.
- **`ROUND` retypes a decimal**: Spark types `ROUND(decimal(p,s), d)` as
  `decimal(p-s+1+d, d)`, so `decimal(19,4)` rounded to 2 is
  `decimal(18,2)`. A skipped trailing cast left the generated SELECT and
  CREATE TABLE disagreeing, invisible until the second run.
- **Delta `autoMerge` is a trap** over a watermark-filtered frame: a new
  column fills only for rows in the window, older rows keep a wrong NULL,
  and the row hash half-migrates. Hence schema change off by default and
  a drift guard that refuses the entity and prints the rewind steps.
- **A 120-minute watermark grace on silver, none on gold**: the
  watermark is source-side while OneLake availability is arrival-side;
  replays cost nothing because an unchanged hash matches and does
  nothing. Silver to gold is Delta to Delta in one lakehouse, so the race
  does not exist there.
- **Invariant audits**: one open version per key after each silver merge,
  one row per key in gold, added after a double insert surfaced only in
  a downstream notebook.
- **Two locks and two retry loops**: Fabric Warehouse detects write
  conflicts at table level, so one write lock plus a retry loop for other
  runs; Delta concurrency aborts get a jittered backoff, because
  overlapping runs walk entities in the same order.
- **`spark.sql.caseSensitive = true` is correctness**: the catalog
  lowercases names it creates and Direct Lake binds by name. Both
  notebooks set it inline and assert it took; do not fold this into
  [maintenance/nb_spark_config.ipynb](../../../maintenance/nb_spark_config.ipynb),
  and say why in a comment.

**The pipelines** hold no hardcoded GUID: every item reference resolves
through the Variable Library. Three activities are `Inactive`, 1,494
lines of a retired copy path that reads a fourth schema; delete them,
do not port them. Three designs are worth the README's prose, with the
JSON behind it:

1. **Failed-entity resume in SQL**: a count of latest runs that failed,
   joined to active control rows on the full key, re-opens the branch
   next micro-batch; for gold, never-run counts as stale too. This is
   what makes per-entity soft failure a retry rather than a stale table.
2. **Selective semantic-model refresh**: intersect the model's tables
   with the changed-entity sets, skip at zero, commit transactionally.
3. **The micro-batch driver**: an Until to a local-hour bound or an
   iteration cap, the cap coalesced to 0 so unset means unbounded, a
   wait between iterations and a 16-hour timeout.

**Copying the SQL**: portal-generated views open with an
`-- Auto Generated (Do not modify)` header and a 64-hex hash that means
nothing elsewhere, so strip it; the origin pins these files `-text`, CRLF
and in the views mixed, while this repo is `* text=auto`, so expect one
renormalization and check the bytes; the set-based watermark proc
belongs to the retired copy path and does not ship.

## Where it lands

A new directory, with its README; CLAUDE.md § What this repo is and
§ Architecture; the root README; `integration/README.md` if the ingest
notebook moves. Notebooks go through the scrubber like any other.
Delete this brief in the commit that finishes it, or in the one that
records a no.

## Not checked

- Whether the origin's transform notebooks run: on 2026-09-22 its
  shortcut manifest was empty pending a bronze rebuild, so the transform
  plane was dark.
- How a consumer applies the SQL, the date notebook's identity surface
  line by line, and whether the 22 Variable Library entries the
  pipelines name serialize portably.
- This run re-ran only what this repo holds: the `changedEntities` grep,
  the repo's visibility, and the note's drive-by, which asked to fix the
  transport described in `integration/README.md`. That was done by
  `3cb7c57` on 2026-09-30, before the note's re-measure.

## Scrubbing

The note was raw. It named the origin's item-name prefix and its
lakehouse, warehouse, Variable Library, notebooks, pipelines and
pipeline activities, ERP entity names, its control tables and procs, a
lakehouse GUID, and the second ingest notebook's source system and
database. None of that is here. **identity-guard catches none of those
names**: the note probed them on 2026-09-23 from outside every exempt
root with the denylist present, and all passed. So the porting
session's scrub is the only check. The surface it measured: the GUID in
the notebooks' dependencies block, the lakehouse name 7 times, the
warehouse name 4, the Variable Library name on 15 lines, about 15
cross-references to the origin's other notebooks, entity names in
parameter examples and two anecdotes, 6 strings in the SQL, all in
comments or examples, and in the pipelines 29 lines carrying 3 names
and one entity literal in 2 branch conditions. `8ea0484` replaced
entity names by hand once already.

## Re-measure before acting

```bash
gh repo view --json visibility -q .visibility    # PUBLIC on 2026-10-27
grep -c -i 'changedEntities\|changed_entities' integration/nb_syteline_ingest.ipynb    # 0 on 2026-10-27
ls -d medallion 2>&1    # absent on 2026-10-27
```
