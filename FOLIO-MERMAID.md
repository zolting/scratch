# Mermaid in Scratch

Paste a fenced diagram into a **Folio** or **Markdown** block. Press **⇧⌘M** to switch between editable source and preview. The diagram appears where you wrote it. Drag a tile divider to resize it. A standalone **Mermaid** block also has a **Preview Diagram** action.

````markdown
```mermaid
flowchart LR
  A([Capture]) --> B{Clear?}
  B -->|Yes| C[(Archive)]
  B -.->|No| D[Retry]
```
````

Backticks and tildes both work. The fence label can be `mermaid` or `mmd`. The contents are literal, so `A{{Review}}` draws a hexagon. A fenced example inside a longer code fence stays code.

## Make it live

In Folio, use `::mermaid` for a diagram that reads the same values as the rest of the document. Move the slider and the split changes. Open [Downlink](Demos/Next/Downlink.folio) to see the same numbers drive both a flowchart and a pie.

```text
::data
::let done = 68 from 0..100
::end

::ui
slider bind=done | Reviewed   {{done}}%
::end

::mermaid Review queue
pie showData
  "Reviewed" : {{done}}
  "Remaining" : {{100 - done}}
::end
```

The optional text after `::mermaid` is the diagram's alternative text. In a live section, each `{{…}}` must yield a number, string or boolean. Keep substitutions short and on one line. Semicolons, `%%` and `-->` are rejected in values. Use literal fences for diagrams that need Mermaid's own double braces.

## Put controls inside a flowchart

Open **Flight Deck** in the [example library](Demos/Next/README.md). Click North or South to route the signal, press Play and drag Detail past 125%. Click Archive to open the dispatch log.

Here is a smaller standalone Folio page. Click either destination, then play the signal.

```text
::data
::let route = "B"
::let signal = 32 from 0..100
::let lens = 100 from 100..180
::end

::mermaid Packet routing
flowchart LR
  A([Relay]) --> B[North]
  A --> C[South]
  %% folio set B route = "B"
  %% folio set C route = "C"
  %% folio status B {{if(route == "B","active","idle")}}
  %% folio status C {{if(route == "C","active","idle")}}
  %% folio pulse A {{route}} {{signal / 100}}
  %% folio detail B 42 ms
  %% folio zoom B {{lens / 100}}
::end

::timeline signal duration=6 loop=true
::ui
slider bind=lens | Detail   {{lens}}%
::end
```

Use these comments inside a live section that begins with `flowchart` or `graph`. Live `agentflow-beta` sections also support `set`, `jump` and `status`. In ordinary Markdown, fenced Mermaid and named Mermaid blocks, they remain comments.

| Comment | What happens |
| --- | --- |
| `%% folio set A choice = "East"` | Clicking A updates a writable value. Types, ranges and choices are checked before any edit. |
| `%% folio jump A @report#results` | Clicking A opens a block or a heading. Each node can have one click action. |
| `%% folio status A running` | Highlights a step. Try `queued`, `running`, `blocked` and `done`. |
| `%% folio pulse A B 0.6` | Places a signal 60% along the first A → B path. Bind the fraction to a [timeline](FOLIO-TIME.md) to animate it. |
| `%% folio zoom A 1.5` | Focuses the view on A. The factor ranges from 1 to 4. |
| `%% folio detail A 23 ms` | Reveals a short annotation at 1.25×. Without a zoom directive, it appears in panels at least 480 points wide. |
| `%% folio pin A 90 46` | Places the center of A at a position in diagram coordinates, within the canvas. |

**⌘-drag** a node to empty space in the same diagram to write a pin. Drop it on another node to add a directed edge. The source updates on release. **⌘Z** reverts one gesture.

**Right-click** the background of a local `::mermaid` flowchart to place a node or reset all positions. Right-click a node to rename its label, add a connected node, connect, reconnect, unlink, reset its position or delete it. Renaming keeps the node ID and its references intact. Each successful edit is one undo step.

Use **Show in Source** for calculated IDs and edges, computed pins and indented labels. Scratch checks the resulting graph and page before applying an edit. Imported diagrams, fenced examples and diagrams generated from data stay linked to their original sources. A frozen Markdown export retains the resolved graph and omits the interactive controls.

## Navigate a diagram

