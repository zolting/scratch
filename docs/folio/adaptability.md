# How far can a page stretch?

See the [current Folio guide](guide.md) for the features included in this build. The studies below also describe future work.

[Language proposal](design.md) · [Seven Paper studies](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa1) · [PDF](../../Demos/Folio/Concepts.pdf) · [Example sources](../../Demos/Folio)

**Second design round.** My recommendation is to give Folio three verbs a reader can discover by selecting something on a page. **Show as** changes the representation. **Try with** previews an alternative. **Repeat for** makes one version per row. All three preserve links to the original writing.

Imagine a theatre director selecting a column of durations and choosing **Show as → Timeline**. The same action gives a cook a dinner plan and a photographer a call sheet. Now try a different closing time. The document can show which cues moved, what stayed fixed and where the plan stopped fitting. That combination is the part worth building.

## One worked example, five different documents

[The second tape](../../Demos/Folio/SecondTape.folio) has one [six-row script](../../Demos/Folio/script.csv). Each line has a duration, a voice and some text. The source in this design round reads

```text
# The second tape

::let role "Rehearse" = "Mara" from "Full cast", "Mara", "Ivo"
::let lines = @script[voice=role]

::show @script as timeline by seconds
::show lines as recall with prompt = previous.text, answer = text
```

| Situation | What the same document becomes |
| --- | --- |
| Writer at a desk | Full cast in order. Edit the dialogue at its source while watching the running time. |
| Actor with a narrow tile | The previous speaker’s line, a hidden response and **Reveal**. One cue at a time, with large type. |
| Sound desk | A 32-second strip. Selecting the wind effect jumps to the corresponding row. |
| Director comparing cuts | Try holding the first pause for three seconds longer. See the new start of every affected line before committing. |
| Understudy taking a printout | Export just the chosen role’s cues and responses after previewing the included text. |

There is no “radio play” mode. The same prompt and answer mapping can rehearse vocabulary, interview responses or the next step in a repair. The source can be a hand-written Markdown table. The actor never needs to see CSV.

For Mara, the first prompt comes from Ivo at 00:07. The response begins at 00:12. Resolve `previous` in original order **before** filtering for Mara. A practice view hides both answers in all linked projections within that page until revealed. Keep hidden text out of its accessibility labels and ordinary Page copies. Opening Source still reveals the script. Choosing Full cast matches no speaking role, leaves every row visible and hides the empty practice view. Reveal and Skip affect session state only.

## The proposed language changes

This is a competing spelling for the first proposal. Keep the original studies reproducible while we test which parts people actually type. Do not ship two ways to express every feature.

| Intent | Proposed text | What becomes possible |
| --- | --- | --- |
| An unanswered input | `::let owner "Who has the key?" = ?` | The page names the missing fact. Independent sections work. |
| A choice | `::let size "Size" = "M" from "S", "M", "L"` | A menu or segmented control. A boolean pair can use a switch. |
| A bounded number | `::let guests "Guests" = 6 from 2..12` | Scrub directly in prose, or step with the keyboard. |
| A saved selection | `::let ready = @orders[state="ready"]` | Reuse the same rows in a table, label sheet or count. |
| A view | `::show ready as table` | Change how something is displayed without copying its rows. |
| A new scenario | `{{copies with price = 14}}` | Compute an alternate answer next to the current one, without writing to price. |
| A variation per row | `::show #part for p in #cast` | One source section becomes many individually reviewable handouts. |
| A visual reference | `[[@plan(39%,24%)\|Window wall]]` | A passage points to a place within an image. Select either end to find the other. |

### Inputs can be unknown

An unanswered input carries its label and its source range. A dependent result shows **Needs guest count**. Two formulas using it produce one request for an answer. Keep invalid syntax, a legitimate empty result, restricted access and an unanswered question distinct. An unavailable value cannot produce a passing check. If a choice disappears from a source list, preserve the old literal and offer a correction. Never silently pick the first entry.

Keep the field’s current literal on the left of `from`. A range has inclusive integer bounds with a default step of one. A list supplies distinct, same-type choices. A named column can supply that list. The editor chooses a control from the type, number of choices, available space and accessibility settings. A drag previews intermediate states, release commits one change, Escape cancels. An agent can propose an answer, and a person can leave it open.

### A section is the reusable unit

