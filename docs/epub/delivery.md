# Delivery and acceptance

[Overview](README.md) · [Reader](reader.md) · [Questions](questions.md) · [Engineering](engineering.md)

Each checkpoint ends in a demonstrable slice with a regression test and a decision to proceed, narrow scope explicitly or correct the design. The numbers below are proposed targets awaiting measurement. A visually convincing screenshot cannot pass a reading, recovery or isolation gate.

## Build order

| Checkpoint | Deliverable and dependency | Exit demonstration |
| --- | --- | --- |
| C0 · Prove the foundations | Independent spikes for container cost, text shaping, assistive technology and a tool-free provider. Start with synthetic books. | Compare eager open with a bounded alternative if needed. Demonstrate cancel, a reversible selection across a line break and accessible reading order. Record a provider capability matrix. Provider failure blocks only C5–6. |
| C1 · Read and return | After the reader spikes, ship internally behind a reader flag. Binary open, local catalog, virtualized Scroll, stable positions, atomic resume and recoverable failure. | Open both formats offline, read across a file boundary, quit, move the file and resume after Locate. Confirm unchanged note and EPUB bytes. |
| C2 · Finish a book | Add Pages over the same runs, typography, theme controls, figures, tables, quiet mode and keyboard navigation. | Page from beginning to end and back without missing or repeating text. Resize and switch flow 200 times. Pass accessibility and long-session trials. |
| C3 · Navigate and remember | Add nested Contents, local Find, previews, bookmarks, highlights and Back. | Pass stories R1–R7. A reader without agents finishes a complete book on both platforms. **First independent reader release.** |
| C4 · Think and write | Add margin editing, reversible notebook view, reference pane, checked citation insertion and return links. | Pass W1–W4 including ambiguous reattachment and Undo. **Independent reading and notes release.** |
| C5 · Ask privately within a chosen scope | After C3 and the provider spike, test local retrieval, review, payload capture, excerpt validation and fresh requests behind a separate flag. No live provider by default in tests. | Pass the information-flow tests with a fake provider. Qualify at least one real adapter using non-sensitive fixtures and an authorized account before enabling it. |
| C6 · Sustain a conversation | Integrate C4 and C5. Passage threads, inline evidence, narrow sheet, saved questions, Ask again, interruption handling and deletion. | Pass A1–A7 and the fatigue trial. **Optional Ask release** for qualified providers only. |

### First pull request

Keep C0 separate from user-visible UI. Pin the dependencies, add a reproducible fixture builder, implement an internal inspect/open adapter and run a hidden measurement harness. Report which files and reading-order items opened, unsupported items, peak memory including worker, time to first text and cancellation latency. Build one live width-changing page with a selected sentence and expose its headings and selection to assistive technology. Record hardware, OS, toolchain, corpus and measurements. The provider spike can proceed independently. Do not add an Open Book menu until errors and cancellation work.

**Backend decision.** Keep `epub.Book.open` for the supported set only if correctness, memory and latency gates pass. Otherwise prioritize a seekable bounded backend with the same normalized output. Prefer an upstream implementation when available. Require differential tests for path handling, CRC, size and input limits before changing loaders. A custom archive decoder is a separate review decision. No silent increase in limits or whole-book parsing in a frame callback.

## User stories and acceptance

Each row is a scenario to automate where possible and then replay in the app. Story IDs are stable references for issues and pull requests.

