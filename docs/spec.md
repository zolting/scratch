# Scratch design

Scratch is a persistent scratchpad for developers. The first window opens directly into a writable block. The main toolbar holds the buffer selector, Find button and append action. A sidebar can show the block outline or named buffers. Below 850 points the window hides the sidebar to protect the editor width. The 42-point toolbar shares one row with the tabs. Find and Replace opens as a bar below the toolbar and shortens only the editable pane. Focus Mode hides the sidebar, tab strip and status bar.

## Native boundary

All application logic and tests are Blood. The executable binds AppKit and TextKit through typed declarations in [`appkit.blood`](../src/macos/appkit.blood). The ABI assumes macOS on Apple Silicon. Optional Carbon hotkeys toggle the window, open Quick Capture and append the clipboard. The handler posts a distinct wake event to the same AppKit queue as menu and control actions. The main thread owns all document and UI changes, sleeping when no event or save is pending.

## Editing

- Documents contain ordered blocks with UTF-8 text, a canonical language and an optional image display width. In an Image block the text holds a validated PNG leaf name. Typing over an image converts it into an inline attachment before inserting text. Delete, cut and replace use structural undo. Split and merge cannot rewrite an image filename.
- Convert to UTF-16 offsets at the native boundary. Apply multiple replacements from the last range to the first, rebuild insertion points and deliver a single change notification. Backspace handles composed characters. Arrow navigation and search reveal folded targets.
- During typing only the active pane is pending. Commit its text at idle or before a command. Keep highlighting in temporary layout attributes. Evaluate math locally and align answers to measured glyph lines. Skip answers that would obscure an expression.
- Reuse the block controller for menus, custom commands, the palette and shortcuts. Validate shortcut targets against an allowlist and compile overrides when preferences change.
- Offer up to three context-sensitive actions before the user types in the command palette. After typing begins, rank matches consistently. Keep direct keyboard access to the buffer list, commands and block titles.
- Keep the query result read-only and follow the source by identity. If the source disappears, require an explicit choice before copying a new result into the document. Insert a snapshot as one undoable edit.

## Layout and performance

Named workspaces store buffer identities, ordered tabs, tile arrangements, reading positions and an optional read-only reference separately from document text. Resolve identities before opening. Show missing items before applying a partial restore in the UI, and return structured details for callers using the agent interface. Never substitute another known identity just because the name matches.

Maintain cached heights and cumulative offsets. Locate the viewport by binary search. Mount only nearby rows, overscan and the active editor. Retain at most 32 reusable panes, discarding oversized text and releasing image contents. Retain at most two extra recently mounted text editors between 32,768 UTF-16 units and 2 MiB of UTF-8 to avoid expensive remounts. A distant jump among rows of unchanged height uses the existing offsets. When a mounted height changes, correct the anchor and adjust runs of cached offsets without reading the offscreen pane objects. Structural operations preserve unaffected editors. Zoom, resize and undo can require additional layout.

During live resize, AppKit can keep control for the entire drag. Observe content view frame changes synchronously during mouse dispatch. Update the toolbar, tabs, outline, palette, editor and footer before returning to AppKit. Remeasure mounted editors only when the available text width changes, and compensate for wrapping above the top visible block. Pin the character at the top of a wrapped editor. During tracking, use estimated heights for large blocks. After tracking and on cold mount, measure large blocks in slices of 12,288 UTF-16 units while input is idle. Preserve the top visible character across slices. TextKit can still expand a slice to an entire paragraph. Keep the ordinary event loop size check for other window changes.

The editor virtualizes blocks. Individual lines within a large block share a single editor. The outline has a separate pool of visible rows. Benchmark text insertion and distant viewport jumps independently from startup, file encoding, disk writes and display presentation.

## Interaction and presentation

- Keep the 32-point sidebar rows virtualized. Use the same language symbols and colors in the outline and block headers. Reveal actions on hover or focus. Dragging an icon reorders block data and mounted editor handles in parallel. One history entry stores the two indices.
- Use a single native glass view per navigation surface on supported Macs. Keep the controls in its content view and preserve them when switching back to solid rendering. Honor Reduce Transparency and Reduce Motion.
- Use the system UI face for Settings. Set titles at 15.5 points, headings and labels at 13 points and captions at 11.5 points. Align the visible symbols with adjacent text, accounting for native control insets. Keep document typography independent of the interface.
- Let Automatic appearance resolve the user's light and dark presets independently. Apply theme changes to inactive tabs as well as the active block. Keep transitions off the typing and resize paths.
- Use a shared backdrop and separate overlays for the editor, sidebar and toolbar so the combined transparency of each region matches its slider. Apply optional behind-window blur with one visual effect view. Preserve text and image opacity. During a modal preview, the native callback holds just the affected views. No editor or document state is borrowed across callbacks.
- Keep one native editor per mounted block. Store selections as ordered UTF-16 ranges. Index line spans and surrogate pairs per block. Copy and replace by walking ranges together with UTF-8 text, preserving slots for attachments that survive the edit.
- Decode an appearance name at startup or on a theme change. The application retains the resolved Display P3 colors across event pools. A picker preview updates mounted views and invalidates pooled styles. Only the apply action writes settings.
- Use noncontiguous TextKit layout and temporary attributes for syntax. Scan lexical context across the block and paint dense syntax, link markers and color previews around the viewport. Preserve native composition and spelling attributes.
- Library search uses the ordinary event loop. Debounce typing, handle Return immediately, bound scans and report partial results. Use a conservative byte filter before asking Foundation to confirm Unicode matches.