Select a paragraph, choose **Repeat for** and point at a table. Scratch adds a name for the row and offers the available fields. A named section that is the body of a repeat appears once per selected row at the call site. Its definition remains editable in Source and the outline. Each invocation has its own bindings. A free name must resolve to a document binding or a supplied parameter. Diagnose missing and ambiguous names. There is no implicit search through other notes.

```text
::show #part for p in #cast

## Part
You are **{{p.name}}**, the {{p.job}}.

{{p.clue}}
```

The [complete example](../../Demos/Folio/Handouts.folio) produces three mystery-party handouts. Editing “You are” changes all three. Editing a particular player’s clue changes one row. Offer **Edit wording for all 3** or **Edit Mara’s clue** at the point of interaction. Never silently turn a shared paragraph into three copies.

**One file per row** must build each export from the permitted rendered fields. Strip hidden rows, source data, metadata, comments and linked assets outside that selection. Preview each outgoing file and flag any references to other rows. Refuse unresolved or ambiguous exports. Including the original cast table in a handout spoils the game.

### Calculations can be tried in another context

`with` temporarily rebinds a named input for the duration of one expression or section. Resolve overrides in the caller, then reevaluate the dependent definitions in the new context. Reject conflicting bindings, recursive expansion and output above the materialization budget. Cache by source revision and normalized input tuple. Changing one row should invalidate that row and downstream aggregates.

The [Fjord hat](../../Demos/Folio/Fjord.folio) shows why this matters. One instruction is personalized for the selected size while the sizing table previews every option. At 22 stitches per 10 cm, the three sizes cast on 104, 112 and 120 stitches, all divisible by eight. Changing the gauge adjusts the instructions and the table. The proposal adds `first` for a nonempty ordered column and `round` for nearest integer with ties to even. A lookup intended to be unique should diagnose duplicates.

**Try with** generalizes the price proposal screen. A writer can compare two endings, a traveler can compare train departures, and a printmaker can compare three order quantities. The preview reports added and removed passages as well as numbers. Promote one scenario into the saved inputs or keep it in a comparison. Leave any ambiguous inverse edit to the person.

### A reference can point inside a thing

[The north room](../../Demos/Folio/NorthRoom.folio) links three passages to a [drawing](../../Demos/Folio/plan.svg). A spatial reference stores normalized coordinates in the oriented, uncropped image, measured from the top left. The window wall is at (234, 120) in the original 600 × 500 plan. On a half-size drawing it lands at (117, 60). Subtract letterboxing from pointer coordinates before conversion. Pin numbers follow document order and have accessible text labels.

Drag from an image into a paragraph to create the link. Drag the marker to adjust only its coordinate pair. Replace or crop the source and ask the author to confirm the location again. In a narrow tile show the focused crop beside its caption, with a route to the whole drawing. A sketch, garment pattern, star chart and marked-up screenshot all use this operation. Later, the same interaction could target a time range in audio or a rectangle on a PDF page.

### A view can change shape

- **Rows** come from Markdown tables, tasks, CSV, JSON arrays and selected sections. Rows retain origin, original order and revision. A filter preserves that identity. Missing CSV headers, duplicate fields, ragged rows and inconsistent numeric columns require correction before a typed calculation. Preserve leading zeros in text identifiers.
- **Show as** offers compatible views. A table needs rows, a board needs a category, a plot needs numeric pairs, a timeline needs durations or timestamps, recall needs prompts and answers. Offer a mapping for missing fields. An unsupported view shows its caption and underlying rows. Unknown syntax remains literal.
- **Timelines** add durations in source order, starting at zero unless given an end anchor. Working backward subtracts the total, then lays out the rows forward. [Soundcheck](../../Demos/Folio/Soundcheck.folio) needs 105 minutes. Doors at 20:00 mean start at 18:15. Move doors to 19:30 and start at 17:45. Show an explicit day offset across midnight. Reject negative durations. Never set a calendar event or start a timer on open.
- **Editing through a view** requires exactly one writable origin. Dragging a board item can change its category field. Stretching a duration can change the literal seconds. Editing a total only opens its ingredients. Show the affected rows before a bulk edit. New records use an explicit Add action, a preview and a single transaction.
- **Width and intent are separate.** A narrow table folds into labeled rows. A narrow plot retains the selected point and a table alternative. A brief collects headings, unresolved questions, failed checks and outstanding tasks in source order. A presentation follows section boundaries. No automatic summarization, inferred facts or authored breakpoints.

