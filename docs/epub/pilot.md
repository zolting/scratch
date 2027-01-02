# Using the macOS reader

The reader is an opt-in macOS pilot. Start the release build from the repository root.

```sh
tools/blood-queue build --release -o scratch
SCRATCH_EPUB=1 ./scratch
```

Choose **File → Open Book…**, drop one local EPUB on the note window, or use **Books…** in File, References or the command palette. To launch directly into a book with an isolated note library, run the following with a local path.

```sh
library=$(mktemp -d)
SCRATCH_FILE="$library/notes.json" SCRATCH_EPUB=1 ./scratch --blood-ui --book "/path/to/book.epub"
```

## The shelf

Books opens on the one you read last, with its cover and the sentence where you stopped. Click it or press Return to continue. The rest stand below. A book without cover art gets a cloth binding with its title. Choose the empty place to open another EPUB. Covers appear once a book has been opened in this version.

## Reading

- Space, Shift Space and Page Down or Up move through the book. In Pages, Left and Right follow physical progression. **Aa** sets Pages or Scroll, type, size, line spacing, measure and paper. Use **Use for all new books** to change the default. **Auto** follows the app. Marker, Galley and Nocturne are fixed.
- **Contents** lists sections and marks. Cmd F searches locally. Matches past the page you have reached are counted in one row that shows them. Cmd G and Shift Cmd G move through the matches, starting from this page. Cmd D bookmarks. After a jump, the way back sits at the left of the footer and Cmd [ takes the same step. Turning a page makes the new place your own.
- Select text to highlight, copy with attribution or write a margin note. Start typing over a selection to begin a note. The notebook shows the same entries in source order. On a wide window your notes and questions sit beside their lines, and the panels open in the same margin and stay there while you read. Cmd Z brings back a removed highlight, bookmark, note or question. Cmd + and Cmd − change the text size. Choose **Read beside note** to arrange the book and its originating window side by side. F6 switches focus in that arrangement.
- To quote, place a single caret in an editable Text or Markdown block before opening the book. Check the destination on the selection toolbar and press Cmd Return. Scratch rechecks the target before inserting. One Undo removes the insertion. Cmd-click the source link to return. Copies are independent of the book.
- If an EPUB moves, open the saved entry and choose **Locate**. Scratch checks the file digest. A different edition stays separate. **Aa → Book data** can remove conversations or forget the entire edition. Forget removes the citation destinations. It leaves the original EPUB and any text copied into notes intact.

## Data and compatibility

The original file stays in place. Each edition has a local JSON record in the library's adjacent `.books` directory. A small copy of the cover sits beside it. The record can include the original path, position, the sentence at that position, display settings, visited text ranges, marks, notes, citations and submitted questions, with references to the exact excerpts and earlier exchanges sent. An older Scratch opens a book with newer questions read-only and leaves its record untouched. Treat that directory as private when sharing or backing up a workspace. It is separate from notes, note search and the note provider bridge. Saved data is local and unencrypted.

The Blood worker checks the ZIP container, resolves the spine and emits a restricted reading vocabulary. A nonpersistent WebKit view lays out the result. Publisher scripts, styles, remote destinations and embedded fonts stay inactive. Nested navigation, headings, plain tables, preformatted text and bounded JPEG and PNG figures are supported. Missing artwork can fall back to alternative text. The pilot limits archives to 64 MiB, linear markup to 32 MiB and each section to 4 MiB. Protected content, fixed-layout and unsupported ZIP flags can prevent opening. It does not reproduce full publisher layout, mathematical typesetting or interactive content. Scroll defers offscreen layout. Opening still materializes the sanitized document.

## Ask pilot

Press Cmd J or choose **Ask** after selecting a passage. The first time, pick a model from an installed agent. In **All models**, search by name, agent or model ID. The last model you use becomes the default for every book. If you have favorite models in Agents, the first one is filled in already and you can send without choosing. Use the model's name below the question field to switch. Its menu has the current model, recent ones and favorites, and **All models** lists the rest in the same place. They appear as each agent answers, so a slow one does not hold up the others. **Refresh** checks installed agents again after sign-in. Reading works offline without any model.

Select a word and press Shift Cmd J or choose **Define** for what it means in that sentence, on a small card beside it. **Ask more** continues from there. Answers use the book as far as you have read. To change that, or to start a reread, use **Avoid spoilers** below the question field.

**Questions** in the toolbar lists everything you asked and looked up in this book, by chapter or by date, and searches the answers too. Ask about the book as a whole from there. In a long discussion, earlier answers fold to a line. **Full page** gives it the whole window.

**Prepare this book**, at the top of that list, lets answers follow a long book from its start. An agent reads all of it once, in up to a couple hundred requests, and writes a short summary of each part. That takes from seconds to a few minutes, and you can keep reading and asking. **Stop** keeps what is done. This is the only time the whole book leaves your Mac, and only when you ask. With **Avoid spoilers** on, answers only use the summaries of what you have read.

Opening a book starts no agents. Opening **All models** asks the installed CLIs for available models without sending book content. **Send** shares the question, the book's title and author, the chapter, the selection, the text around it, eligible earlier exchanges from this discussion and a list of your other questions and looked-up words in the book that went to the same company. The model can then ask for passages or for earlier answers, up to three times, and Scratch finds them on this Mac. That is at most about 96 KiB of book text a question, and usually far less. In a prepared book, up to 48 KB of summaries go along. Its account, billing and retention policies apply. **Avoid spoilers** stops at the furthest place you have read. With it off, the whole book is searched, and the model may ask for a web search. A second session of the same agent then sends a few words, never the book or your question, and the pages an answer cites are links under it. Each answer lists what was shared and searched for under **What was shared**. Switching models keeps the draft and leaves this discussion's exchanges out of the new request. Another model from the same company still sees the questions in the list and can ask for the answers. Another company never receives them, and with OpenCode only the same model does. A deleted discussion is no longer sent.

The bundled Agents bridge runs a fresh session for each question and requests no tools. Only the session that searches the web has one. It receives no library path, private notes or ongoing Agents conversation. The provider may retain requests or use knowledge beyond the book. An answer may draw on general knowledge. A quotation becomes a link only when the book contains it. Scratch cannot verify the interpretation or guarantee a spoiler-free answer. **Stop** cancels the local request but cannot retract text already delivered. **Aa → Book data → Disable Ask** turns the feature off across reader windows.

Return adds a line. Cmd Return or **Send** sends the question. Escape returns to the passage and keeps the draft. Questions can be up to 8 KB. Accented letters, Chinese, Japanese, Korean and emoji take more space than plain letters.

## Regression checks

```sh
tools/blood-queue check
tools/blood-queue lint
tools/blood-queue test
tools/blood-queue build --release -o scratch
python3 -B tools/test_epub_probe.py
python3 -B tools/test_epub_provider.py
python3 -B tools/test_agent_drafts.py
tools/test-reader
tools/reader-bench --check
```

`tools/ci` runs all of this and the other tests of GitHub's Mac job, packaged app included, in about a minute. Run it before pushing. GitHub also covers macOS 15 and Linux.

The AppKit harness runs its parts side by side. Set `READER_PART` to `book`, `demo.epub`, `two.epub`, `tail`, `recovery`, `shelf`, `panels`, `ask`, `words`, `around`, `back`, `index`, `map` or `model` to run one, or to several with spaces between. It starts one part for each core, and one more. `READER_JOBS` changes that. It uses temporary synthetic books and a private catalog. It exercises the real worker and WebKit shell, verifies paging in both directions, tests reflow, selection release, menu placement and margin gutters, moves the file, uses EPUB 2 and 3 navigation, and checks the actual serialized requests against an offline fixture. It does not contact a provider. Full VoiceOver, long-session reading, live model qualification and Linux reader support remain release work.

`tools/reader-bench --check` covers two large synthetic books, one with many sections and one with a single long section. It fixes the window size, then checks page counts, text positions, highlights, notes, figures, selection and reopening. It has no fixed timing limits: two checks compare the same action with and without highlights on the page.

### Timing

`tools/reader-bench` prints the median milliseconds from each action to its painted frame for opening, selecting, the selection menu, page turns, 500 highlights, 200 notes, Contents, text size and repeated opens. Pass local EPUB paths to measure those instead. They appear only as "book 1" and so on. Run it on an idle Mac with the display on. Use `--limit 33` to fail when selecting, hovering or clicking takes longer than 33 ms. Times depend on the machine, so keep the limit out of CI.

Build `./scratch` and the reader from the same revision. The worker sends figures to the reader as raw bytes after the document, and an older worker uses a different format.