## Storage and recovery

- Lock the library once per process. Atomically replace each dirty JSON file on idle, before tab changes and on close. Reject malformed files. Retain unsaved data after an error and block a close that would lose it.
- Build nested folders from validated components. Use exclusive creation for buffers and unique attachment names. Never follow a user-supplied image tag to a remote URL or an arbitrary path. Preserve an unresolved tag as text.
- Commit the destination before removing a moved block from its source. These are separate file commits, so interruption may leave a duplicate. Undo history belongs to each open tab. A bounded closed-tab cache checks the disk stamp before reusing history. Automatic versions can persist undo across launches. Save the open tab list, selected location, zoom and sidebar state separately on clean exit.
- Store UTF-8-safe differences for typing and formatting. Record affected ranges for structural edits. Store only changed blocks for sparse operations. A single Replace Next records a text delta. Replace All records a single change and checks the history budget before applying it. Limit undo and redo together to 200 entries and 16 MiB per open tab. Clear stale history on a single oversized edit.
- The test suite exercises native dispatch, Unicode, virtual scrolling, storage failures, import and export, search, math, tab history, editing commands and view reuse. Tests use memory-backed or isolated temporary libraries.
- Check the active file on a timer and before saving. Reload clean buffers on external changes and offer to save a recovery copy when local edits conflict. Offer a merge only for independent edits to comparable blocks. Keep deleted buffers in a private recovery directory. Search, export and reference readers skip editable-session undo and ancestor initialization.
- Currency refresh is an explicit user action. The asynchronous response is validated and delivered through the AppKit queue. Local rate overrides win over the last successful download.

## Local control and collaboration

- All local command handlers, transport, MCP framing, CLI parsing and UI are Blood. The command catalog supplies descriptions and schemas to both clients.
- Only the locked application instance may host the library. A user action starts the listener. Authenticate each client with a revocable, session-only grant approved by the user. Restricted grants bind to both the approved buffer name and its document ID. The app must reject background operations against a replacement file with another document ID.
- Let people select a proposal directly, with the buffer and agent visible, and keep the selection independent of duplicate titles. Keep note contents out of the event log and session secrets out of MCP tool results. A slow subscriber must not block the native event loop.
- Validate a staged document before publishing a batch. Reject stale write revisions and history overflow before modifying live content. An accepted batch is one undo operation.
- Proposals require explicit review. Recheck the identity of the buffer, the affected blocks and their placement before applying a proposal. Keep unrelated live changes. A conflict in any step holds the whole proposal for review.
- Saving pending reviews requires an explicit per-library choice. Explain that saved reviews contain text from affected blocks. Never persist connection tokens. Remembered agents need fresh approval. Removing saved reviews must leave unrelated files alone.
- The activity timeline contains metadata only. Offer agent undo only when the top history entry belongs to that specific agent action and the document still matches. A later edit with identical content belongs to its own author.
- Preserve buffer and block IDs through note storage. Tiling uses stable IDs and postfix split tokens with per-group proportions. Materialize at most 32 tiled editors. Keep export order independent of split placement and retain list-mode virtualization. Changes to viewport width may alter the displayed split direction without rewriting the saved orientation.
- Keep the gaps between tiles clear. Use the same geometry for hovering and dragging, with an open hand over a gap and a closed hand during the drag. Restore native editor cursor behavior on exit. Preserve the mounted editors when the user rearranges existing tiles. Track selection and scroll offsets in memory by block ID. Restore these when switching back to unchanged tabs.
- Check an optional revision for a named move, rename or delete against the source buffer. Never use another open tab as the basis for accepting the operation.
- A single move should fit in a constant-size history entry. Changes in separated text blocks should charge history only for the changed blocks. Keep one undo entry per accepted transaction.
- With automatic versions enabled, replace the last automatic agent snapshot during the 60 seconds following the first save in its group. Keep manual recovery points independent. Write the replacement snapshot and metadata before retiring the old file.
- Reveal keyboard focus in tall layouts. Disable the resize gesture for automatically stacked columns and pairs without room to move. Scrolling the outer viewport and changing the height of text in one tile must not require a full tile layout.
- Let Quick Capture cycle through the current buffer, Scratchpad, today’s note and recent buffers without changing the editor or creating a file. Keep the draft and ask for confirmation if the intended buffer changes. A failed append must preserve the draft and the destination’s undo and redo history. A successful append is one undo step.
