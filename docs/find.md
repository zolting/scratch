# Find and Replace

Find and Replace is a bar between the toolbar and the editor. It replaces the old dialog. The text stays visible and editable while the bar is open.

## Keys

| Key | Action |
| --- | --- |
| ⌘ F | Open Find, or return to the Find field |
| ⌘ R | Open Find with the Replace row. Focus goes to Replace if there is already a query |
| ↩ / ⇧ ↩ in Find | Next / previous match |
| ⌘ G / ⇧ ⌘ G, F3 / ⇧ F3 | Next / previous match, from anywhere |
| ↩ in Replace | Replace the match on screen and show the next one |
| ⌘ ↩ in either field | Replace All, when the Replace row is open |
| ⌥ ⌘ B | Switch scope between the active block and the whole buffer |
| ⌥ ⌘ C / W / R | Match case / whole words / regular expression |
| ⌘ Z / ⇧ ⌘ Z in either field | Undo or redo typing in the field first, then replacements made from the bar |
| Esc | Close the bar and return to the editor, with the match still selected |

The ⌥ ⌘ shortcuts for options apply only while the bar has focus. Library search keeps ⇧ ⌘ F and ⌥ ⌘ G.

## Behavior

**Searching.** Results update after a short pause in typing. The first match at or after the caret is selected and outlined, and refining the query searches again from the same place. Clicking elsewhere in the text moves that starting point.

**Count.** The bar shows “4 of 6” on a match and “6 matches” when the caret is elsewhere. It counts what Next can reach. “Empty matches” means the expression only matches positions, such as `(?=x)`. Replace All can insert at those, but there is nothing to step through. A long scan shows the running total with a plus sign. An incomplete expression shows “Invalid pattern”.

**Scope.** Block searches the active block and follows you when you move to another one. Buffer searches every block and wraps around. Image blocks and the read-only reference pane are never searched or changed.

**Showing the match.** The match is scrolled into view with its block header where possible. A folded block opens. In a tiled layout the tile scrolls, and a zoomed tile gives way if the match is in a different one.

**Preview.** The Replace row shows what will happen to the current match, with captures filled in: “invoice_total” → “<invoice>”. Beside it is the total, such as “5 in 3 blocks”. Click it to list the affected blocks with a sample from each, and choose one to go there. The menu lists the first 40.

**Replacing.** Replace never changes a match you have not seen. If there is no current match, it shows one first. Each Replace is one undo step. Replace All is one undo step across every affected block. It changes nothing if the edit would not fit in undo history.

**Input methods.** Return, Escape and the search itself wait until composed text is committed.

**Narrow windows.** At 680 points or more the bar uses one row, or two with Replace. Narrower panes move scope and options to a second row. Below 420 points the preview text gives way to the block count. In a split, only the editable pane gets shorter.

## Implementation

| File | Contents |
| --- | --- |
| [`find_bar.blood`](../src/search/find_bar.blood) | State, native controls, layout, focus, the match outline and text |
| [`find_scan.blood`](../src/search/find_scan.blood) | Compiling a query, counting, ordinals and navigation |
| [`find_actions.blood`](../src/search/find_actions.blood) | Keys, buttons, the per-pass tick, replacing, undo and the preview menu |
| [`find_options.blood`](../src/search/find_options.blood) | Options and the search field menu |
| [`replace.blood`](../src/search/replace.blood) | Replacement, its size checks and history |
| [`find_tests.blood`](../src/search/find_tests.blood) | Tests in hidden windows with synthetic text |
| [`find_limits_tests.blood`](../src/search/find_limits_tests.blood) | Dense, empty and very large matches |

Tags 1350–1399 belong to the bar. 1350–1355 are Close, Show Replace, Replace, Replace All, Scope and Preview. 1360–1399 are rows in the preview menu. 1356–1359 are free. The existing tags 120–122, 124 and 173–176 still work from the menu and palette.

**Layout.** `chrome()` calls `find_layout()` after `workspace_layout()`. The bar takes its height from `d.scroll` and leaves the other panes alone. `find_place()` puts every label, field, button and segment on a shared text baseline using AppKit's own baseline and alignment insets.

**Counting.** The bar keeps one count per block. The counts are valid for one compiled expression and one `History.generation`. Selection, scrolling, resizing, focus and idle passes compare a few values and read no text. An ordinary edit or undo recounts only the blocks it touched. Adding, removing or moving blocks, switching buffers and reloading a file start again. A scan stops after about 512 KiB per pass and continues on the next, so the window stays responsive.

**Empty matches.** Each block has two totals. Foundation counts the edits Replace All will make. A separate walk counts the matches with text in them, using the same steps as Next. The walk keeps one position and one total, drains its autorelease pool every 256 matches and can stop partway through a block. If you press Next or Previous before it finishes, the bar goes to the match once the scan gets there. With the bar closed, ⌘ G opens it in that case. `after_empty()` defines the step after an empty match, and counting, stepping and replacing all use it.

**Large replacements.** Before expanding anything that might be too large, `compute_replace()` adds up the lengths of the captures each match would insert. It refuses a result that cannot fit in undo history without building it. `template_token()` reads `$1` and `\` the way Foundation does, and the tests compare the two. Previews expand at most 256 UTF-16 units of each side. Past 50,000 matches in a block the result is built from front to back, because replacing in place takes quadratic time.

Code that changes a document must go through history, which advances `History.generation`, or call `reset_views()`. Either one is enough to refresh the counts.

**Focus.** Use `find_typing(d)` to ask whether someone is typing in the bar. Checking `d.search` alone misses the Replace field.

## Limits

- Only the current match is outlined. Other matches are counted but not highlighted.
- An expression that can match nothing, such as `\d*`, steps through matches that contain text. Replace All also expands the empty ones, so the preview total can be larger than the count.
- The total for one block comes from a single Foundation call. A multi-megabyte block with a slow expression can cause a brief pause.
- Previous searches a block from its start for regular expressions, and for plain queries that are over 256 bytes, not ASCII or could overlap themselves. In a block of several megabytes with millions of empty matches, that can take a fraction of a second.
- Replace All runs in one pass and then rebuilds the affected editors. Millions of matches can take a second or more.
- Replace All refuses a result that does not fit in 16 MiB of undo history and changes nothing. The preview total does not check this in advance.
- `^` and `$` match at the start and end of a block, not of each line. Use `(?m)` for lines.
- While a field in the bar has focus, agent edits and reloads from disk wait, as they did for the Find field.
- Count changes are not announced by VoiceOver. The count is available as a label.
