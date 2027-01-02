# Reader and writing contract

[Overview](README.md) · [Getting around](navigation.md) · [Questions](questions.md) · [Engineering](engineering.md) · [Release tests](delivery.md)

## Start and return

**File → Open Book…**, the command palette, dropping one EPUB on the window and **References → Books** reach the same opener. A drop on an editor must never paste binary text. The first three enter the reader. Opening from References keeps the note primary. Recent books live under Books in the switcher, searchable by title and author. The last active book leads, in a band tinted from its cover, with the passage where reading stopped. Others show cover or cloth fallback, author and progress. Preserve access to Open Book when the list is empty.

A new book starts at its body landmark or first readable section. Its cover and front matter stay accessible through Contents. A returning book opens at the saved text, with its previous flow and reading settings. While opening, keep the originating note visible, offer Cancel for a slow open and publish a recent entry only after a successful first view. Restore the previous note and caret on Back or failed open. No empty note, provider login, onboarding tour or permanent bookshelf sidebar.

**Three distinct places** govern every transition.

| Action | Visible location | Resume after closing | Available to Ask |
| --- | --- | --- | --- |
| Turn or scroll normally | Next text | Settled reading anchor | Everything [read so far](questions.md#avoid-spoilers) |
| Change type, resize or switch flow | Same sentence, reflowed | Same logical point | No expansion from reflow |
| Peek at a note, image, link or citation | Preview over or beside the page | Unchanged | Unchanged |
| Visit a Find hit, bookmark, footnote, full citation or place on the progress bar | Temporary location with **Back to [chapter]** in the footer | Previous reading anchor | Read so far, or up to the page on screen when that is later |
| Turn a page at the destination | New reading location, retain Back | Newly settled anchor | The same |
| Back from a visit | Prior passage and focus | Restore that reading position | Read so far |

Nested visits push a bounded stack of locations with focus and selection. **Back** unwinds one level. Steps through matches or citations share one level. The way back sits in the footer, never over the text, and leaves after ten turns. Cmd [ still works and Cmd ] goes forward. Escape goes down one step or clears selection. It never silently commits a jump or turns a page. If a temporary destination is still visible at quit, resume at the saved anchor. Jump history is separate from note Undo.

## Read comfortably for an hour

- Default to single-column **Pages**. Offer continuous **Scroll**, with the same location, selection and annotation model. Page turns are instant. Wheel and trackpad gestures respect momentum and never skip a second page because a gesture tails off. A zoomed figure, wide table or code region consumes its own pan first.
- Start with a system serif, roughly 21 logical px, line height 1.5 and a target of 60–68 average characters per line. Adjust size, face, spacing, measure and flow live. Use the actual shaped text. At 200% allow shorter lines and taller pages without shrink-to-fit. A persistent reader default applies to new books. Per-book overrides have Reset. A paint-only theme change cannot alter pagination.
- Honor heading hierarchy, italic and bold runs, verse, meaningful whitespace and explicit section breaks. Use one consistent paragraph rhythm within a book. When unspecified, indent subsequent prose paragraphs and leave the first after a heading flush. Keep headings with following text, captions with figures where possible and at least two lines on each side of a paragraph split when they fit. An oversized object gets a dedicated zoom or pan surface. A page must always make forward progress.
- Preserve script, language, mixed direction and grapheme shaping. Use the book's page progression for physical turn direction. Never reverse the order of the application controls as a side effect of one RTL paragraph. Explicitly report unsupported writing modes before opening.
- Keep the top and bottom lanes outside the text measure. After the first turn reduce chrome to a running head and optional progress. Restore on top-edge intent, click in the gutter, keyboard focus or a reader command. No layout shift. Keep controls while focused. Allow an empty footer. Respect reduced motion and contrast preferences.
- Use the current Scratch theme by default. Offer Marker, Galley and Nocturne as reader overrides. In high-chroma themes, keep texture and strong accents in chrome and selections. Give reading text an opaque, quiet surface. Use the Caret icon set with accessible names and tooltips. Ask has the same weight as Search at rest.
- Progress uses position in the canonical linear text. Label it as a position in the book. Use real print labels only when a page list supplies them. Otherwise cite section and paragraph. Hide time estimates until at least five minutes and multiple ordinary page turns give a stable sample. Exclude idle time, jumps and time spent writing. A final page stays open until the reader leaves.

## The look

Scratch sends the reader finished colors and a few shapes from the current theme, and no theme's name. See [epub_look.blood](../../src/ui/books/epub_look.blood). A theme made later needs nothing here.

- **One passage is solid.** It is the one just shown, or else the one being asked or written about, and its question, note or quotation has the same color. Everything older is pale, and the two must be easy to tell apart on a dark page too. In a theme that underlines its tools, a line takes the place of the color, heavy or light.
- **Notes and questions sit beside their lines**, at the same height. Neighbors push each other just far enough apart. A crowded page keeps one line for each and counts the rest, notes and questions apart. A window without a margin has a pin for each instead. A click on a passage opens what was written or asked about it.
- **Boxes share the margin's edges**, and the words in them start on one line. A note opened as a full page is written straight on the sheet.
- **The open book is a tab joined to its page**, or an underlined name above it in a theme without joined tabs. A full page lies on the same sheet.
- **The progress bar is cut at the chapters** and ticks the notes and questions.
- Nothing decorates the text, and nothing moves while reading.

## Navigate and find

**Contents** is written on the page. It shows nested sections, the current one, how long each is, how much of it was read, and the notes and questions left there. Bookmarks and highlights are under **Marks**. Fall back to headings or numbered sections. Anchor a bookmark to the selection or first visible line. Bookmarks, highlights and questions have different shapes and labels. Removing a highlight must not delete an attached note. Removing a mark, note or question from its list leaves **Undo** in its row, and Cmd Z restores it.

**Find** searches the complete local index across inline markup, case and equivalent Unicode forms. Group hits in spine order by chapter, one line each, with the phrase in one column between its surrounding words. Label partial counts while indexing. Find next/previous traverses only visible results. Hold back matches past the furthest page reached in one row such as “Show 2 later in the book”. Keep this choice for the current search session. Revealing snippets never grants model access. Whole-book search is available with Ask disabled.

**Footnotes** open as short scrollable previews in the free margin, anchored beside the calling line. Show a backlink and an explicit way to visit the full note. A broken link leaves the page intact. **Figures** support zoom, caption and accessible description. Escape or Back restores the calling text and focus. **Citations** reveal evidence inside the answer first. If already visible, mark it on the page without covering it. A separate action visits the chapter. These rules supersede the overlapping preview and later-chapter snippets in the Paper studies.

## One reading surface, one companion

| Situation | Behavior |
| --- | --- |
| Enough room for the chosen measure, normal gutters and a 360–432 pt companion | The page leaves a margin at its trailing side, and every panel stands in it. The text never moves when one opens or closes. At the default measure allow roughly 1,070 pt before there is a margin. Compute this from the chosen measure and actual space remaining after the sidebar and Scratchpad. |
| Less room, including 480 and 520 pt windows | Open a sheet on the side of the viewport farthest from the passage. Keep its baseline fixed where possible. If an entire selection cannot fit, pin its opening words in the sheet with **Show passage**. Offer half/full height by keyboard. Restore position on dismissal. |
| Margin notes visible | Line up each first baseline with its anchor. Limit inactive previews to three lines. Collapse collisions into one count with a list in reading order. Small windows use an anchored sheet. Never push the book text down. |
| Writing in an existing note | At 900 pt and above, show the book in the reference slot if both panes retain usable widths. This explicit change of task may rewrap the source. Re-anchor by text. Below that, switch between book and note and retain both places. |
| Switching to Ask, another reference, Chat or review | Save the displaced view's location, focus, selection and composer draft. Restore on close. No third column. Never consume editor keystrokes behind a sheet. |

## Write without changing the book

Select across runs, paragraphs and page boundaries by pointer or keyboard. Dragging near an edge extends once per controlled turn. Double-click selects a word. Offer **Highlight**, **Note**, **Quote to [destination]**, **Copy with source** and, when Ask is enabled, **Define** for a word or short phrase and **Ask**. Right-click and Commands expose the same actions.

The toolbar is a small tail on the selection, in a slightly deeper tone of the same color. It appears on release and continues the last selected line when the space after it is empty. Otherwise it moves to clear space above or below. It never covers the selection or the words that follow. Icons have no permanent labels. Hover or keyboard focus names the action and the full quote destination without moving the icons, and previews the mark or quote without saving anything. Arrow keys move between actions and the selection stays. When saved data needs recovery, only **Copy with source** is offered.

With an active selection in book text, typing printable text starts a margin draft at that range, preserving the first character. Space remains a page command outside an editor. Handle IME composition as one input, never as shortcuts. Provide a visible Note action for dictation and keyboard users. Escape commits a nonempty draft locally, discards an empty one and restores the passage. A failed save retains the draft and recovery controls. Undo removes an accidental new annotation. Typing with no selection never edits the book or silently sends a question.

**Book ⇄ Note** trades visual emphasis. In Book the author's words lead. In Note the notebook lists the reader's annotations, each beside its source. Both views edit the same annotation by ID. A regular Scratch note is a separate destination. **Add to River walks** copies a cited snapshot. Edits to the copy never change the annotation or vice versa. Reordering writing must never reorder the book.

**Quote** names the destination before insertion. Use the last explicitly chosen compatible note and caret for this book, or the note that opened References. With no target, ask once for an existing note or a new one. Revalidate the note ID, block UID, empty caret selection, revision and write access at commit. If anything changed, keep the selected passage and offer **Choose insertion point** or **Copy with source**. Do not overwrite a selection or silently append elsewhere. Insert as one undoable edit, preserve focus on the reading side for repeated captures, and return the writing caret immediately after the citation when switching back.

**Success stays quiet.** A mark, note or quote shows in the page or its margin. Nothing floats over the text to confirm it. Only a failure shows a message, and one that needs action stays until dismissed.

The label carries author, title, section and paragraph or print label. The citation opens the exact passage. A missing file leaves the quotation readable and offers Locate. A paraphrase saved from Ask is labeled as an answer with source links, never typeset as the author's quotation.

## Input and accessibility

Use the platform command modifier (Command on macOS, Ctrl on Linux). Scope commands to the focused surface. Leave note shortcuts, Rex tile bindings and existing reference Find unchanged outside the reader.

| Focus | Input | Result |
| --- | --- | --- |
| Reading | Space / Shift Space, Page Down / Up | Advance / retreat one page or viewport |
| Reading | Left / Right | Physical page turn in Pages, respecting progression |
| Reading | Tab to text, then Enter | Enter caret navigation. Arrows move by grapheme or line, Shift extends across pages. Escape leaves selection mode. |
| Reader | Cmd F, Return / Shift Return | Book search, next / previous visible match |
| Book selection | Cmd Return, Cmd J, Shift Cmd J | Quote to the named note, ask from this selection, or define a word |
| Reader | F6 | Go around the page, the margin and the Scratch note. In the existing reference search preserve its documented behavior. |
| Composer | Return, Cmd Return, Escape | Newline, send, dismiss while retaining the draft. Return never sends, whatever the length. IME confirmation always wins. |
| Model menu | Return, Up / Down, Escape | Choose the first match, move through models, go back one step. Choosing never sends a question. It does look up the word when **Define** asked for a model. |
| Any reader surface | Escape | One step: a panel over the page, a full page, the margin. Back is a separate command. |

Every action, including changing sheet height, undo, navigation and returning to a source, needs a focusable alternative. Expose ordered headings, paragraphs, lists, table relationships, figures, note references and back links to assistive technology across virtual page boundaries. Announce page position and answer completion once when relevant. Never announce every streaming token. Require visible focus, shape plus color, 24 pt minimum targets, 4.5:1 normal text contrast and 3:1 meaningful icon contrast. Validate with actual VoiceOver and Orca users or operators, including keyboard-only selection and 200% reading size. Missing host semantics are a release blocker for the affected workflow.
