# Scratch product review

## Try the changes

These checks follow the workflows from the original review below. Use a temporary library for the agent exercise.

1. Paste a CSV table with a header and at least two numeric rows. Press **⇧ ⌘ P** and choose **Query Beside Source**. Edit a number, check the Sum line, then insert a snapshot. Undo should remove only the snapshot. See [Palette and query](palette.md).
2. Make a tile to the right and one below it. Pin a reference, save the workspace, then edit the note. Reopen the workspace and check that the arrangement returns with your latest edits. Move between tiles with **⌃ ⌘** and the arrow keys. Use **⌃ ⌘ M** to zoom and **Esc** to return. See [Workspaces](workspaces.md) and [Tile navigation](tile-navigation.md).
3. Find a word shared by two blocks. Press **⌘ R** and compare the affected block count in Block and Buffer scopes. Replace all in Buffer scope and undo once. Both blocks should return to their original text. See [Find and Replace](find.md).
4. Start a [Quick Capture](../README.md#capture-and-organize), cycle destinations with **⌘ D** and cancel. Your editor should stay in place. Repeat with Return and check that the new block appears once in the chosen buffer.
5. Turn on **Agents → Settings → Keep reviews after quitting** for the test library. Have an approved agent propose a change. Edit a different block, relaunch and accept the proposal. Your edit should survive. Review the activity and undo the agent change. See [Agent control](control.md).

## Original recommendation

**Make Split predictable first.** Both reviewers independently identified the same problem. Split Right opens a read-only reference, New Tile Right gives you an editor, and Save Layout remembers only part of what you see. A user can arrange a workspace, save it, and be surprised by what comes back.

Start with one menu. Offer **New Tile** and **Pin Reference** side by side with a direction choice. Show the source and a read-only label on a pinned reference, keep it current, and offer **Edit Source**. Keep the gap free of permanent handles. Later, allow a tile to host a second buffer once undo, saving and conflict handling have a clear owner per buffer.

Follow with an inline Find and Replace bar and contextual block commands. Then make agent review durable. Those changes remove repeated decisions from everyday work while preserving a clean scratchpad.

## What changed during this review

- **Recovery.** Named deletes and moves check the source revision when supplied. Rapid agent saves share a 60-second version window. A single move now records its endpoints and disjoint edits skip intervening blocks.
- **Keeping your place.** Agent inserts above the viewport track the first visible block by ID. Tabs retain tile positions in memory. Keyboard focus reveals offscreen rows. Collapsed and minimum-size splits leave the saved proportions alone. Interrupting a drag clears its marker and hand cursor.
- **Finding things.** The status bar opens a proposal picker with buffer, agent and title. The palette understands category searches such as `tile columns`. Quick Capture shows its destination and guards against buffer switches.
- **Performance.** Outer scrolling skips tile layout. A change in one tiled editor's text height updates that tile. A live divider drag defers expensive wrapping. Agent updates reuse the changed text range when possible. Bulk requests yield to UI events between chunks and continue immediately while bytes are arriving.

## The next workflow to improve

A user pastes an API response, checks the totals, asks an agent to investigate a discrepancy, and comes back to finish a note. Scratch already has JSON, queries, linked math, Markdown, tiles and proposal review. The slow part for the person is assembling all of those pieces and finding them again.

**Make that one workspace easy to build, revisit and trust.** Keep a blank text block as the default. Extra tools should appear at the point of use.

## Three workflows to test

### 1. Let the current block lead

Today the command palette leads with a fixed set of editor commands. A JSON block can be inspected, queried, transformed, formatted or referenced. Discovering those actions takes a trip through several menus.

- When the palette opens with an empty query, offer up to three relevant actions above the usual list. JSON gets Inspect, Format and Query. Markdown gets Preview and Toggle Task. An image gets Extract Text, Crop and Edit Inline.
- Give each action a specific result. For example, **Query beside source** should put the read-only result next to the original with a clear route back to the query. Keep the user's source intact. Let the user copy a snapshot to a normal editable block.
- Move Find and Replace out of the sequence of modal dialogs. Use a compact bar with a live match count, previous and next, Replace, Replace All, and an explicit scope. Escape should return to the editor. Preview the number of affected blocks before a bulk replace.
- Let Quick Capture switch its destination with a key. Offer Scratchpad, today's note and recent buffers.
- Keep typing and Return predictable. Do not reorder results after the query starts. Leave the existing keyboard shortcuts and complete menu list available.

**Test** — Hand a new user pasted JSON and ask them to find one value and sum a column. They should be able to do it from the block without knowing a shortcut or the name of an inspector.

### 2. Make a tiled workspace easy to return to

The Layout menu arranges blocks in one buffer. The Window menu's named layouts save a reference pane and its proportions. A user can reasonably expect Save Layout to remember the whole arrangement.

- Start by distinguishing **Arrange Blocks** and **Reference Pane** everywhere, including the command palette. Give the reference pane a persistent read-only label.
- Let a named workspace remember open buffers, the active block, the tile tree, split sizes, visible positions and the optional reference. Store IDs and positions separately from note contents. Restoring a view should never replace newer text.
- Add shortcuts for splitting, returning to list view and moving focus by direction. Choose the nearest tile on the requested side, using overlap as a tie-breaker. Replace ambiguous row arrows on side-by-side cards with tile actions. Show a slight fade only where content can scroll further.
- Add a temporary **Zoom Tile** action. Escape should restore the exact arrangement, including positions. Keep Focus Mode for hiding application controls.
- Offer a safe preview when a workspace mentions a missing buffer or block. Keep the surviving tiles and identify anything missing.

**Test** — Save a three-tile investigation, close the app, change one source buffer, then reopen the workspace on a smaller screen. The latest contents must be visible, with all surviving panes reachable. Expanding the window should recover the saved proportions.

### 3. Show the result of an agent action

The status bar has room for one activity message. The current event log records method names and block IDs. Neither tells someone returning to a buffer what they should inspect first.

- Show a short, human-readable history grouped by buffer and agent. For example, “Studio added 2 blocks and edited Budget.” Each item should jump to the affected block, with an explicit indication if it was removed.
- Group a transaction into one review entry. Link to its existing undo entry only while it is still the most recent compatible edit. Never silently undo later human work.
- Preview large proposals in pages. Keep the change count and any omitted content visible before the user accepts. Keep sensitive note text out of the activity log.
- Let users opt into restoring pending reviews after relaunch. Detect conflicts per affected block and show the exact stale edits. Keep the whole transaction atomic unless the author explicitly splits it.
- Remember setup by library with an explicit reconnect choice. Give idle grants an expiry and show what a connected client can access.
- Keep review-first access as the default. Each collaborator should have an obvious scope, last action and individual disconnect control.

**Test** — With two agents editing different buffers, identify who changed a total, inspect the right proposal, reject it and return to the original selection. No agent should need full library access to propose edits to one buffer.

## Performance priorities

Measure time to the first visible useful result and the longest interruption to typing. The existing hidden-window benchmarks measure native editor work and exclude screen presentation.

1. Stress typing at the beginning of very long single-line JSON and during agent streaming. A single TextKit paragraph can exceed a frame budget. Keep byte-for-byte copying, selection and undo as correctness checks for any alternative rendering path.
2. Measure direct manipulation with 2, 8 and 32 tiles, including mixed Markdown, images and math. Record mouse-to-frame latency during a drag separately from command round trips.
3. Test background appends with versions enabled. Every successful background write still saves the buffer. Require durable acknowledgements and external-change checks before introducing delayed writes.
4. Compare full tile rebuilds on insert, undo and swap with retaining the surviving native editors. Measure scrollbar-thumb dragging separately because AppKit runs its own tracking loop.
5. Exercise a large library with an agent reading the same document repeatedly. Profile serialization, identity checks and snapshot creation before adding a cache. Require every mutation path, including undo, external reload and layout changes, to invalidate any cached revision.
6. Move OCR off the main event loop. During this review, sampling a delayed debug test put the main thread inside Vision waiting for model compilation. Keep the source image ID, show progress, and offer cancellation. Verify that an old result cannot overwrite an image replaced during recognition.

See [the benchmark log and scope](parity.md) for measured results and limitations.
