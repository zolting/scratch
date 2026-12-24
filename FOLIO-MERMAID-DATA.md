# Diagrams from data

`::mermaid from` draws rows that the page can already read. Name the rows, the kind of diagram and the columns to use. It is one line with no `::end`. The diagram follows its data, filters and inputs.

```text
::mermaid from @data pie label=team value=hours
::mermaid from @calls flowchart LR source=from target=to label=note
::mermaid from @energy sankey
::mermaid from @latency xychart x=window line=avg,p95 "Latency"
::mermaid from #jobs workflow
```

## The line

```text
::mermaid from ROWS [as] KIND [column=...] [options] ["Title"]
```

**Rows** can be any Folio expression that yields rows.

| Source | Example |
| --- | --- |
| A CSV or JSON block, including a saved query result or a `scratch folio window` | `@data` |
| A table under a heading on this page, or in another block | `#source-records`, `@report#results` |
| A filter or a `::let` name | `@data[team="Red"]`, `mine` |
| A scenario | `(mine with pick = "Blue")` |
| A list of columns and calculations, as in `::table` | `@data.team, @data.hours * rate` |

A list fills the roles below in order: `::mermaid from @data.team, @data.hours * rate pie`. All its columns must come from the same rows.

**Columns** are chosen by role. A role you leave out uses the column with the same name. That is why `sankey` needs nothing more when the columns are already called `source`, `target` and `value`. Quote names that contain spaces: `value="Hours (net)"`.

The **title** also serves as the alternative text. Without one, Folio writes a short one, such as “hours by team”.

## Kinds