| ID | Reader's job | Pass condition |
| --- | --- | --- |
| R1 | As a commuter, I want to continue after a week offline. | Relaunch at a different width and scale. The same sentence is visible. No login, CLI process, connection or new note. |
| R2 | As a novel reader, I want a quiet hour. | Read across chapter boundaries. No unsolicited overlays, recaps, prompts or focus changes. Controls return on keyboard focus. |
| R3 | As a student, I need larger text halfway through a page. | Raise to 200%, change spacing, switch Pages to Scroll and back. Preserve the same passage and selection. No clipped final line or blank turn. |
| R4 | As a historian, I want to check a footnote's own reference. | Follow two nested links and a figure. Back restores each caller, and the exact origin even after a resize. |
| R5 | As a mystery reader, I want to search a name without seeing the ending. | Earlier snippets are visible. Later matches are collapsed. Reveal, inspect and return. Resume and Ask coverage remain unchanged. |
| R6 | As an engineer, I need a diagram and a long code sample. | Zoom the figure and pan the code without advancing a page. Copy preserves whitespace. Missing art exposes caption or alt text. |
| R7 | As a keyboard or screen-reader user, I need continuous reading and navigation. | Traverse headings, links, notes and page boundaries, select and bookmark a phrase, then return without pointer input, duplicated speech or focus loss. |
| W1 | As a researcher, I want to capture a thought mid-sentence. | Type or dictate against a selection. Preserve the first character. Switch Book/Note and edit once. Both views show the revision. Escape restores reading. |
| W2 | As a writer, I want a quotation I can trace. | Insert a multi-paragraph passage into Text and Markdown. Verify literal content, source, one-step Undo/Redo, return after note rename and survival after moving the book. |
| W3 | As a reviewer, I need dense annotations in a narrow window. | With 12 overlapping annotations, collapse markers without moving text. Expand, edit one and return to the same line. No hidden note is lost. |
| W4 | As a writer with two windows, I cannot afford a stale insertion. | Change destination caret, revision or permissions between selection and Quote. Reject stale action with zero edits. Preserve the selection. An edited quote remains independent. |
| A1 | As a first-time questioner, I want to understand what leaves the device. | The model picker says what the model sees. Writing and choosing send nothing, except the word that asked for a model. Send once, then open What was shared. It matches the actual payload. |
| A2 | As a frequent questioner, I want the fortieth question to feel like the second. | Ask 40 questions on one provider. Zero repeated scope or review gates. Search, reopen and continue the correct thread after relaunch. |
| A3 | As a skeptical reader, I want evidence. | Verify the orchard comparison. Inspect both passages with context. The original page and question remain reachable. An altered quotation never becomes a link. |
| A4 | As a reader avoiding spoilers, I sometimes skip or reread. | Search ahead, inspect the last chapter, change scope twice and ask again. With Avoid spoilers on, no text past the furthest place read, old whole-book answer or provider session enters the request. |
| A5 | As a learner, I want to revisit uncertainty on my terms. | Ask about the planter at chapter 3. No supported answer. Save and read to chapter 5 without prompts or traffic. Ask again explicitly. Identify the planter, leave ownership unresolved and preserve the older answer. |
| A6 | As a traveler, I lose connectivity mid-answer. | Close the pane, go offline and quit. Restore the question and clear status. No automatic replay, duplicate turn or blocked page turn. |
| A7 | As a private reader, I need an exit. | Disable Ask, forget one book's data, restart and inspect storage. No active grants, recoverable app indexes or stale callbacks recreate the records. Original file and intentionally copied quotes survive. |

## Test corpus

Maintain a manifest per fixture with license or original authorship, expected spine order, canonical text, headings, resource sizes, target anchors and expected unsupported states. Generate synthetic variants from source. Keep large generated archives out of Git.

