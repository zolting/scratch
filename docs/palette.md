# Command palette and Query Beside Source

## Open the palette

| Shortcut | Opens |
| --- | --- |
| ⇧⌘P | Everything, starting with actions for the current block |
| ⌘P, ⌘T or the logo | Go To in libraries with projects, otherwise Buffers |
| ⌘S | Move the current block to a buffer |

In the default interface on a Mac, ⌘T opens a new tab instead. ⌘P is Go To everywhere. ⌥⌘T (themes) and ⌘K (transforms) still open their own lists.

## Move around

| Key | Does |
| --- | --- |
| ↑ ↓, ⌃P ⌃N, Page Up, Page Down | Move the highlight |
| Return | Run, open or go to the highlighted row |
| Tab, ⇧Tab | Next or previous visible scope |
| ⌥Return or ⌥-click | Pin a note, block or project Brief alongside the editor |
| Esc | Close |

**Go To** shows recent projects above the buffer list. Type to include blocks from the open note. An exact project name wins. Among equally good matches, local buffers and blocks come before those elsewhere. Use **Search All Buffers** for text in closed notes.

Click the project name above the editor to switch directly to **Projects**. Press Tab to cycle through scopes. **Archived** appears when needed. Return there restores and opens the project. Old agent access stays revoked.

In All or Go To, start with `>` for commands only or `@` for blocks only.

## What is listed

With nothing typed, All shows up to three actions for the current block or selection, then every menu command.

| Current block | First suggestions |
| --- | --- |
| JSON array of objects | Query Beside Source, Inspect JSON, Format JSON |
| Other JSON | Inspect JSON, Format JSON (only when it parses), Transform JSON |
| CSV | Query Beside Source, Edit CSV as Table |
| Markdown | Preview Markdown, Toggle Checkbox (on a task line), Format Markdown |
| Math | Preview Results, or Preview Linked Values when it uses other blocks |
| Image | Extract Text, Crop, Edit Image Inline |
| Code | Format when supported, Toggle Comment, Transform |
| SQL near JSON or CSV | Run on Data in This Buffer |
| Text or Shell with a URL, log or timestamp | The matching inspector |
| Empty | Choose Language, Insert Image, New Drawing |
| Selected text | Transform, Find Selection, Float |
| Selection across blocks | Copy, Cut |

Once you type, results are ranked only by how they match:

1. the whole title
2. the start of the title
3. the start of words in the title
4. inside the title
5. a menu name or keyword

Ties go to commands, then saved workspaces, buffers and blocks. The current block and recent use never change this order. A command appears once even if it is in two menus. Initials such as `tfm` find a command when nothing else matches.

In Commands and the language picker, try typing a few letters in order, such as `pythn` for Python. When there are no literal matches, Scratch favors letters that are close together or start a word. The matching letters are highlighted. This fallback leaves note names and the Create Buffer action alone.

Blocks are matched by title, language, name and number. To search their text, use the Find and Search All Buffers rows below the matches. Those rows, and Create Buffer, use what you typed.

Go Back (Window menu) returns from a block jump.

## Query Beside Source

Put the cursor in a JSON array of objects or a CSV block with a header row, then choose Query Beside Source. From any other block, it uses the nearest such block, counting blocks in both directions. The one above wins a tie. From a SQL block, it runs that SQL.

The source stays editable on the left. The query and its result are on the right, or below in a narrow window. In a short window the pane scrolls, and Tab brings each field into view. The result is read-only and refreshes when you pause after editing either one. It starts with all rows, and the Sum line adds up each numeric column of the result.

```sql
SELECT name, cost FROM data WHERE cost > :min ORDER BY cost DESC
```

A Values field appears for `:min`. Enter `min = 20`.

| Action | How |
| --- | --- |
| Return to the source and keep the query open | Esc, or the arrow button |
| Return to the query | Query Beside Source again |
| Add the result as an editable CSV block below the source | Insert as Block, or ⌘Return |
| Copy the result as tab-separated text | Copy |
| Query another block | The menu at the top of the pane |
| Close | The × button |

Insert as Block is one undo step and never changes the source. It includes every row, although the pane shows only the first 100.

The pane follows its source when blocks move, and through undo and file reloads. If the source is deleted, the pane turns off Insert and Copy and asks you to choose another one, even if an identical copy remains. Undo brings the source back. Switching buffers closes the pane.

## Limits

- 512 KiB, 5,000 rows and 128 columns per source.
- One `SELECT` with `WHERE`, `ORDER BY`, `LIMIT` and `OFFSET`. There are no joins, grouping or aggregate functions. Use the Sum line for totals.
- CSV values such as `007`, `+1` and numbers over 15 digits stay text, so they are not summed.
- The query itself is not saved with the note. Keep it in a SQL block to reuse it.

## For contributors

| File | Contains |
| --- | --- |
| [`palette_model.blood`](../src/search/palette/palette_model.blood) | Choices, scopes, ranking. No AppKit. |
| [`palette_context.blood`](../src/search/palette/palette_context.blood) | Suggestions for a block or selection |
| [`palette.blood`](../src/search/palette/palette.blood) | The view, keys and actions |
| [`querypad_table.blood`](../src/tools/querypad/querypad_table.blood) | CSV and JSON tables, totals, CSV output |
| [`querypad_ui.blood`](../src/tools/querypad/querypad_ui.blood) | The query pane |

- A menu item whose tag `dispatch_tag` accepts appears in the palette automatically, with its menu shortcut. Add a symbol in `choice_symbol` and extra search words in `choice_keywords` if useful.
- Suggest a command only when it will work on that block. Add it to `context_suggestions`, which must read a bounded prefix.
- Call `palette_open` to open the unified palette. `open_palette` alone has no suggestions or block titles.
- `query_layout` runs in `chrome` after `workspace_layout` and before `find_layout`. It takes its room from `d.scroll`. A stacked pane first sets aside `find_height`, because the Find bar uses the editor's part.
- The pane knows its source by block `uid`. When undo or a reload drops the ID, `query_trace` follows the one history entry that did it, and gives up if that is ambiguous. Never match a source by text alone.
- The source menu and the search for a missing source rerun only when `History.generation` or the block count changes. Record every document change in history, or the pane will not see it.
- `query_theme` paints only for a new theme. `query_run` paints a new result.
- Tags 1300–1304 belong to the query pane, 1310 and 1311 to the palette. The rest of 1300–1349 is free.
