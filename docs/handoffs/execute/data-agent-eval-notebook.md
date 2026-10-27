---
status: open
priority: 3
needs: [tenant]
blocked-by: []
written: 2026-10-27
work-effort: high
---

# Handoff: a scheduled regression check for one Fabric data agent

- **Written**: 2026-10-27, from one inbox note of 2026-10-15 by a session
  in a client estate repo working on a data agent over a Direct Lake
  semantic model. Re-measured against the repo at `0a5fe3f`, which
  changed nothing the note relied on.
- **Kind**: a new notebook, `utilities/nb_data_agent_eval.ipynb`, with
  its row in [utilities/README.md](../../../utilities/README.md). Its
  design is below; no code is drafted here, and nothing has run.

## What it does

Each run:

1. computes every expected answer from the agent's semantic model with
   semantic link's `evaluate_dax`;
2. asks the agent each question through the data agent SDK's
   `evaluate_data_agent`;
3. appends verdicts, replies and the DAX the agent ran to a lakehouse
   table;
4. fails below a pass-rate threshold, so a pipeline activity can alert.

Expected answers are computed at run time because a hand-typed answer to
"last month" or "year to date" goes stale within days. The cases file is
JSON, a list of `{id, question, dax, expect}`: `dax` is a query whose rows
a right answer must state, and `expect` lists literal values instead. A
companion local script for the authoring loop, bound for the payload
repo's Fabric skill, reads the same file; it is not ported here. This
notebook is the scheduled, in-Fabric half, and keeps every run in Delta
for a trend. `local-cli/README.md` already names a semantic link notebook
under `utilities/` as worth having.

## What the SDK does, and where Learn disagrees

From `fabric-data-agent-sdk` 0.1.33a0. The note read its installed
source and Learn on 2026-10-15; this run re-read the parts marked so.

- **Still the latest release**: 0.1.33a0, uploaded 2026-10-12 (PyPI,
  read 2026-10-27). It is pre-release, so pin it in the `%pip` cell.
