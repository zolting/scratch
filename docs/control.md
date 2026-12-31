# Controlling Scratch

Scratch has one local command interface for the CLI, the MCP stdio adapter and live collaborators. The running app owns its library and services requests on its native event loop. Clients do not edit files or drive the mouse.

These incoming connections are available in the macOS app. To message an agent directly on macOS or Linux, use [Chat](agent-turns.md#chat-alongside-a-note). It works with connections turned off.

## Start a session

1. In Scratch, open **View → Agents** (⇧⌘A) and turn on **Allow connections**. Connections are off at launch.
2. If prompted, click **Install Command…** to link `~/.local/bin/scratch` to this app. Keep the app in place. You can also run a local build with `./scratch`.
3. Click **Copy**, paste the command into Terminal and run it. The copied command uses the installed path. The example below also adds the command to the current shell’s search path.
4. Return to Scratch and approve the matching request within 110 seconds. The app requesting access supplies its own name. Deny unexpected requests. By default the agent can read the open note and suggest edits for review.

```sh
export PATH="$HOME/.local/bin:$PATH"
export SCRATCH_TOKEN="$(scratch connect --agent Codex)"
scratch doctor --json
scratch block ls --json
```

Use a separate grant per collaborator. The connection token is a bearer credential. Keep it in the calling process environment and out of messages, logs, notes and configuration files. Closing a terminal does not revoke an issued token. Access ends when you disconnect the agent, after an hour without a request, or when you quit. Time spent asleep counts toward the hour. An open `events` subscription does not count as use.

The **Agents** sheet shows what each agent can do and when access expires. Use **Disconnect** to end one session. Turning off **Allow connections** ends all sessions and keeps proposals. **Settings → Disconnect and Discard Proposals…** also clears pending proposals, including saved ones.

### Remembered agents

Select **Remember this choice for this library** to save the agent’s name, access and note. In **Agents → Settings**, choose **Reconnect…** to see the command for that agent. Run it again and approve the request. Suggesting changes in the current note remains the default. **Same as last time** is a separate option, available for a remembered note while the same document still exists. Each approval issues a fresh token. Use **Forget** for one entry or **Forget All…** to clear the list.

| Grant | Allowed access |
| --- | --- |
| Propose | Read the approved buffer's blocks and submit proposals for human review. |
| Edit | Also create, transform, reorder and remove blocks within that buffer. |
| Project | Read the notes in one project as it was when you approved it, and submit proposals. Edit only the notes you select. See [Project access](#project-access). |
| Full library control | Read and change all buffers. Manage tabs, folders, images, snapshots, typography, layouts and other workspace controls. Includes destructive actions. |

The first grant assigns missing buffer and block IDs. These persist in the note's JSON alongside its text. A restricted grant stays with the original buffer even after a tab switch. A different document at the same path is refused. A renamed buffer needs a new Propose or Edit grant. These controls govern Scratch's local API. They do not sandbox programs that already have access to your files.

### Project access

Ask for one project when a task needs several of its notes:

```sh
export SCRATCH_TOKEN="$(scratch connect --agent Codex --project Nightfall --edit Costs)"
scratch project inspect --json
scratch block ls --target Nightfall/Costs --json
```

Name the project by its folder path, or by its last part if no other active project shares it. Repeat `--edit` for up to 8 notes. Scratch shows a checkbox for each one, and all of them start off. Every other note is read and propose. If you run `scratch connect` without `--project` while a project note is open, the approval window also offers **Propose in all of…** that project.

| Method | Use it to |
| --- | --- |
| `project.inspect` | List the approved notes with `propose` or `edit` access. `newer` counts notes that were added later, without naming them. |
| `project.expand` | Ask the user to add the newer notes, or pass `edit` to ask for direct edits in named notes. |
| `project.ls` | List projects. A project grant sees only its own. |

Pass `target` on every block, Folio, telemetry and proposal call. A project grant has no default note, and it cannot search, manage buffers or change the workspace.

- **Fixed list.** Approval records each note's name and document ID, up to 512 notes. A note added later, or a different document at an approved path, is refused. Renaming a note inside the project, or the project itself, keeps access.
- **When access ends.** Archiving the project, removing its project status or moving a note out of it ends every grant for that project. Restoring the project does not bring grants back. Deleting a note removes it from the grant, even if you restore it. Idle time, disconnecting and quitting work as they do for other grants.
- **References.** A reference gives no access to its source. If a brief quotes a note outside the grant, the agent sees a placeholder instead of the excerpt, cannot change that block, and cannot use telemetry in that note.
- **Proposals.** Accept checks the project again. A proposal made before access ended can only be discarded. Disconnecting an agent does not affect its proposals.

Project grants are not remembered for next time. `project.open` is separate: it opens an agent workspace under `Agents/` and needs full library control.

## Common tasks

```sh
scratch api list --json
scratch api describe block.patch
scratch api describe image.annotate
scratch api describe tile.split
scratch block new --lang Markdown --text '# Findings' --json
scratch block new --lang JSON --stdin --json < response.json
scratch search 'lang:JSON' --json
scratch events --json
```

Use `--target 'Folder/Buffer'` for block operations against another buffer with full or project access. This leaves the current editor visible. Full access defaults to the active buffer, which can change during your task. Pass an explicit target when coordinating agents. Use a fresh read before overwriting existing content.

```sh
scratch block ls --target Scratchpad --json
scratch block inspect "$ID" --target Scratchpad --json
scratch block replace "$ID" --target Scratchpad --revision "$REV" --text 'Reviewed' --json
scratch stream "$ID" --target Scratchpad < build.log
```

Replace `$ID` and `$REV` with the ID and revision from the latest read. A revision covers the entire document, including layout. An edit to a different block may cause a conflict. Re-read the current state and reconcile changes before retrying. Block patch offsets and lengths use UTF-8 bytes. Editor selections use native UTF-16 offsets. The stream command takes UTF-8 text, guards each append, and stops at a conflict. A stream is a series of edits. Use a transaction when all edits must commit together.

For `buffer.rename`, `buffer.move` and `buffer.delete`, supply the revision of the **source** buffer from `buffer.inspect`. The source can be different from the active tab. For a stream subscriber, `gap: true` means the cursor falls outside the available log, including a cursor beyond the latest sequence after a restart. Read fresh state before continuing.

## Transactions and review

A step is a flat JSON object containing a block method and its arguments. Up to 128 steps run in order on a staged copy. The app validates the result and records one undo change. Invalid steps leave the live document alone. The serialized request and response are capped at 4 MiB each. Staging is bounded and changes that exceed the undo budget are refused. Live edits participate in the app's normal autosave cycle. Background edits save before returning success. When automatic versions are enabled, consecutive agent saves in a 60-second window keep the latest agent snapshot. Manual versions and other saves break the grouping. If a response times out, re-read before retrying.

```sh
scratch transaction --revision "$REV" --steps '[
  {"method":"block.new","lang":"Markdown","text":"## Measurements"},
  {"method":"block.new","lang":"Math","text":"samples = 40\nsamples * 3"}
]' --json
```

To propose a change, refresh the revision and use `scratch proposal new --title 'Measurements' --revision "$REV" --steps '…'` with the same array. Click the mark on an affected block to compare the proposal while you keep writing. **Later** keeps the proposal pending. **Review** in the footer opens the full list. Choose a proposal there to review additions or changes in another note. Long proposals are split into pages.

Acceptance always requires a click. A replacement of one block can follow edits elsewhere in the note. Scratch checks the displayed block again before applying it. If the comparison has changed, review the new version first. Structural changes and the full Agents panel require the same whole-note revision. An accepted change is one undo step.

A proposal conflicts if a block it changes was edited, moved or removed, if the place for a new or moved block is no longer the same, or if a block name is already taken. One conflict holds the whole proposal. The review shows the newer edit next to the suggested one and Accept is unavailable. `scratch proposal ls` returns `changes`, `stale` and `conflicts` for each proposal. Each conflict has the block `id` and a `reason`: `removed`, `edited`, `moved`, `position`, `name`, `exists`, `empty` or `identity`. An agent should re-read the buffer and submit a new proposal.

### Read and try a Folio page

`folio.brief`, `folio.read` and `folio.try` work on blocks whose language is `Folio`. All three are read-only and available to every grant for the buffers it can already read. None of them turns the preview on, moves the selection or adds an undo step. See the [Folio guide](folio/guide.md).

```sh
scratch folio brief --json
scratch folio read "$ID" --json
scratch folio try "$ID" --revision "$REV" --steps '[
  {"method":"block.patch","id":"BLOCK_ID","start":42,"length":21,
   "expected":"::let price = 12","text":"::let price = 14"}
]' --json
```

Start with `folio.brief`. It needs no arguments, and `scratch folio` is a shortcut. It returns the document `revision` and a card for each Folio page in the buffer:

- `id`, `index`, `alias` and `title` identify the page.
- `checks` has the counts, with up to eight failed or unavailable checks under `attention`.
- `diagnostics` has the total and up to eight items.
- `unanswered` counts open inputs. `open` counts everything that can be answered or changed.
- `plans` counts `::scenario` and `::solve` results. See them with `folio.compare`.
- `actions` lists those edits, inputs first, each with a `step` for `folio.try` and `proposal.new`. If `large` is true, the source line is too long to quote here, so get the step from `folio.read`.

A brief leaves out the page text. It covers up to 20 pages and 24 actions per page. If `next` is a number, pass it as `--offset` for more pages. If a page's `next_action` is a number, call `scratch folio brief ID --offset N` for more of its actions.

`scratch api list folio` and `scratch api describe folio.brief` show these methods offline. MCP clients see every Folio method through `tools/list`.

`folio.read` returns the document `revision` and a `page`:

| Field | Contents |
| --- | --- |
| `text` | Rendered rows as Markdown. `offset`, `next` and `rows` count rows. Pass `next` as `--offset` to continue. `clipped` means one very long row was shortened. |
| `checks` | Counts of `passed`, `failed` and `unavailable` comparisons for the whole page, and an item for each with its source line. A passed comparison does not verify the prose around it. |
| `diagnostics` | Problems found while rendering, such as a missing source or a cycle. |
| `actions` | Things a reader can click in these rows. `origin` gives the source block `id` and one-based `line`. |
| `diagrams` | In full detail, each resolved Mermaid source in these rows has a `row`, `caption` and `mermaid` string. Check `diagrams_omitted` for the response size limit. |

An action that edits text includes a `step`, a complete `block.patch` command with the byte range and the `expected` text. For an unanswered input or an editable `field`, `text` is `null`. Supply a Folio literal, including quotes for strings. A field step targets the existing literal and preserves the range and label. Check diagnostics with `folio.try` before proposing the edit. `step` is `null` for navigation and calculated values, and when the origin no longer matches the page. `hidden` marks a concealed practice answer, which is left out of the reply. A `plan` action has `steps` instead of a `step`, because it changes several lines together.

`folio.try` takes the same `steps` as `transaction` and `proposal.new`, runs them on a copy and renders the result. Steps can edit any block in the buffer, so you can change a data block and see the effect on a page. The reply always has `"saved":false` and contains:

- `revision`: the revision you passed. The trial result has no revision because it is never stored.
- `changes`: the source blocks the steps touched. New blocks have a null `id`.
- `deltas` lists rendered rows added and removed, and diagnostics added and resolved. `changed_diagrams` lists one-based Mermaid positions whose resolved source changed, even when captions stayed the same. `complete` is false if the comparison was cut short.
- `checks_before` and `page`: the checks as they are now, and the checks and diagnostics after the change.

Use `"detail":"full"` or CLI `--detail full` on `folio.read` to include jumps and traces. On `folio.try` it adds the trial page with actions. Both accept `offset` and `limit` in rendered rows.

To suggest the change, send the same steps and revision to `proposal.new`. If the document changed in between, the revision check refuses it. Read and try again. An action `step` taken from a trial page describes the trial copy, so read the page again after the proposal is accepted.

A `block.patch` step with `expected` is refused unless the range still holds exactly that text. This works in `transaction`, `proposal.new` and direct patches too. One refused step stops the whole batch.

A Folio source can be up to 512 KiB. A reply holds up to 2,000 rows, 200 changed rows and 256 KiB for each list. The `omitted` counts say how much was left out. The usual limits on steps and staging size apply.

### Work with Folio values by name

These methods address values by the name in `::let` or `::pick`, so an agent never has to compute byte offsets. All but `folio.set` are read-only and available to every grant for the buffers it can already read.

| Method | Use it to |
| --- | --- |
| `folio.inspect` | List the page's named values with their formula, choices or range, and what each one `reads` and `feeds`. `settable` says whether `folio.set` accepts it. |
| `folio.explain` | Trace one `name`: what it depends on, the `inputs` you can set, and the values, checks and lines it affects. Pass `expr` instead to evaluate a question such as `profit > 100`. |
| `folio.simulate` | See what a `set` of new values would change. |
| `folio.compare` | Put several cases side by side, or the page's own scenarios and solver results. |
| `folio.validate` | Find diagnostics, missing answers, failed checks and broken values, including values the page never shows. |
| `folio.set` | Change one value. Needs an edit or library grant and a `revision`. |

```sh
scratch folio inspect "$ID" --json
scratch folio explain "$ID" profit --json
scratch folio simulate "$ID" '{"price":14,"foil":true}' --json
scratch folio compare "$ID" --goal 'max profit' --json
scratch folio validate --json
scratch folio set "$ID" price 14 --revision "$REV" --json
```

`folio.simulate` and `folio.compare` save nothing. They return only differences: `changes` lists each named value with `before` and `after`, `checks_changed` lists checks with a new status, and `diagnostics` lists problems added and resolved. `checks` has the counts after the change. For changed page rows, pass `detail=full` to `folio.simulate`. Each result has `steps`, ready for `proposal.new` or `transaction` with the `revision` from the same reply. Pass `revision` to either method to make it refuse a newer document.

Values are JSON. Use a number, text, or `true` and `false`. They must match the type already there, and stay within its choices or range. A calculation is refused, with the names it is calculated from. An unanswered input accepts any type. Text that is already a number, `true`, `false` or a quoted string is read as that literal, so `folio set ID count 14` works from a shell. To answer with the text `14`, send `"\"14\""`.

`folio.set` is also a step in `transaction`, `proposal.new` and `folio.try`. A propose grant cannot call it directly, but can suggest it for review:

```sh
scratch proposal new --title 'Raise the price' --revision "$REV" --steps '[
  {"method":"folio.set","id":"BLOCK_ID","name":"price","value":14}
]' --json
```

A direct `folio.set` returns the new `revision` and the same differences as `folio.simulate`.

#### Compare and optimize

Pass up to 32 `cases` in one reply:

```sh
scratch folio compare "$ID" --names price,profit --goal 'max profit' --cases '[
  {"label":"Low","set":{"price":12}},
  {"label":"High","set":{"price":16,"copies":60}}
]' --json
```

Leave out `cases` to use the page's `::scenario` and `::solve` sections. Each of those results includes `source` and `line`. A section that would change nothing has no result, and one with a problem appears in `folio.validate`. To search for an answer, add a `::solve` section with `folio.try` and `detail=full`. The plan it finds describes the trial copy, so suggest its values by name with `folio.set`.

`goal` is `max` or `min` followed by a name or expression. `best` is the `index` of the best case with a numeric result and no failed or unavailable checks, or `null` if there is none. It ranks only the cases in this reply and does not consider the current page, which is under `current`. Ties keep the first case. A case that cannot be applied has an `error`, and the others still run. `names` limits which values are listed, not which checks. If `next` is a number, pass it as `offset`.

#### Check before writing

`folio.validate` covers every Folio page in the buffer unless you pass an `id`. Pass `text` to check a draft first. With an `id`, the draft stands in for that block. Without one, it is treated as a new block, so references to other blocks still work. `valid` is true only when a page has no problems. It means the page can be calculated and its checks pass, not that its claims are true.

Dependencies come from formulas, choice lists, claims and `{{…}}` substitutions. `lines` does not include tables, plots or interface components that use a value.

To follow changes, use the existing `events` feed and call `folio.inspect` again when the revision moves. To coordinate work, use the page's [work queue](folio/work.md).

### Keep reviews after relaunch

Proposals stay in memory until you decide or quit. To keep them, turn on **Agents → Settings → Keep reviews after quitting**. This applies to the current library and is off by default. The `saved` field returned by `proposal new` tells an agent whether its proposal was saved.

Reviews and remembered agents are stored in a private folder beside the library, named after the library file with `.agents` added. `reviews.json` contains the text of the blocks each proposal changes. Tokens are never saved. Turning the setting off deletes `reviews.json`. Scratch deletes only its own `setup.json`, `reviews.json` and interrupted writes. Anything else you put in the folder stays, and the folder is removed only when it is empty.

Scratch checks each saved file before it writes or deletes it. If a file is damaged, or was changed or removed outside Scratch, even while the app is open, Scratch leaves it alone and stops saving. **Agents** then offers **Delete Saved Data…**, which deletes the two files and starts again. A link or folder using one of those names has to be removed by hand.

If you accept a proposal and its saved copy cannot be updated, the change is still in your note. Scratch tells you that the proposal may appear again after relaunch. The check catches damage and accidental edits. It cannot tell you who wrote the file, so a loaded proposal still needs your review.

### Activity

Open **Needs review** to compare a proposal with the note. When newer edits conflict, Scratch disables **Accept** and keeps your text. Ask the agent for a fresh proposal. **Discard** on the comparison screen takes effect immediately.

**Recent changes** shows up to 40 entries, newest first. **Show** opens the affected note. **Undo** is available for the agent change at the top of the open note’s undo history. **Redo** brings it back while it is the next redo step. Scratch checks the document identity, history entry and text in both directions. An identical edit you made yourself does not qualify.

Activity holds block positions, languages and counts, never note text, block names or proposal titles. It covers the latest 200 changes and is cleared when you quit.

The events command keeps a subscription open. It reports metadata about changes and selections. Resume with `--since N` using the last sequence number. The log retains 256 entries. If `gap` is true, refresh your state. MCP callers can use the `events` tool with `since` for a bounded snapshot.

## Report a live run

An agent can report each step of a run as it works. The rows live in a named JSON block, and a Folio page in the same buffer draws them with `::mermaid from @trace workflow`. The page updates as reports arrive.

```sh
scratch telemetry start trace run-42 --steps '[
  {"step":"plan","label":"Plan the change"},
  {"step":"fetch","label":"Fetch sources","after":"plan"}
]' --json
scratch telemetry report trace run-42 plan running --tool read_file --json
scratch telemetry report trace run-42 plan done --latency_ms 840 --tokens 1820 --json
scratch telemetry report trace run-42 fetch failed --error 'HTTP 503' --json
scratch telemetry read trace --json
```

| Method | Use it to | Grant |
| --- | --- | --- |
| `telemetry.start` | Begin a `run` in a `table`, creating the JSON block if there is none. `steps` is an optional plan. | Edit or library |
| `telemetry.report` | Update one `step`, or send up to 128 ordered `events` that apply together or not at all. | Edit or library |
| `telemetry.read` | Get the rows, `counts`, last `seq` and `ended`. | Any |

MCP clients see all three as tools. Example arguments for `telemetry.report`:

```json
{"table":"trace","run":"run-42","events":[
  {"step":"plan","status":"done","latency_ms":840,"tokens":1820},
  {"step":"fetch","status":"running","tool":"web_search"}]}
```

Only the fields you send change. A step that is not in the table yet is added. Every row has these columns:

| Column | Value |
| --- | --- |
| `id` | The step ID, up to 64 bytes, without commas, semicolons or quotes |
| `status` | `pending`, `running`, `done`, `failed`, `blocked`, `skipped` or `cancelled`. Common synonyms such as `completed` are converted |
| `label`, `tool` | One line, shortened to 120 and 64 bytes |
| `after` | Earlier step IDs as text, separated by commas |
| `latency_ms`, `tokens` | Totals for the step as whole numbers, or `null` until reported |
| `error` | One line, shortened to 240 bytes. Cleared when the step moves on, unless you send it again |
| `run`, `seq` | The run ID and the event number that last changed the row |

**Order.** Reports apply in the order Scratch receives them. If yours can arrive late or twice, number them with `seq`, starting at 1. A report whose `seq` is not higher than its step's current one is ignored and counted as `stale`. Number every report in a run or none of them.

**One run per table.** A report for a different run is refused. `telemetry.start` with `steps` replaces the last run's rows. Without `steps`, the same plan starts over. Rows that no run has touched, extra columns and other blocks are kept. A table you wrote by hand works too: a report updates the row with a matching `id`. Reports rewrite the block with one row per line.

**Streams.** `stream` reads one JSON event per line and sends lines that arrive together as one update. `follow` prints each row when it changes, and `--until-ended` stops once every step is done, failed, skipped or cancelled.

```sh
my-agent --events | scratch telemetry stream trace run-42
scratch telemetry follow trace --until-ended
```

**Undo.** `telemetry.start` is one undo step. Reports add none and leave redo alone, so undo still goes back through your own edits. Undoing the start also removes the rows reported since, and redo brings them back. A report does change the buffer's revision, so another agent editing with a `revision` may need to read again. Undo in Agent Activity is unavailable for an agent edit once a later report has changed the buffer. ⌘Z still works.

**While you work.** Like other changes, a report is refused with “Editor busy” while you type in a search field, drag a block or have a menu open. `stream` and `follow` retry for 30 seconds. Other callers should send the same report again.

**Privacy.** Scratch stores only what the caller sends and never runs or opens it. Activity and the event log record that a table changed, not its contents. It does not look for secrets in `error` or `label`, so leave out prompts, tool output and credentials. The rows are saved with the note and its versions.

A table holds up to 96 steps and 256 KB. For a buffer that is not open, each report reads and saves the file, so batch them.

## Workspaces and tiles

With full library control, call the MCP tool `editor.preview` with `{"id":"BLOCK_ID","on":"true"}` to render a Markdown or Folio block in place. Send `"false"` to return to source. Omit `id` to use the active block. The response includes `preview`, `editable` and the new revision. Offsets refer to source in both modes. Read the latest revision before your next write. [Umbra](../Demos/README.md) is a four-tab workspace built through MCP.

```sh
scratch project open "Investigation"
scratch block ls --json
scratch tile layout main
scratch tile split "$ID" --right
scratch tile split "$ID" --direction auto
scratch tile split "$ID" --direction below --peer "$OTHER_ID"
scratch tile rotate "$ID" --level 1
scratch tile resize "$ID" --share 600
scratch tile inspect --json
scratch window split --right
```

Choose `$ID` and `$OTHER_ID` from the block list of the visible buffer. Tiling commands require full library control. Use `--direction left`, `right`, `above`, `below` or `auto`. Auto chooses right or below from the space available. The CLI also accepts `--left`, `--right`, `--up` and `--down`. Omit `--peer` to create an empty text block. Use `scratch tile layout list` to suspend tiling and `scratch tile layout resume` to restore it. Up to 32 blocks can be tiled. The layout adapts to the available width, so `tile inspect` reports both the saved split directions in `tokens` and the directions currently on screen in `axes`.

`project open` creates or opens `Agents/Investigation`. Inside Rex, `scratch rex` uses the current pane's session label to open the same notes as **File → Open Rex Project**. It does not read the terminal transcript. Labels can be shared by several sessions.

Each tile holds one block with its usual editing controls. Drag between tiles to resize groups or drag a language icon to the center of another tile to swap. Drop on any edge to form a new group on that side. Share is the size of the first child in thousandths. Level 0 means the closest split, level 1 its parent. A layout is stored as a list of block IDs and split instructions in postfix order. For example, `A B C below:500 right:600` places A on the left at 60% width and stacks B above C on the right. **Workspace → Pin Reference Right** places a read-only reference beside the editor.

The `layout.save` and `layout.restore` methods take a workspace name. Saving records open buffers, tile arrangements, reading positions and the reference. Restoring uses the latest note contents. Use `layout.ls` to list names and `layout.cycle` to open the next workspace. Saving and restoring require full control.

Check `complete` on restore. A partial restore lists unavailable items in `missing`. A `warning` means the view opened but Scratch could not remember it for next launch. If nothing can open, the method returns an error and the current view stays put. Use another name with `layout.restore` if cycling encounters an unavailable workspace.

## MCP and skills

Run `scratch mcp setup` and add the printed configuration to your MCP host. The command prints the executable path and `mcp serve` arguments and leaves host settings alone. Use the same absolute `SCRATCH_FILE` for the app and client when running a custom library.

### Discover the built-in skill

Compatible clients can discover Scratch’s skill through the beta `io.modelcontextprotocol/skills` extension. The guide covers access, choosing a note, reading blocks, submitting changes for review and recovering from conflicts. It ships with the server. Discovery works with Scratch closed and gives no access to notes.

1. Check the server capabilities for the skills extension. Use `skills/list` to find `scratch` or `skills/get` with `uri` set to `skill://scratch/SKILL.md` to fetch its manifest.
2. Use `resources/read` with the same URI to read the instructions. Match each file’s byte length and SHA-256 digest to its manifest entry.
3. Fetch `skill://scratch/references/edits.md` or `skill://scratch/references/folio.md` as needed. Clients can also browse `skill://scratch` with `resources/directory/read`.

Hosts with standard MCP resource support can use `resources/list` and `resources/read` directly. For agents that use the CLI, `scratch skill setup` separately installs the CLI guide under `~/.agents/skills/scratch`. The MCP server never reads that directory.

### Connect to the app

Call `whoami` to check for an existing grant. If needed, call `connect` and approve the request in Scratch. The adapter retains the token internally for that process. A host can also inherit an existing grant through the environment.

By default, `tools/list` returns up to 32 tools per page. Pass each `nextCursor` back as `params.cursor` until the response omits it. To show only Folio tools plus `connect` and `whoami`, run `scratch mcp setup --tool-prefix folio.`. The generated configuration passes the same option to `mcp serve`. This filters discovery only. Clients can still call unlisted tools by name, and Scratch checks the grant on every call.

Blood handles MCP over newline-delimited JSON on stdio. Handshake clients can negotiate `2025-06-18` or `2025-11-25`. Clients using `2026-07-28` send protocol metadata on each request and can use `server/discover` without a handshake. Scratch rejects input lines over 4 MiB and resumes at the next line. A cancellation read alongside a queued tool call can prevent dispatch. Once Scratch receives the call, cancellation cannot interrupt or undo it.

## Limits

Only local same-user Unix socket clients are accepted. No network listener is opened. The server limits concurrent connections to 24, including subscribers, and permits up to 16 grants. Up to 12 proposals can wait for review, with a combined 16 MiB of block text. Native modal dialogs may delay requests. Very large notes, expensive tools and image processing can still occupy the main thread. Large images use base64 PNG with a 2 MiB input limit. Agent access does not include running arbitrary shell commands, reading arbitrary file paths, sending HTTP requests, or accepting its own proposals.