## What to explore next

| A person trying to… | Combine these features | The detail that makes it useful |
| --- | --- | --- |
| Try two endings for an essay | A choice, section references and a word count | Compare only the passages affected by a new ending, including repeated lines. |
| Learn a passage in another language | A bilingual table, recall and an audio range | Reverse prompt and answer for speaking practice. |
| Plan a rainy weekend | A weather choice, a conditional passage and a route map | Swap the walk for a museum and see which bookings still need attention. |
| Compare apartments | Weighted inputs, rows and pins on floor plans | See which preference actually reverses the ranking. |
| Schedule a meal | Servings, ingredient quantities, tasks and a backward timeline | Change dinner time without copying the shopping list. |
| Coordinate a photo shoot | Location pins, a shot list and per-person sheets | Generate a handout for each crew member with their own arrival time. |
| Teach a workshop | Sections, presentation view, recall and private facilitator notes | Preview exactly what will be visible on the projector. |
| Maintain a field journal | A one-row form, append confirmation, photos and a plot | Record another observation from the same page used to inspect the trend. |
| Transpose a song | A key choice, a pitch lookup table and a section per verse | Keep the capo instructions and chord labels synchronized. |
| Run a handover | A brief, unknown inputs, checked claims and a frozen copy | Compare what the next shift inherited with what has changed since. |
| Review a design with an agent | Visual anchors, local proposals and a before/after comparison | “Move this label” points to the exact region the reviewer was looking at. |
| Make a small catalogue | A repeated section and linked images | Fix one caption style and preview every affected page before exporting. |

Some combinations need additional capabilities, such as text statistics, conditional passages, audio anchors and appendable forms. Treat them as experiments. Each should earn its place across multiple kinds of document.

## What would feel new in Scratch

**Follow a value across tiles.** Hold Option over a result to emphasize its inputs in place, even in another visible tile. Highlight only the selected path. Offer the same action from the keyboard. Drop a column, heading or image point into a sentence and choose link, live excerpt or frozen copy.

**Compare a decision from both ends.** Select a result and ask “Which of my choices would put this below 40?” For explicit, bounded choices, evaluate each permitted value locally and present the satisfying options with their other consequences. No solution is a valid answer. With Nightfall at 100 copies and a $600 bill, $12, $14 and $16 require 50, 43 and 38 sales. Only $16 meets that goal. Applying it is still a separate action.

**Make uncertainty useful.** Show all open inputs, assumptions, objections and stale passages together. Selecting one jumps to the smallest place that can resolve it. An agent can prepare a note with unfilled fields and explain which conclusions depend on them. A person can answer those questions months later with no agent session.

**Follow the work from draft to handoff.** Reuse a single source in a private annotated view, a presentation, a checklist and a shareable snapshot. Hold a snapshot next to the current version and highlight changed facts. Keep shared files independent of the live library. Use an explicit export preview for privacy.

## Limits and experiments

Keep templates local and finite. No executable plugins, author-supplied CSS, background jobs or implicit network reads. Bound repeat expansion by total generated rows and bytes across all nesting. Detect cyclic views before rendering. Reject ambiguous write-through. At scale, retain the source and offer a smaller selection. A specialized notation such as sheet music can live in a literal fenced block until it has a suitable viewer.

Before committing to the grammar, test these tasks with people who have never seen it.

1. Starting with a normal note, make a passage reusable without typing a directive. Can the writer predict which copy an edit will change?
2. Hand an actor the rehearsal tile at 360 pt. Can they practice, reveal and skip without accidentally seeing the answer, including with VoiceOver?
3. Change a source while someone is previewing a scenario. Can they tell which results went stale, and return to their original reading position?
4. Give a recipient one mystery handout. Can they recover a different player’s clue from the exported bytes, metadata or attachments? They must not be able to.
5. Remove the agent connection and go offline. Every example should still work. Reconnecting should add proposed edits and explanations without changing the source language.

The first prototype I would put in someone’s hands is **Friday → Nightfall → The second tape**. It starts with familiar writing, introduces one live choice, then demonstrates a whole new activity assembled from the same parts.

The [research and coordination study](research.md) applies these ideas to an evidence review with three assignments.
