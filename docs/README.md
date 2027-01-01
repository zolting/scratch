# Scratch documentation

Start with [Scratch on Blood UI](blood-ui.md) for the current interface and shortcuts. [Try Nightfall](blood-ui.md#try-a-project) to explore a project in a temporary library.

## Working in Scratch

- Organize notes with [projects](projects.md), [workspaces](workspaces.md) and [tile navigation](tile-navigation.md).
- Look up [find and replace](find.md) or [palette commands and table queries](palette.md).
- [Chat alongside a note](agent-turns.md#chat-alongside-a-note) with Codex, OpenCode, Claude or Gemini.
- Connect an agent using the [CLI and MCP guide](control.md).

## Folio

The [Folio guide](folio/guide.md) covers supported syntax and interactions. The [demo gallery](../Demos/Next/README.md) contains editable examples.

| Task | Guides |
| --- | --- |
| Design a page | [Components](folio/components.md), [libraries](folio/libraries.md), [graphics](folio/graphics.md), [timelines](folio/time.md) |
| Connect data | [Sources](folio/sources.md), [windows over large files](folio/window.md) |
| Draw diagrams | [Mermaid](folio/mermaid.md), [diagrams from data](folio/mermaid-data.md), [fixture credits](folio/mermaid-notices.md) |
| Coordinate work | [Evidence](folio/evidence.md), [plans](folio/plans.md), [work queues](folio/work.md) |

## Development and design history

[Theme primitives](theme-primitives.md) describes how custom themes can style different kinds of blocks, selection marks and controls. See the [visual acceptance plan](theme-acceptance.md) for the core themes, Junction and Darkroom.

[Reading books in Scratch](epub/README.md) covers the [macOS reader pilot](epub/pilot.md), passage-linked notes and optional book questions, with implementation checkpoints and acceptance tests.

[Scratchpad first](scratchpad-first.md) proposes the capture, editing, recovery and note organization flow, with Paper boards and acceptance tests.

Start with [Working alongside agents](agent-workspaces.md) for the proposed collaboration model. [Conversations and turns](agent-turns.md) explains how replies reach the same agent and maps the Paper screens to code. The [errand protocol](errand-protocol.md) covers isolated work, recovery and release gates. [Live review](live-collaboration.md) links the Paper studies to the editing rules and acceptance tests for suggestions on notes.

Use the [source map](../src/README.md) and [build instructions](../README.md#build-and-verify) for development. See [feature coverage and benchmarks](parity.md), the [product review](review.md) and the [Folio review](folio/review.md) for test scenarios and known gaps.

The [original app design](spec.md), [Folio design](folio/design.md), [adaptability studies](folio/adaptability.md) and [research scenarios](folio/research.md) include proposals that may differ from the current implementation.