Pinch or hold **⌥** while scrolling to zoom at the pointer. Once zoomed, scroll with two fingers to pan. Smart magnify or **⌥-double-click** toggles between a closer view and the original framing. At the original framing, scrolling moves the page. The view follows the preview through resize and live updates. Camera gestures leave source and undo history alone.

The camera goes from 0.2× to 24× and can pan up to 1,000 drawing widths or heights from its origin. It acts on the outer drawing. Open a nested diagram to work on it separately.

## Put a component inside a node

In **Signal Lab**, drag Gain inside the input node. Its value changes the plot in the next node. Try grabbing the plot to move the playhead. The diagram uses the same [components](FOLIO-COMPONENTS.md), expressions and controls as the rest of the page.

```text
::data
::let level = 45 from 0..100
::end

::component dial title
caption | {{title}}
slider bind=level | Level   ·   {{level}}%
::end

::mermaid Output
flowchart LR
  A[Input] --> B[{{level}}%]
  %% folio embed A 220 110 use dial title="Input gain"
::end
```

Write `%% folio embed ID WIDTH HEIGHT use NAME` with the same arguments as a component call, including imported components. Use `%% folio embed B 260 160 @scope` for a named Mermaid or Image block in this buffer. Click the result to open that block. An explicit `jump` or `set` overrides that default. The inner drawing is literal Mermaid, so it cannot embed itself. Only local library images are loaded.

Width and height reserve space before the editor routes edges. Width accepts 120–960 diagram units and height accepts 64–960. Content scales to fit. Each diagram can hold eight panels within the shared 512-node drawing budget. The ordinary node label is the fallback in exported Mermaid. Put calculations in the component body or pass expressions as arguments. Write the embed declaration literally.

## Generate diagrams from rows

```text
::mermaid from @telemetry xychart x=minute bar=frames line=verified
::mermaid from @traffic sankey source=sender target=receiver value=bytes
::mermaid from #assignments workflow LR
```

Each of these is a single line. A workflow can read either a status column or the ledger behind a [work queue](FOLIO-WORK.md). It reflects changes recorded by people or agents in the document. Rendering never starts an agent. See [diagrams from data](FOLIO-MERMAID-DATA.md) for CSV, JSON, queries, filters, calculated columns and research tables.

## Compare versions

Give two Mermaid blocks distinct aliases and add `::mermaid diff @before @after` to a Folio page. For a saved snapshot, open Versions, select a Mermaid or Folio block and choose **Diagram Diff**. Scratch matches the current block by ID, even after reordering. For Folio, it evaluates each version with its own inputs and compares the first changed diagram in document order. If diagram counts differ, use named blocks to select the pair. Comparison leaves both versions untouched.

Flowcharts and state diagrams highlight changed nodes and edges in one drawing. Other families compare rendered shapes and labels alongside the source changes. The comparison may show only the current drawing or a list when the two drawings exceed the scene limit. In Versions, choose **Transition** to play the change, **Replay** to repeat it, **Compare** to inspect it or **Text Diff** to return to the source. Large or slow transitions use a fade. With motion disabled, the comparison opens still.

You can also play or scrub a transition in your note. The expression after `at` runs from 0 (before) to 1 (after). Give two Mermaid blocks the aliases `before` and `after`.

```text
::let position = 0 from 0..100
::mermaid diff @before @after at position / 100
::timeline position duration=3
```

Comparisons of live pages use resolved Mermaid. Moving a pin, changing a camera or editing only the embedded component leaves the underlying Mermaid source unchanged.


## Share one diagram across notes

Give a **Mermaid** block the alias `protocol`. In another Folio block in the same buffer, put `::mermaid @protocol` on a line by itself. It needs no closing directive. Editing the named block updates the preview. An alias pointing at another language produces a diagnostic.

A frozen Markdown copy keeps a fenced diagram with the current values substituted. For a reproducible command-line check, run `./scratch folio render Demos/Next/Downlink.folio --strict --json`. The figure includes the resolved `mermaid` source, caption and native drawing instructions.

## Supported syntax

The renderer implements a subset of each family. Parsing, layout and drawing are written in Blood. It uses Scratch's native text and vector graphics, with no browser, JavaScript runtime, network requests or external diagram process.