- **River** — original EPUB 2 and 3 variants of the [walkthrough](README.md#the-experience-in-one-walk). Include a chapter split across files, nested sections in one file, a non-linear endnote, two identical paragraphs, an escaped filename, map, caption, link and a revised edition. Put unique sentinel phrases in every chapter, hidden content, an unrelated note and another edition.
- **Long read** — 120,000 words across 40 files plus a single-file version. Include an unbroken token, Unicode combining marks, emoji, CJK, Arabic with mixed numbers, verse, headings near page ends and a chapter ending without a newline.
- **Technical** — 50 MiB illustrated book within limits, high-resolution figures, wide code, tables, cross-chapter references, font obfuscation, missing decorative art and an oversized bitmap. Include a separate over-budget book to prove clean rejection.
- **Hostile and damaged** — truncated ZIP, path escapes and duplicates, checksum errors, unsupported encryption, missing spine targets, extreme nesting, external assets, hidden prompt text, malformed nav and cyclic notes. Include fixed-layout, mixed and unsupported-encoding cases. No crash, host extraction, silent omission, unexpected network or stranded worker.
- **Persistence and load** — 500 highlights, 300 questions, a thread beyond 64 turns, 12 marks on one page, disk full, interrupted writes, older and newer sidecars, missing source, simultaneous opens, app restart during indexing and app restart during send.

### Tests that can stop a release

1. **Text conservation.** Concatenate displayed canonical ranges for each complete pass. Every supported grapheme occurs in order once. Generated decoration is excluded. Reverse turns restore boundaries. Test 200 seeded sequences of resizing, reflow, jumps, selection and restore. Record the seed on failure.
2. **Information flow.** Capture requests at the provider boundary. Compare every source ID, range, serialized message and history entry with an independent allowlist. Inject unread canaries in adjacent paragraphs, hidden nodes, prior whole-book turns, titles, filenames and an unrelated chat. Test narrow → broad → narrow, scope change while streaming, crossed windows, review exclusions, model change, stale preview, failed delivery and explicit retry. Require zero forbidden payloads, tool calls and background requests. Separately evaluate prior-knowledge spoilers on well-known works.
3. **Recovery.** Interrupt each commit phase. Reopen with old and new libraries. Recover the last complete state or an explicit read-only recovery path. Compare source bytes, note inventory and active cursor before and after a cancelled import. Corrupt a cached index and rebuild from source.
4. **Usability.** Run the river walk with at least five people across leisure reading, research, technical reading and accessibility use. Include a distracted return after a delay. Observe without coaching. Target four of five finding an old question within 15 seconds and returning from evidence in one action. Any lost writing, unwanted disclosure, inaccessible essential task or wrong-source citation blocks its release regardless of average. Ask what they think “Avoid spoilers” shares and compare with the payload.
5. **Attention.** Run a one-hour offline read and a separate 40-question session. Count actions between deciding to ask and typing, automatic surfaces, re-confirmations, jumps and time to resume. Target one shortcut to a focused composer, zero unsolicited prompts and zero changes to the reading anchor on dismissal. Use local, opt-in study logs without book text.

## Performance budgets

Use a release build on Apple Silicon macOS and Ubuntu ARM64, with Linux x86-64 coverage before publishing that package. Record hardware, display scale, storage, build, baseline idle memory, median, p95, maximum and failures. Use at least 30 cold-process opens, 100 warm operations per case and 1,000 frames per rendering run. Report filesystem cache conditions separately.

| Operation | Proposed gate |
| --- | --- |
| First readable text from Open, Long read / Technical | p95 ≤ 1.5 s / 3 s. Show cancellable progress after 250 ms. |
| Cancel to responsive UI / worker released | ≤ 100 ms / ≤ 2 s. A superseded generation can never repaint. |
| Warm turn or Back to stable text | p95 ≤ 50 ms. Continuous scroll and resize p95 ≤ 16.7 ms per frame at 60 Hz. |
| First visible local result on a ready index | p95 ≤ 150 ms. Report partial search honestly before readiness. |
| Incremental peak resident memory including worker | ≤ 128 MiB Long read, ≤ 320 MiB Technical above idle. Enforce a separate decoded image cache limit. Ten reopen cycles must stabilize. |
| Ask | Composer ready p95 ≤ 100 ms. Local evidence preparation p95 ≤ 300 ms on a ready index. Separate provider latency from UI time. |

Exercise 480, 520, 899, 900, 1,060, 1,200 and 1,440 pt widths, 1× and 2× displays, all three core themes and at least one photo and high-chroma theme. Test reduced motion, keyboard-only, VoiceOver and Orca. Compare source and quote baselines at 2×. Inspect the actual packaged macOS and Linux builds.

Use [repository checks](../../AGENTS.md) at each code checkpoint. Run focused Blood tests, full check, lint, test and release build, relevant bridge Python tests, then reader-specific stress and accessibility trials alongside the current UI stress suite. Preserve an off switch per staged capability. Rollback must leave original EPUBs, ordinary notes, citations and reader records intact.