| Kind | Roles | Options | Rows |
| --- | --- | --- | --- |
| `pie` | `label`, `value` | | Repeated labels are added together. Without a value, rows are counted |
| `flowchart` | `source`, `target`, `label` | `LR` `RL` `TD` `TB` `BT`, `split` | One connection each. A blank end leaves a name on its own. `split` reads a cell such as `log, survey` as several names |
| `sankey` | `source`, `target`, `value` | | Repeated flows are added together and zeros are left out. Without a value, rows are counted |
| `xychart` | `x`, then `bar` and `line`, each with one or more columns | `horizontal` | One place on the axis each, in order. Repeats are not merged |
| `workflow` | `id`, `status`, `after`, `label`, and for [run details](#run-details) `tool`, `latency`, `tokens`, `error` | `LR` `RL` `TD` `TB` `BT` | One step each. `after` lists earlier steps, separated by commas or semicolons |

To draw which evidence supports each claim on a [research page](FOLIO-EVIDENCE.md):

```text
::mermaid from #claim-records flowchart source=for target=id split
```

## Work progress

`workflow` works with any table that has an ID and a status. The status column can be called `status` or `state`.

| Look | Statuses, in any capitals |
| --- | --- |
| Green, round ends | `done`, `complete`, `finished`, `accepted`, `merged`, `closed`, `passed`, `shipped`, `resolved`, `settled` |
| Blue, round corners | `active`, `running`, `in progress`, `working`, `started`, `doing`, `reserved`, `review`, `submitted` |
| Orange, hexagon | `blocked`, `stuck`, `stale`, `failed`, `error`, `invalid`, `rejected`, `changes requested` |
| Plain | Anything else |

The status is always written out as well. An arrow is solid once the earlier step is done and dotted until then. A step named in `after` but missing from the rows is drawn as “Not in these rows”.

A [work queue](FOLIO-WORK.md) has no status column. For its table of assignments, `workflow` works out each state from the ledger, exactly as `::show #jobs as work` does. Use `@plan#jobs` to follow a queue in another block.

The diagram shows what the page records. It does not contact an agent or check that one is running.

## Run details

A `workflow` also shows how each step ran. Keep the run in a JSON block, one object per step. An agent can [report updates through the CLI or MCP](CONTROL.md#report-a-live-run). Draw the run from a Folio page in the same buffer.

```text
::mermaid from @trace workflow
```

```json
[
  {"id": "plan", "status": "done", "label": "Plan the change", "after": "", "tool": "read_file", "latency_ms": 840, "tokens": 1820, "error": null},
  {"id": "test", "status": "failed", "label": "Run the tests", "after": "plan", "tool": "shell", "latency_ms": 12340, "tokens": 410, "error": "2 of 48 tests failed"},
  {"id": "review", "status": "queued", "label": "Review", "after": "test"}
]
```

| Column | Role | On the step |
| --- | --- | --- |
| `tool` | `tool` | Its name, on its own line |
| `latency_ms` | `latency` | Milliseconds, written as `840 ms`, `12.3 s` or `2 min 5 s` |
| `tokens` | `tokens` | A whole number, such as `1,820 tokens` |
| `error` | `error` | `Error: 2 of 48 tests failed`. `true` shows only “Error”, and `false` shows nothing |

Any of these columns turns the details on. Name a column that is called something else: `::mermaid from @runs workflow latency=duration_ms`. In a list of columns, details are matched by name and not by place.

- **Nothing is required.** Leave a value out, or make it `null` or blank, until it is known. A zero is left out until the step is active, done or failed.
- **Failed steps are red.** That is a status of `failed` or `error`, or an error on a step that is not done or active. A step that carried on after an error keeps its status colour and still shows the error.
- **The title adds it up**, such as “Work progress: 1 of 3 done · 1 failed · 2,230 tokens · 13.2 s total step time”. Steps can overlap, so the time is a sum and not how long the run took. A title of your own replaces this one.
- **A bad value** in a column Folio found itself, such as `"tokens": "many"`, is left out and noted on the page. In a column you name, it is an error.

The diagram is redrawn whenever the block changes, so updating a row moves its step from queued to running to done. Update a row in place and keep its `id` and position, so the layout stays steady. Copied and exported Mermaid includes the same details as text, without their type and red colour.

If the drawing would be too big with details, the steps are drawn without them. The title keeps the totals and the page says why.

## What cells can do

A cell can only fill text. Folio writes every ID, arrow, shape and number itself, so a cell cannot add a node, link, style, directive or comment. Mermaid readers disagree about escapes, so a few characters become look-alikes in the diagram and in exported Mermaid. The data is not changed.

| In the data | In the diagram |
| --- | --- |
| `"` `\` `` ` `` `;` `\|` | `”` `∖` `ˋ` `；` `｜` |
| `%%` | `％％` |
| `<` directly before a letter, `/`, `!` or `?` | `‹` |
| Line breaks and control characters | A space |
| Marks that hide or reverse text | Nothing |

If `::show … as recall` hides an answer on the page, a diagram that would show it reports an error instead.

## Limits

| Item | Limit |
| --- | --- |
| The line after `from` | 4 KB |
| Columns in a list | 16 |
| Pie slices | 64 |
| Sankey flows, stages | 160 and 10 |
| Chart rows, series | 128 and 12 |
| Names and connections in a flowchart or workflow | 96 and 256 |
| A name in a cell, a workflow ID | 120 and 64 bytes |
| Labels on connections and steps, errors | Shortened to about 80 bytes with `…` |
| Status, tool | Shortened to about 40 bytes with `…` |
| `latency_ms`, `tokens` | 0 to 1 trillion |

A source block can hold up to 256 KB. Pages allow [eight diagrams](FOLIO-MERMAID.md#boundaries), and each drawing has the same size limits as any other Mermaid diagram.

Too many rows is an error, never a silent cut. So are blank names, blank or non-numeric values, negative amounts in a pie or Sankey diagram, cycles in a Sankey diagram and repeated workflow IDs. The message gives the row and column, and the line stays on the page as written. As elsewhere in Folio, `007` and `1e3` in CSV are text, not numbers.

Folio adds exactly. A result with more than 22 characters is cut to fit the drawing.