| Header | What to try |
| --- | --- |
| `flowchart`, `graph` | TD, TB, BT, LR, RL, chains, fan-out with `&`, labels, dotted or thick arrows, return paths, decisions, cylinders, nested subgraphs, modern shapes, classes and edge styles |
| `stateDiagram-v2`, `stateDiagram` | Start and end markers, named states, descriptions, choices, forks, joins, composite states, concurrent regions and notes |
| `sequenceDiagram` | Actors, participants, aliases, numbering, activations, groups, creation, destruction, notes and nested fragments. See [Relay protocol](Demos/Next/Protocol.folio) |
| `classDiagram` | Attributes, methods, inheritance, associations, multiplicities, namespaces |
| `erDiagram` | Entities, key fields, aliases and cardinalities |
| `requirementDiagram` | Requirements, elements and labeled relationships. Put each property on a line. See the [Mermaid syntax reference](https://mermaid.js.org/syntax/requirementDiagram.html) |
| `mindmap` | Indented branches and shaped nodes |
| `gitGraph` | Commits, branches, checkout, merges and tags |
| `gantt` | Dated tasks, dependencies, milestones and sections. Give the first task a start date. Times are UTC |
| `timeline` | Periods, sections and multiple events |
| `journey` | Sections, actor lists and whole-number scores from 1 to 5 |
| `pie` | Quoted labels, nonnegative values, optional `showData` and title |
| `xychart`, `xychart-beta` | Categories, ranges, grouped bars, lines and annotations |
| `quadrantChart` | Axes, quadrant captions and labeled points |
| `sankey-beta`, `sankey` | One CSV row per flow, ordered source, destination, positive weight. Cycles are rejected |
| `architecture-beta`, `block` | Services and junctions, groups, columns, nested blocks and directional links |
| `agentflow-beta` | Agent frames, steps, tools, references, failure paths and collapsed groups |
| `C4Context`, `C4Container`, `C4Component`, `C4Dynamic`, `C4Deployment`, `usecase-beta` | Architecture views, boundaries, actors and relationships |
| `kanban`, `swimlane-beta`, `eventmodeling` | Boards with metadata, steps in lanes and linked event frames |
| `radar-beta`, `treemap-beta`, `venn-beta` | Multiseries axes, weighted hierarchies and overlapping sets |
| `json`, `yaml`, `treeView-beta`, `packet` | Structured values, annotated trees and bit ranges |
| `zenuml`, `railroad-ebnf-beta`, `railroad-abnf-beta`, `railroad-peg-beta` | Nested calls and syntax diagrams |
| `wardley-beta`, `cynefin-beta`, `ishikawa-beta` | Strategy maps, decision domains and fishbone diagrams |
| `info` | Renderer information |

## Boundaries

- Scratch draws native scenes in Blood. It uses the current appearance unless a supported theme is requested. Leading front matter and init directives accept a limited set of colors and font families. HTML, scripts, external resources, arbitrary CSS and Mermaid click callbacks never run.
- Dense diagrams shrink in narrow tiles. Some layouts turn or wrap to stay readable. Three-way and larger Venn intersections are approximate. Very small treemap labels can be omitted. External icon packs use native substitutions. An empty Gantt chart shows the configured week without assigning dates.
- Each Folio page accepts up to eight diagrams and 24 figures in total. A scene has at most 512 drawing nodes. Source is limited to 128 KiB. Individual families impose additional limits.
- This is a native subset of Mermaid. Unknown or invalid diagrams remain visible as source. Folio includes a diagnostic and strict rendering reports the failure.

## Check the renderer

See [fixture credits and licenses](MERMAID-NOTICES.md). The implementation runs entirely in Blood, using the existing native drawing system.

Scratch rendered all 522 documentation examples from [Pele at 3a2f075](https://github.com/obsidianmd/pele/tree/3a2f075ee0c3d914f0fad3545fc0f193693975ac/tests/corpus) at 338 points in dark mode and 840 points in light mode. A second test paints an intermediate frame between each example and the next in its family. The first test checks that every example produces a native image with finite layout coordinates. It does not compare pixels or verify that every Mermaid feature appears correctly.

To repeat the test, point `PELE_CORPUS` at that checkout. Set `FOLIO_UI_SAMPLE` to an existing output directory to save a report and sample images.

```sh
PELE_CORPUS=/path/to/pele/tests/corpus BLOOD_NO_VERDICT_CACHE=1 blood test --timeout 180 -k 'Folio Mermaid external'
```