- **The signature**: `evaluate_data_agent(df, data_agent_name,
  workspace_name=None, table_name='evaluation_output',
  critic_prompt=None, data_agent_stage='production', max_workers=5,
  num_query_repeats=1, client_class=None, output_format='delta_table',
  output_path=None)` returns an evaluation id. It asks through the
  Responses client, so it outlived OpenAI's Assistants API retirement of
  2026-08-26 (note's reading).
- **The judge is the agent itself**: the SDK sends the critic prompt into
  the same conversation, asking whether "the most recent answer"
  satisfies the ground truth. The default asks for one word: Yes, No or
  Unclear (re-read here, `_thread.py`).
- **The verdict is a substring test** on the lowercased reply,
  `False if "no" in reply else True if "yes" in reply else None`, on both
  code paths (re-read here, `_evaluation_runner.py` lines 159 and 232).
  So "Yes. Note: the totals match" scores False, since "note" holds "no",
  and a judge told to answer true or false scores None, or False on any
  "not". The notebook reads the judge's first word itself and reports the
  rows where its reading and the SDK's disagree.
- **A custom `critic_prompt` is filled by `str.format(query=…,
  expected_answer=…)` and nothing else** (re-read here, `_thread.py`
  line 369). Learn's *Evaluate your data agent* page says to include
  `{actual_answer}` too, still on 2026-10-27; against 0.1.33a0 that
  raises `KeyError`, inferred from the source and not run. A literal
  brace must be doubled, and a prompt with no placeholders shows the
  judge neither question nor answer. Keep the default prompt.
- **Output paths**: `output_path` takes `Tables/<schema>/<table>` (the
  schema must exist), `Tables/<table>`, or an `abfss://` URI, which needs
  no attached lakehouse. Steps go to the same path with `_steps`
  appended, every write appends, and the summary and details readers
  take the same `output_path` (note's reading).
- **Columns** (note's reading): results carry `id`, `evaluation_id`,
  `thread_id`, `run_timestamp`, `question`, `expected_answer`,
  `actual_answer`, `execution_time_sec`, `status`, `thread_url`,
  `evaluation_judgement`, `evaluation_message`, `evaluation_status`,
  `evaluation_thread_url`; steps carry `thread_id`, `run_id`,
  `function_names`, `function_queries`, `function_outputs`, `sql_steps`,
  `dax_steps`, `kql_steps`. `thread_id` joins them.
- **`add_ground_truth` probably cannot fill answers from DAX**: it fills
  a named-placeholder template from a one-row query, and DAX likely
  returns bracketed column names that a format field cannot name.
  Unverified; it is why the notebook renders expected answers itself.
- **Prerequisites** (Learn): F2 or higher, or P1 or higher with Fabric
  enabled; the cross-geo processing and storing tenant settings for AI;
  the agent published to the stage evaluated, and read access to its
  source. A run's thread links are visible only to the user who ran it.

## The notebook, cell by cell

1. Markdown: purpose, inputs, outputs, owner.
2. `%pip install fabric-data-agent-sdk==0.1.33a0`.
3. Parameters a pipeline overrides by name: agent name, workspace id,
   semantic model and its workspace id, stage, cases path, output path,
   query repeats, pass threshold, and whether to fail below it. A blank
   workspace id resolves to
   `notebookutils.runtime.context["currentWorkspaceId"]`.
4. Expected answers: each case's DAX through `evaluate_dax`, its rows
   rendered one line per row as `name: value` pairs, the column name
   stripped of its table and brackets.
5. `evaluate_data_agent` with the default critic and `output_path`.
6. Verdicts from the judge's first word, and the disputed rows.
7. Failures: question, expected and actual answer, and `dax_steps`
   joined from the steps table on `thread_id`.
8. Below the threshold, raise, which fails the activity; otherwise
   `notebookutils.notebook.exit` with a JSON summary.

Optionally, grade figures deterministically too, by porting the
companion script's number matcher, and report where it and the judge
disagree. A Python notebook is enough: the SDK writes Delta through
`deltalake` there, and Learn says Python notebooks support semantic link
natively. Use timezone-aware UTC, not `datetime.utcnow()`, deprecated
since Python 3.12.

## Who it runs as

**SP-first is half known.** `evaluate_dax` takes a `credential`, so the
truth queries can run as the service principal `nb_sp_common` reads from
Key Vault; it reads over XMLA, so the capacity needs XMLA read-only.
`evaluate_data_agent` builds its management client with no credential,
and builds the asking client from `client_class`, so a
`functools.partial` of the Responses client with a credential would hand
it one. Whether the agent answers a service principal on that route is
unknown; Learn documents service principals for the MCP endpoint and for
a published query endpoint. Until a run settles it, the notebook runs as
whoever runs or schedules it, and its README row says so under
Prerequisites.

## Where it lands

`utilities/nb_data_agent_eval.ipynb`, scrubbed and with cell `source` as
an array of strings, banner comments and `:param:` docstrings;
`utilities/README.md`; the `utilities/` paragraph in
[CLAUDE.md](../../../CLAUDE.md) § Architecture; the root README's tree.
Delete this brief in the commit that lands the notebook.

## Not checked

Nothing here has run in Fabric. The companion script's live run of
2026-10-15 used the Responses route and `executeQueries`, not
`evaluate_data_agent` or `evaluate_dax`. Before landing, run the notebook
against a published agent as a user, then with a service principal on
each half.

## Scrubbing

The note was not raw, and named no client, agent, model or figure. It
described the user's earlier notebook for this job by kind only, and
its faults are folded into the design above: hand-typed answers, a
custom critic with no placeholders, a judge asked for true or false, a
cell re-saving the SDK's output, guessed column names, and an unwired
semantic link cross-check.

## Re-measure before acting

```bash
xh -I --body https://pypi.org/pypi/fabric-data-agent-sdk/json | jq -r .info.version    # 0.1.33a0 on 2026-10-27
git grep -n -i 'evaluate_data_agent' -- utilities/    # nothing on 2026-10-27
```
