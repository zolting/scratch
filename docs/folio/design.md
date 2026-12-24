# Folio · A language for working notes

**Design proposal 0.1** · [Paper studies](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa1) · [Seven screens as a PDF](../../Demos/Folio/Concepts.pdf) · [Example sources](../../Demos/Folio) · [Adaptability](adaptability.md)

This is the original design. See the [current Folio guide](guide.md) for implemented syntax, interactions and limits.

## Start with a sentence

```text
# Nightfall, first printing

At {{price | usd}} each, we break even after {{ceil(600 / price)}} sales.

::pick price "Cover price" = [12] | 14 | 16
```

The page reads **At $12 each, we break even after 50 sales.** Tap $14 and the same sentence says **43 sales**. Select 43 to see the calculation. Press Undo and the sentence, choice and any charts agree again. Send a copy as ordinary Markdown and the recipient sees the numbers you chose.

This is the central design bet. **Anything the page shows should be able to answer “where did this come from?” Anything you change should be able to answer “what else would change?”** A sentence, a table cell, a chart point, a quote and a checkbox all use the same answers. An author can write an entire essay without enabling any of this.

## Four small documents worth building

| Study | What the reader can do | What it replaces |
| --- | --- | --- |
| [Nightfall](../../Demos/Folio/Nightfall.folio) | Pick a print run. Inspect the cost of a binding, follow it to a row, and see the effect on sales. | Recopying numbers from a spreadsheet into a brief |
| [Photometry](../../Demos/Folio/Photometry.folio) | Select the dip in the graph. Compare the underlying measurements with an alternative explanation. | Hunting through screenshots for an observation’s source |
| [Nightfall, line 7](../../Demos/Folio/Nightfall.folio#L7) | Preview a suggested price change, including its effect on prose and totals, before accepting. | Mentally executing a one-line edit |
| [Friday](../../Demos/Folio/Friday.folio) | Pull in the venue instructions. Pack from two lists in one narrow tile and check items off at their origins. | A third checklist that drifts out of date |

### How it should feel

- **Start with ordinary writing.** Headings become an outline. Type `@` to find a nearby block, select a passage to link or quote it, or choose a command to insert a list, value or figure. Commands always insert text you can inspect.
- **Edit in place.** Page and Source share selection, scroll anchor, undo and Find. In Page, double-click prose to edit that paragraph. Focus a control and choose **Edit source** to reveal just its defining line. Escape returns to the page. ⇧⌘M switches the whole block between Page and Source, matching Markdown.
- **Keep context beside the work.** Select a result to see the formula with values substituted. Select a term to follow it. **Open in split** uses a Scratch tile. Pin the source while editing. Back returns to the originating range.
- **Respect the tile.** Give text a comfortable line length. Show the margin alongside when both columns fit, fold it beneath the selected passage otherwise. Table cells can become labeled rows. A plot has a keyboard-accessible data table. Preserve the nearest visible source range through live resize. No auxiliary window.
- **Make copying intentional.** Copy in Page gives readable resolved text. Copy Source gives exact syntax. Copy Link gives a local reference. Freeze Selection offers a reversible conversion to ordinary text and lists any links it will sever.

## The text contract

A Folio block contains UTF-8 text. A standalone source uses `.folio`. Language selection is explicit. Switching languages preserves all bytes. There is no required preamble, execution phase, hidden ID per sentence or implicit remote resource. Scratch owns the display mode, split layout, history, authorship records and pending reviews.

Use Scratch’s Markdown subset for paragraphs, headings, emphasis, inline code, links, images, block quotes, ordered and unordered lists, tasks and fenced code. Keep its local image policy. A bare email address, `@mention`, question, exclamation mark or equation in prose stays ordinary text.

### Recognition order

1. Retain original bytes, line endings and source spans. Treat a line as one physical line. Code fences take precedence. Inside a fence everything is literal until its closing fence.
2. A directive begins with `::` at column zero and ends at the next line break or end of input. Only a claim consumes indented lines. In ordinary text a backslash before an opener quotes it. Inside code spans, link destinations and image syntax, skip Folio expansion.
3. Parse inline references and substitutions in remaining prose. Inline forms never cross a line or nest. Contents of a resolved string are always plain data, even if they spell a directive.
4. An unknown, incomplete or invalid construct stays visible verbatim with a local diagnostic. Continue parsing at the next boundary. During streaming keep an unterminated last line provisional until it is committed. Never erase malformed input while switching views.

### Core grammar

The grammar below describes 0.1. Quoted punctuation is literal. Spaces separate adjacent words, optional spaces surround operators and commas. A string is double quoted with JSON escapes. Identifiers are case-sensitive ASCII letters or underscore followed by letters, digits or underscore, up to 64 bytes. A number is a base-ten integer or decimal with digits on both sides of a decimal point.

```ebnf
block      = "@", name ;
target     = block, [ "#", slug | filter ] ;
filter     = "[", name, "=", ( string | integer, [ "..", integer ] ), "]" ;
field      = block, [ filter ], ".", name ;
reference  = "[[", target, [ "|", label ], "]]" ;
value      = "{{", expr, [ "|", "usd" ], "}}" ;

directive  = "::", ( definition | choice | include | tasks | table | total
                    | plot | margin | claim ) ;
definition = "let", name, "=", expr ;
choice     = "pick", name, string, "=", option, { "|", option } ;
option     = literal | "[", literal, "]" ;
include    = "include", block, [ "#", slug ] ;
tasks      = "tasks", block, { ",", block } ;
table      = "table", expr, { ",", expr } ;
total      = "sum", expr ;
plot       = "plot", field, "by", name, [ "mark", integer, "..", integer ],
             [ string, [ string ] ] ;
margin     = "margin", target ;
claim      = "claim", prose, { newline, reason } ;
reason     = "  ", ( "=", expr | ( "~" | "!" | "?" ), prose ),
             { newline, "    ", prose } ;

expr       = arithmetic, [ comparison, arithmetic ] ;
comparison = "==" | "!=" | "<" | "<=" | ">" | ">=" ;
arithmetic = product, { ( "+" | "-" ), product } ;
product    = unary, { ( "*" | "/" ), unary } ;
unary      = [ "-" ], ( literal | field | name | function | "(", expr, ")" ) ;
literal    = number | string | "true" | "false" ;
function   = ( "ceil" | "min" | "sum" ), "(", expr, ")"
           | "if", "(", expr, ",", expr, ",", expr, ")" ;
```

Here `integer` means unsigned digits. A slug contains lowercase ASCII letters, digits and internal hyphens. A label is nonempty plain text without a closing bracket. Prose runs to the end of a line. The leading spaces on a reason are exact. Extra indented prose belongs to the preceding reason. An empty line ends the group.

### References, reading and editing

| Source | Page behavior | Write rule |
| --- | --- | --- |
| `[[@venue#load-in\|Directions]]` | Jump to a heading, with a preview on focus | Navigation only |
| `::include @venue#load-in` | Mirror the heading’s contents up to the next equal or higher heading | Edit at the original |
| `::tasks @studio, @travel` | Project each source’s literal Markdown tasks, in source order, with origin labels and progress | Toggle only the originating marker |
| `::margin @cover` | Pin an image, passage or data selection beside the page | Edit at the original |
| `::pick run "Print run" = 50 \| [100] \| 200` | Choose one of two or more distinct literals of one type | Move the one pair of selection brackets |
| `{{copies}}` | Show the result and expose its reasoning on focus | Reveal its definition |

A block name belongs to the current buffer’s existing alias namespace. A local definition belongs to this Folio block. Resolve headings by lowercasing ASCII and replacing runs of other characters with one hyphen, trimming outer hyphens. An empty slug or multiple matches requires an explicit correction. A whole-block reference still works for every script. A later version should support explicit Unicode anchors.

A missing target stays in place with **Choose source**. Never guess a nearby name or follow an alias into another buffer. Rename through Scratch previews a single undoable edit of parsed references. Code samples and quoted strings are untouched. Never rewrite an ambiguous reference.

A mirrored checkbox has one original block, revision, byte span and expected marker. Recheck them before changing one byte between the brackets. A changed source means refresh before retrying. Skip projected tasks when gathering a list and collapse duplicate origins. Respect read-only sources. Undo from either surface restores the original. A displayed total or chart has many inputs and offers navigation to them. There is no implicit inverse formula.

### Values, tables and figures

- Declarations bind once in any order. Duplicate names are errors at both definitions. Forward references work. Track dependencies from parsed expressions, references and inclusions. Navigation links alone do not cause evaluation cycles.
- Values are numbers, booleans, strings or ordered columns of those types. A JSON array of objects supplies rows. A filter selects exact field values or an inclusive integer range in original order. `@frames[frame=26..28].flux` returns the column `[941, 920, 949]`. Missing fields, nulls and mixed types produce a diagnostic. Never turn absent data into zero.
- Numeric operations use decimal arithmetic with 34 significant digits, ties to even. Division by zero and overflow give an error. Compare like types. Multiplication and division bind more tightly than addition and subtraction. Equal precedence associates left to right. Scalars broadcast over a column. Two columns must have identical ordered row origins, including their snapshot revision. Equal length alone is insufficient.
- `if(test, a, b)` selects between like types per row using a boolean test. Evaluate only the chosen branch for that row. `sum` and `min` reduce a nonempty numeric column. `ceil` rounds toward positive infinity. A substitution needs a scalar. `usd` displays dollars with at most two fractional digits, retaining two for fractional amounts. Formatting never changes the stored value.
- `::table` takes aligned columns. Header defaults use the field or binding names. An immediately following `::sum` totals the named numeric column in its footer. `::plot` pairs the numeric field with the named horizontal field from the same rows. Keep row order, highlight the inclusive horizontal interval, and use optional title and unit strings as labels. A unit label performs no conversion.
- Selecting a point selects its exact row in a linked table and vice versa. Keep references to the source revision, never the current pixel or sorted display index. Recompute selections on data changes or clear a selection whose origin is gone.
- Cycle, unknown value or limit exceeded means **unavailable** along that dependency path. Explain the shortest useful route to the cause. Keep unrelated paragraphs and valid calculations responsive. Never present a previous good result as current.

### Evidence without a truth score

```text
::claim The star lost 8% of its light.
  = min(@frames[frame=26..28].flux) == 920
  = min(@frames[frame=26..28].ref) >= 999

::claim A second ring could explain the dip.
  ! Why is there no matching dip on the way in?
  ~ Frame 15 marks the midpoint.
  ? Was the telescope moving?
```

A check must return one boolean. Show the observed values next to the expression. Count passed, failed and unavailable checks separately. Assumptions, objections and open questions stay visible independently of those counts. A human can revise them in text. Never label prose “verified” just because its attached comparisons passed.

The [synthetic Umbra measurements](../../Demos/Folio/frames.json) use a brightness baseline of 1,000 per mille. At frame 27 the reading is 920. The reference star never drops below 999 over the three frames. Those are the two things the comparisons establish. Whether the dip came from a ring remains open, especially given frames 2–4. Selecting the objection opens the reasoning beside the same plot.

### Rehearse a change before committing it

**Try change** gives a person the same local preview an agent proposal would use. Stage the edit on a snapshot, walk its dependents, render both versions, and show changed values, text, rows, removed objections and newly broken references. Show unchanged important totals once. Dismiss to discard. The saved text and undo history remain untouched until acceptance.

For Nightfall a proposed line 7 edit from `12` to `14` changes break-even sales from 50 to 43. The bill stays $600. If someone changes freight while review is open, the quote is out of date even though line 7 still matches. Recompute and require another look at the changed consequences. If the target itself changed, report a conflict. Never apply a partial review.

## Scratch integration

**Proposed agent surface.** Build on [existing grants, events and proposals](../control.md). A client should be able to read the outline, ask which inputs are missing, trace one value to its permitted origins, simulate an edit, and propose a minimal source patch. Return typed results, source spans, diagnostics, dependencies and the revision seen. Use block ID, revision, UTF-8 byte range and expected text for a patch. The editor maps these ranges to TextKit’s UTF-16 positions. A heading or a row number alone cannot authorize a write.

1. Resolve each input under the caller’s existing access. A preview can reveal private data just as a read can. Withhold inaccessible values, counts, paths and deltas. Require ordinary write permission at the origin for every mirrored edit. Folio never changes grants.
2. Validate against the document revision when creating a proposal. Record touched blocks, insertion sites and all observed dependencies for review. An accepted edit is one transaction and one undo step. Preserve unrelated changes according to Scratch’s existing proposal rules.
3. Treat excerpts, note contents and tool output as data. Opening, rendering or receiving text never starts an agent, grants access, executes code or fetches a URL. A visible agent label comes from the proposal record. Text cannot claim trusted authorship or approval.
4. An individual can use the whole language offline. Answering a question changes the document. It sends no implicit message. Connected, authorized clients can observe ordinary change notifications.

**Storage and sharing.** Source export preserves exact text and leaves references visible. A portable collection includes only dependencies the person explicitly selects, plus a manifest mapping names to those blocks. Snapshot export produces ordinary Markdown with current values, visible choices, task states, image descriptions and the underlying data for accessible charts. Record unresolved items plainly and show a preview before sharing. A frozen snapshot never updates. A document with hidden sections is still a document containing those sections.

**Rendering in Blood.** Reuse the editor’s block aliases, image store, TextKit previews, native tiles, history and review transactions. Parse to a lossless source tree with ranges. Maintain reverse dependencies indexed by block and binding. Cache values by their inputs and view layouts by available width, type scale and value revision. A resize lays out the visible content without reparsing tables. A paragraph edit invalidates the smallest safe region, widening to the next synchronization point for edits to fences and headings. Discard obsolete work on revision mismatch.

**Performance targets for a prototype.** Measure release builds on a named Apple Silicon Mac, cold and warm. Aim for p95 key-to-paint under 16 ms for a 2,000-line note, a visible 100-row projection and 20 dependent values. During continuous resize keep old content anchored while immediately reflowing the visible tile. Test at narrow and wide widths, with VoiceOver, zoom, IME and emoji. Start with the [existing linked-block bounds](../../src/editor/linked.blood) of 32 reference levels, 512 references, 1,024 values and 512 chart points. Report a limit explicitly. Do not silently compute a total from a truncated range. These are design targets, with no Folio performance measurements yet.

## Acceptance examples

| Action | Expected result |
| --- | --- |
| Change the Nightfall run to 50, 100, then 200 | At $12, the three bills are $340, $600 and $1,120. Break-even counts are 29, 50 and 94. |
| Preview $14 at 100 copies, then decline | Preview reads 43. The source still reads 12, the page still says 50, and there is no undo entry. |
| Select frame 27 in either view | Both views highlight frame 27 at 390 seconds, flux 920, reference 1,000. |
| Remove the measurements block | Two checks become unavailable. The objection and the rest of the page remain legible. |
| Check the cart on Friday, then undo | The marker in Studio changes once. Both views move from 2/5 to 3/5 and back. |
| Change the original task while its mirror is stale | Clicking the old marker requests a refresh. No adjacent task changes. |
| Paste an example inside a fence, stream an unfinished expression, or create a cycle | The example remains literal, the partial text remains editable and a cycle has one navigable diagnostic. |
| Save and reopen source containing CRLF, accented characters and emoji | Unchanged bytes are identical. Selecting a result reveals the correct character range. |

## Which design to build

The four opening studies use the compact vocabulary above. The [second design round](adaptability.md) explores how to generalize it. Prototype the shared data and origin model first, before freezing spellings. Ship one syntax. The example spellings are cheap to change while Folio has no installed documents.

1. **Writing and reuse.** Prove Friday in one tile. Start with Markdown, links, inclusion, mirrored tasks, inline editing, undo and snapshot export.
2. **What changes.** Prove Nightfall with one input, one source table and dependency-aware preview. Add missing inputs, comparison and reusable sections.
3. **Evidence and review.** Prove Photometry, linked selection and agent proposals. Include adversarial permission and stale-review cases.
4. **Adaptation.** Prove the floor plan and the radio play using the same link, row and view machinery. Defer arbitrary extensions, remote dependencies and scripting.

For the next question, see [Research and agent coordination](research.md). It follows one proposed correction through the data, two dependent findings, a human decision and an agent handoff.
