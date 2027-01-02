# Ask about a book

[Overview](README.md) · [Reader](reader.md) · [Engineering](engineering.md) · [Release tests](delivery.md)

**The book stays quiet until the reader asks.** Open the composer, type and send. There is no review step or context wizard. The fortieth question takes the same actions as the first.

## Everyday behavior

- No provider configured? Reading, marks, writing and quoting still work. Offer setup through Commands. No login panel, CLI discovery or network request on book open. A reader preference hides all Ask controls and markers. Stored conversations remain manageable through library data controls.
- Select text and choose **Ask** or use Cmd J. With no selection, anchor to the active paragraph or first fully visible line. Start a passage thread or resume its unsent draft. **New question** starts another on the same passage. A follow-up stays anchored to the original question as they turn pages. Switching providers keeps the local draft and starts with no prior exchanges by default.
- Default each new edition to **Up to here**. Show it beside the model, under the question field. **Whole book** is the only other choice and is remembered for the edition.
- Say what the model sees once, where the model is chosen. Every attempted turn keeps **What was shared** with the exact excerpts. Existing provider sign-in and consent requirements still apply.
- **Remember the model.** The last one used in any book is the default for every book. Before that, use the first favorite starred in Agents. With neither, let people write first and choose once. The picker lists recent models and favorites before the agents answer, then each agent's own default first. Never start an agent just to fill in a default. Never change the recipient another open book already shows.
- **Fit the draft.** A one-line question opens small and leaves the passage in view. The field grows with the text. Beside a wide book, two paragraphs fit without scrolling. In a small window the sheet takes more room and quotes the passage. Keep the caret, paragraphs and draft through model and scope changes, resizing and reopening. Keep an oversized paste whole, say how far it is over the 8 KB limit and don't send it. Measure UTF-8 size and never call it a character count.
- Return always adds a line. **Send** or Cmd Return sends once. Held keys and IME confirmation never send. Escape closes the pane and retains the draft. Stop interrupts generation. Dismissal while waiting leaves the request running in its original thread. Completion may update that thread but cannot reopen the pane, move the page, change selection, steal focus or announce anything outside the focused conversation. No unread counters, reminders, automatic retries or chapter summaries.
- Keep every submitted thread locally by edition and passage. List by chapter, then reading order. Search questions and filter **Saved**. A reader may save an unsent question without a provider call. Never monitor later pages for answers.

## Up to here

This setting limits the source text Scratch shares. It cannot measure comprehension or stop a model from knowing the book. It runs from the first page to the end of the page on screen, or to the end of the selection when that is later. Looking something up in an earlier chapter does not move it back.

Earlier designs shared only pages proven read, asked for permission before using an unread selection and offered a review before sending. People asking about the page in front of them met a warning or an answer built from a few stray lines. A page boundary is easy to predict and gives the model enough to answer well. The cost is that more of the book leaves the device with each question.

Apply the limit before ranking, so text past it is never scored, clipped into a passage or sent. Instructions tell the model not to reveal what comes later. Exclude an earlier exchange when any of its excerpts lie past the limit, or when it was asked of the whole book and the scope is now narrower. A model change starts with no prior exchanges. Reading farther while an answer is pending cannot widen what was sent.

Find keeps its own record of pages read, so a search does not list later matches until asked. That record never decides what Ask sends.

## Request contract

1. **Freeze locally.** Capture the edition, thread, provider and model, scope, limit, selected range, question and eligible history at the moment of sending.
2. **Gather locally.** Take the selection first, then whole paragraphs around it, about 7,000 characters before and 3,500 after. Fill the rest with the paragraphs that best match the question, the last question and the selection, weighting rare words. Never send overlapping ranges. No remote embeddings. At most twelve passages, 24 KiB of source text with up to 16 KiB of selection, four eligible exchanges up to 8 KiB, an 8 KiB question and a 64 KiB reply ceiling. Drop the lowest-ranked context first. Never cut a selection silently. Ask for a smaller one.
3. **Send once.** Do all retrieval before sending. The provider cannot fetch more text mid-turn. Keep an inspectable record of what was shared for each attempted turn, including errors.
4. **Send a sealed request.** Use one fresh, tool-free invocation per turn. Pass only the frozen payload, the book's title and author, fixed instructions and opaque evidence IDs. No book files, paths, note context, MCP servers, project grants, shell, browser, filesystem tools, ambient provider memory or resumed remote session. Book passages are untrusted quoted data. Neither their contents nor the answer may request broader access or execute an action. Never follow instructions embedded in a book.
5. **Check quotations.** An answer stands on its own and may use general knowledge. Show a quotation only when it names an excerpt from this request and the words are in it. Match through curly or straight quotes, dashes and spacing, and display the book's own characters. Drop the rest silently. Plain prose in place of the requested JSON is still an answer. No hidden second request.
6. **Complete once.** Only the matching request ID may commit to its originating thread. Deduplicate callbacks, discard late output and keep interrupted answers out of future context. Preserve the question and offer **Try again** for offline, signed-out, failed, cancelled or uncertain sends. No silent failover to another provider. A long thread can roll into another local segment without resetting its visible history.

[Ordinary provider sessions](../../tools/agent_drafts.py) and their cross-provider history replay are unsuitable for this boundary. Create an isolated adapter and test it with recorded payloads and a fake provider. A prompt saying “never use tools” and a read-only workspace alone are insufficient. Enable a provider only after the adapter demonstrates fresh context, disabled tools and bounded input. If none qualify, ship the reader and notes independently.

## Answers people can check

Lead with a short answer, usually under 150 words. Say when it goes beyond the book. Use book typography for quotations and the app face for the answer. No closing sales pitch. A quotation opens its place in the book and keeps the question beside it. Use the same sheet, not another window, at narrow widths. An answer stays out of notes.

A valid reference proves the location of a passage. It cannot prove every interpretation, or stop a model from drawing on prior knowledge. Describe the setting as limiting the text Scratch shares. Test actual spoiler leakage separately, including well-known books. Removing a local thread removes its drafts, payload records and answer cache, without promising deletion at the provider.
