# Folio in Scratch

Folio is a plain-text block language for notes that calculate, show data and accept changes in place. The diagram, controls and prose share the same source. An edit from the reader changes a line in that source, so Undo, review and autosave still work.

## Explore a live document

Open the [demo library](../../Demos/Next/README.md) or choose **Tools → Folio → Chart This Table** in a CSV, JSON or Markdown table block. Select a numeric column name first to make it the initial series. The new page reads the original table by name. One Undo removes the chart and any name it added.

- **Drag** an underlined ranged number in prose, or a plot, metric, progress bar or canvas with a `scrub` binding. Release to save one edit.
- **Option-click** a computed number in prose to inspect its inputs. Option-click **Apply** to review a plan before accepting.
- **Command-click** a locally defined component element to jump to its source. **Command-drag** between siblings to exchange their entire branches. Generated lists, imported elements, conditions and moves between parents stay in source.
- **Tab** and **Shift-Tab** move between controls. Press **Space** or **Return** to activate one. With playback stopped, use **←** and **→** on a focused ranged control to step by one or hold **Shift** to step by ten.

| Goal | Reference |
| --- | --- |
| Draw a diagram or bind it to a control | [Mermaid](mermaid.md), [Flight Deck](../../Demos/Next/Flight.folio), [diagrams from data](mermaid-data.md) |
| Put controls inside nodes or watch an agent run | [Signal Lab](../../Demos/Next/Signal.folio), [workflow](../../Demos/Next/Run.folio), [report a live run](../control.md#report-a-live-run) |
| Build a responsive interface | [Components](components.md), [graphics](graphics.md), [libraries](libraries.md) |
| Replay measurements or try a different set of inputs | [Timelines](time.md), [scenarios and optimization](plans.md) |
| Trace claims, divide work or let an agent evaluate alternatives | [Evidence](evidence.md), [work queues](work.md), [agent tools](../control.md#read-and-try-a-folio-page) |
| Import an explicit snapshot or summarize a large CSV | [Sources](sources.md), [file windows](window.md) |

## Try it in a minute

Choose **Tools → Folio → Insert Interactive Example**. Drag the quantity, turn off the foil cover and change the run size. The print bill and break-even point update together. Undo once to restore the previous value. Use **⇧⌘M** to see what changed in the source.

To start from scratch, choose **Folio** in a block header. Paste this and press **⇧⌘M**.

```text
# First printing

::pick price "Cover price" = [12] | 14 | 16
::let bill = 600

At {{price | usd}} each, we break even after **{{ceil(bill / price)}}** sales.
```

Choose 14 to change the estimate from 50 sales to 43. Option-click a choice to preview its impact before saving. **Tools → Folio → Try a Line Change…** does the same from a source line. Double-click ordinary text to edit the page. Tab and Shift-Tab visit actions in the reader. Return or Space activates one. On a slider, keyboard activation opens a numeric field.

## Compose an interface

```text
::data
::let copies = 80 from 20..200
::let foil = true
::let cost = 95 + copies * if(foil, 4.5, 3)
::end

::ui gap=14
card pad=20
  title | {{copies}} copies
  slider bind=copies | Print run
  toggle bind=foil | Foil cover
  metric color=positive | {{cost | usd}}
  when cost > 600
    caption | Over the printing budget
  row gap=8
    for n in 1..3
      button set=copies value=n*50 | {{n * 50}} copies
::end
```

`::data` keeps declarations and pipe tables in scope without printing them on the page. Outside it, a range or choice also gets a standard text control. The control can be edited even while reading a page. Dragging a slider previews values locally and commits one edit on release. Escape cancels. Inputs open a value prompt.

Use **[Components](components.md)** for reusable parts, slots, grid sizing, styles and data binding. The [Studio source](../../Demos/Folio/Studio.folio) has a kiln budget, session picker, schedule, editable host and conditional pricing. Components use a native Blood layout engine. They have no JavaScript, browser DOM, network fetches or arbitrary CSS. Each page can mount up to four UI sections with up to 512 nodes each. Very tall sections show a clipping notice. Split them into separate sections or blocks.

## Choose a working example

[Open the gallery](../../Demos/Folio/Gallery/README.md) in its own writable library. The [gallery folder](../../Demos/Folio/Gallery/) contains all ten tabs and their local sources. The examples use fictional data.

| Try this | Where to look |
| --- | --- |
| Bind calculations to columns of a named JSON block and test a price | [Nightfall](../../Demos/Folio/Nightfall.folio) |
| Plot measurements and attach pass/fail comparisons to prose | [Photometry](../../Demos/Folio/Photometry.folio) |
| Collect tasks from several Markdown blocks, then check one off in the original | [Friday](../../Demos/Folio/Friday.folio) |
| Connect instructions to points on a plan | [North Room](../../Demos/Folio/NorthRoom.folio) |
| Use a CSV script as a timeline and a set of practice cues | [Second Tape](../../Demos/Folio/SecondTape.folio) |
| Keep assumptions and dissent next to tested claims, assign work and review it | [Evidence Review](../../Demos/Folio/Review.folio) and [work queues](work.md) |
| Compare variants without changing the selected one | [Fjord](../../Demos/Folio/Fjord.folio) |
| Work backwards from an end time and prompt for a missing answer | [Soundcheck](../../Demos/Folio/Soundcheck.folio) |
| Produce a separate Markdown note per row from a restricted template | [Handouts](../../Demos/Folio/Handouts.folio) |

## Use a page with an agent

The offline renderer works without opening a library. Pass every named companion explicitly.

```sh
./scratch folio render Demos/Folio/Studio.folio --strict
./scratch folio render Demos/Folio/Photometry.folio frames=Demos/Folio/frames.json --json --strict
```

A normal render prints Markdown. JSON also includes the compiled component trees, actions and checks. Strict mode exits 1 for missing answers, diagnostics or unsuccessful checks. Invalid arguments and unreadable files exit 2. A check tests its expression only. A passing comparison cannot establish the truth of the claim around it.

For a running library, use the [agent protocol](../control.md#read-and-try-a-folio-page). Start with `folio.brief`, take a guarded step, run `folio.try` against the current revision and pass the same steps to `proposal.new` for review. Use `detail=full` to inspect navigation targets or the full trial page. The preview does not modify the buffer. A work ledger records what people and agents write. It provides no identity verification, automatic assignment, exclusive locks, timed expiry or new access grants.

## Share a result

**Tools → Folio** offers source, a frozen Markdown snapshot and per-row handouts. A snapshot records the current values and leaves out alternative buttons. Keep the original buffer and its companion blocks for an interactive copy. Inspect handouts before sharing. The exporter flags some cross-row wording but cannot judge what a recipient should know.

The [original proposal](design.md), [adaptability studies](adaptability.md) and [research design](research.md) also describe ideas beyond this build. Examples include direct visual authoring, a trusted worker scheduler and isolated blind review.
