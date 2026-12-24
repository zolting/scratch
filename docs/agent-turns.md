# Conversations and turns in Scratch

## Ask from a block

Click **Ask** in the active block header, choose **Ask about this block** in the command palette, or press **⌘J** on Mac or **Ctrl+J** on Linux. Select text first to share just that passage. For a rendered passage that Scratch cannot match to a unique source range, switch to the source editor and select it there.

- Click the target to inspect the text. Use **+** to find read-only references in the same note. In Ask, press Shift-⌘R to find a reference, Shift-⌘I to check what you’re sharing, Shift-⌘M to choose a model or Shift-⌘H to review earlier exchanges in a reply. Use Ctrl in place of ⌘ on Linux. The origin can contain up to 32 KiB of text. References and local context together have a 16 KiB limit. Image blocks and embedded images are excluded.
- Choose the model below your question. Return sends, Shift-Return starts a line, and Escape closes the current menu or Ask. A standalone question starts a fresh conversation. Reopen Ask with the same selection to resume an unsent question. Chat also keeps the draft once the conversation opens.
- Keep typing. The block header and its Outline entry show activity. Open the result when you want to review it. Closing review reveals the previously pinned reference. In a narrow window, use **Back to note**.
- **Reply** continues the conversation. Check the included exchanges and the copies you’re about to send, particularly after a model change. A message can quote an earlier attachment.
- Read an answer, compare a proposed edit, or preview a new block. **Add below** puts the new block immediately after its source. **Tile beside** also splits the view. Scratch never inserts a reply on arrival.

If you changed the same passage while reviewing, compare again. If a read-only reference changed, check the earlier and current copies before deciding whether to ask again. Calculated results reflect the inputs in the note and cannot establish whether a supplier’s terms are still valid.

## Chat alongside a note

Open **Chat** in the toolbar or command palette, or press ⌥⌘A on Mac or Ctrl+Alt+A on Linux. In a narrow window, use **Back to note** to switch between writing and reading. Closing the pane leaves the conversation running. A dot next to the conversation menu signals activity or a new reply. Press Escape in the composer to return to the note.

1. Choose a model beside the send button. Search all installed providers by name, model or full ID. Scratch looks for Codex (`codex`), Claude Code (`claude`), Gemini (Antigravity’s `agy`) and OpenCode (`opencode`). Sign in using the corresponding CLI. OpenCode and Gemini use ACP. Codex uses its app server and Claude Code uses its streaming CLI.
2. Press Enter to send or Shift-Enter for a new line. **Attach block** pins a copy of the text. Choose **Back to chat** to keep writing with the attachment selected. Later edits stay in the note.
3. Switch models at any point between replies. You can ask Claude to revise a sentence from Codex, get a second opinion from Gemini and return to Codex. Your draft, selected attachment and place in the conversation stay put. The effort menu shows the options for the chosen model when available.
4. Scroll up while a reply arrives to pause automatic scrolling. Choose **Stop** to interrupt a reply. **Copy** and **Insert after block** work on earlier answers too. Undo removes an insertion in one step.
5. Use **+** to start a separate conversation. Click the title to search history and reopen an earlier chat with its own unfinished message. The first message supplies the title. Older chats from before this change remain separate.

### Favorite models

Click the star beside a model or press ⌘D on macOS or Ctrl+D on Linux to star the highlighted model. Favorites appear first across chats in the same library. Choose **Favorites** to filter the picker, or click a filled star to remove it. Each star belongs to the exact provider and model ID. Starring a model leaves the next recipient unchanged.

## What a provider receives

Opening the model picker may start local CLIs and create empty sessions. Choosing a model sends no message. On Send, Scratch includes your message and any text explicitly attached to it. A provider joining an existing chat also receives recent completed exchanges, including what you wrote and what other agents replied. Returning to a provider resumes its exact session and supplies the exchanges it missed. Scratch budgets 96 KiB for this history, prioritizing recent exchanges. Earlier attachment bodies, hidden metadata, failed turns, unsent drafts and unshared edits are excluded. Replies can quote or reproduce attached text. Start a separate conversation before changing providers if that material should stay private.

The provider and model on each answer reflect what the CLI requested or reported. OpenCode can route a model through several accounts, so its model ID includes the route. The service may route requests internally without reporting the change. If delivery is uncertain, Scratch won’t retry the message automatically.

**Storage and limits.** Scratch uses your signed-in CLI and its usage allowance. You don’t need to enable incoming agent connections. Account policy and provider retention still apply. The [helper](../tools/agent_drafts.py) keeps unencrypted chat history, including attachments, under the library’s `.agents/` directory. Quitting stops active work. Each conversation can hold 64 turns. The limits are 8 KiB for a prompt, 32 KiB for a text attachment without images and 64 KiB for an answer.

## Review a rewrite while you work

1. Click inside a text block. Choose **Suggest edit in Chat** from its menu or **Suggest edit** in Chat. Describe the change, then send. The preview shows exactly which copy you attached. You can keep writing in that block or anywhere else.
2. A mark in the block header shows who is working. Click the mark to read the reply. If several agents have drafts, the count shows how many others are available. A newer rewrite of that block in the same chat takes the previous suggestion’s place. The original author stays on each reply.
3. Choose **Compare** in Chat or click the draft mark. **Draft** shows the complete replacement. **Yours** shows your text when you opened the comparison. **Changes** groups nearby changes into short excerpts. Open the full draft before applying it.
4. If you edited the block after sharing it, **Shared** shows what the provider saw. **Ask … to keep my edits** prepares a follow-up with your current text. You can edit that message or cancel it. Nothing leaves Scratch until you send.
5. **Keep mine** removes the mark. **Apply draft** or **Replace my text** changes just that block, in one undo step. If you type there during review, choose **Compare again**. You can revisit the latest suggestion in the conversation after dismissing or undoing it.

The source note ID, block ID and metadata stay local. Switching notes or deleting the block never redirects a suggestion. A changed language or an embedded image prevents direct replacement. Use **Copy** to take just the passage you want. If you ask for an edit, the provider is asked to send a complete replacement. Read it before applying it.

### Outside agents on macOS

An agent with [permission to propose](control.md) can place a proposal on a block. Click its mark to review it beside the note. **Later** closes the comparison and keeps the proposal. Insertions appear on a neighboring block. The **Review** count in the footer opens a single proposal for this note or lists all pending proposals when there are several. The most recent agent edit can also be opened from its block while it is still the latest undo step. Chat, proposals and references share the right column. Opening one leaves the others’ data intact.

## Verify the integration

Build from the repository root with `blood build --release -o scratch`. A development build uses Python 3 and the adjacent `tools/agent_drafts.py`. Releases include the helper and its runtime. Normal app launches start the helper only when you use Ask or open Chat.

The [offline editor tests](../src/ui/agent/bui_drafts_tests.blood) and [provider fixtures](../tools/test_agent_drafts.py) require no sign-in. Run `./scratch --ui-stress --drafts` to measure note edits through offscreen submission with chat open.

Run `python3 tools/agent_drafts.py --provider gemini --proof /tmp/scratch-gemini` with a new directory to exercise a signed-in account. Replace `gemini` with `codex`, `claude` or `opencode` to test another provider. This sends three real prompts with synthetic text. The [headless exercise](../src/ui/agent/bui_drafts_proof.blood) inserts the first response, edits it, attaches the revision once and asks a final question from memory. It saves four screenshots. Add `--edit` to request a fourth turn, edit the same block while the agent works, compare both versions, apply the draft and check that Undo restores the human edit.

## Design notes

The following [early Paper walkthrough](agent-workspaces.md) explores separate participant workspaces. The shared transcript described above supersedes its provider-specific conversation and disclosure rules for Chat.

## What Reply means

In **Printer quotes**, ask Codex and Opus to compare the same four inputs. Pick Codex, type “What about insurance?” and press **Reply**. Codex answers in its existing conversation. Opus sees nothing new. Change the margin in **Your copy**, attach that version, and ask Codex to recalculate. The attachment shows up by name with a preview. Switching to Opus restores its own history and unsent message.

There is one composer below the selected participant's work. **Reply** sends just the new text and explicitly attached versions. **Send my edit…** preattaches the complete edited group, including required data, and opens the same composer. **Ask both…** names both recipients, shows the outbound copies and warns when prior contexts differ. For an independent comparison choose **Start fresh** for both. A participant never automatically gets another's transcript. Share a selected answer the same way as any other attachment.

A reply shows the recipient and a compact summary such as **Codex · Printer quotes · 4 earlier inputs**. Expanding it distinguishes **Already shared** from **Sending now**. No forced setup or resend of the entire note on every turn. Show **Start fresh** next to the recipient. It creates a new provider conversation with only the listed materials from Scratch. A new provider session can still inherit the agent's configuration, tools and memory. Never promise a sandbox or provider-side deletion.

## Identity and ownership

| Value | Owns | Does not confer |
| --- | --- | --- |
| Conversation | Local ID, title, ordered messages and references to each participant's replies and drafts | Agent access to the library |
| Participant | Stable local ID scoped to that conversation, chosen adapter, account/profile, workspace identity, exact remote session ID when established | Permission to search other sessions or switch by display name |
| Message | Immutable ID, text, recipients, approved attachment versions and optional reply-to ID | Automatic access to a parent run |
| Turn | One recipient's execution of one message. Use that execution’s run ID as its turn ID. Each new turn gets a distinct run. Record provider turn ID where available. | Rights from an earlier run |

A message that delegates work is the [errand](errand-protocol.md). Its payload and output contract freeze on Send. A plain question defaults to one text answer and zero attachments. A run can publish several versions. Typing, selecting a block, opening a preview, receiving tokens or publishing a checkpoint starts **zero** turns. A complete answer that asks a question can end its turn. A user reply starts the next. Provider permission requests use a separate decision bound to the pending provider request ID. They never turn a normal reply into approval.

**Start fresh** keeps the old turns visible behind a divider in the same scratchbook. Allocate a new binding generation for the participant and an empty disclosure record. Keep old messages attached to their original generation. Switching accounts also requires a new binding and explicit confirmation. A delayed event can only resolve its original run. A reconnect to the exact prior session preserves its disclosure record.

Keep a single scratchbook per participant in the conversation. Each turn adds an entry. The run host owns posted results. The editor owns the mapping from conversation to participant, local drafts, reply text and its outbox. The provider owns conversation history. Record the input references previously disclosed to each participant. A later answer can depend on any of them. For computed imports conservatively check that cumulative basis, including older attachments. If prior provenance is missing, offer text or a fresh run. Provider context may be compacted, so supply exact required versions explicitly for reproducible calculations.

## From a button to a running agent

Discover capabilities per configured adapter. A model name like Opus cannot identify a destination. Store a profile and the resolved session binding. Default to a Scratch-created conversation in a dedicated working directory. Require explicit selection and host support before offering an existing external conversation. Never infer it from the focused Rex pane, recent project or last session.

| Adapter | Start and follow up | What to verify |
| --- | --- | --- |
| [Codex app server](https://learn.chatgpt.com/docs/app-server) | Initialize, call `thread/start` once, then `turn/start` with the bound thread ID for every reply. Use [thread resume](https://github.com/openai/codex/blob/main/codex-rs/app-server/README.md) for that exact ID after detach. | Match turn IDs on updates and completion. Negotiate interrupt and steering support. Pin the supported experimental API version. |
| [Claude Agent SDK](https://code.claude.com/docs/en/agent-sdk/streaming-vs-single-mode) | A small bridge keeps one streaming input session. Feed the next user message after the previous result. On restart [resume by session ID](https://code.claude.com/docs/en/agent-sdk/sessions). | Validate actual account and working directory. Avoid “most recent”. A process restart need not reset the conversation. |
| [OpenCode](https://opencode.ai/docs/cli/acp/) or [Antigravity](https://antigravity.google/docs/cli/acp/) | Use an Agent Client Protocol (ACP) client over local stdio. Initialize and create [one session](https://agentclientprotocol.com/protocol/v1/session-setup) per participant, send [successive prompts](https://agentclientprotocol.com/protocol/v1/prompt-turn) to that ID. | Probe resume, tools and cancellation. OpenCode's ACP process is private and does not attach to its shared service. Check available models at setup. |
| Existing host integration | Only enable if the host offers a documented destination, delivery method and return path. [Claude Code Channels](https://code.claude.com/docs/en/channels) require an opted-in host. | Queue confirmation does not establish execution. On the inspected Codex CLI, `queue --resume` can succeed even when resume fails. |
| Plain Scratch MCP or a terminal | [Our adapter](../src/agents/transport/agent_mcp.blood) responds to tool calls. **Copy instructions** is always available on an explicit click. | No arbitrary wake-up. Reserve **Queue for pickup** for a client explicitly implementing invitation polling, with an expiry and cancellation. |

**First experiment.** Use one supervised local runner process and one ACP implementation. Run a fixed executable with an argument vector. Send structured input over pipes. Do not interpolate text into a shell command, inject keystrokes, put a token on the command line or give the provider the library path. Use an explicit working directory with no user project by default. Show the provider and model, account when available, tool policy and any possible charges before first use. A local client can still transmit content to a remote provider. Do not auto-approve tools. Decline unsupported permission requests and surface them.

For the first text path, the runner gets the approved copies and instruction over its private channel. The model needs no Scratch token. The runner translates a complete user-facing answer into a single text publication and finish. Stream assistant text as provisional display only. Never publish reasoning, tool logs, permission prompts or incomplete JSON as an answer. Add scoped MCP read and publish tools only for rich output. Bind them to a run inside the adapter, invalidate them at close, and prevent an old process from reusing a later turn's authority.

### Minimal runner contract

```text
open(profile, workspace, new | resume(exactSession)) -> binding + capabilities
send(binding, runId, message, frozenAttachments) -> correlated events
cancel(binding, runId, providerTurn?) -> request pending
detach(binding) -> release resources

events = started | textDelta | permissionRequested | checkpoint
       | completed | interrupted | failed | disconnected
```

Normalize host events at the adapter. Include binding generation, run ID and monotonically increasing sequence. Associate responses without provider turn IDs with the single outstanding prompt. Never assign a previous turn's stream to the next. An uncorrelated stream after disconnect requires a new binding before more prompts. **Detach** must not implicitly delete a saved remote session.

### Delivery and failure rules

1. **Compose.** Scope unsent text to conversation and participant. Selecting another recipient never sends it. Show Run, pickup or copy capability before sending. Mixed selections must spell out the action per recipient. Never show **Send to both** when only one can start.
2. **Freeze.** Resolve references and exact bytes on the editor thread. Recheck edits made during preview. Persist the approved message plus one delivery record per participant before invoking an adapter. Fail the send if recording fails. An exact duplicate click on this intent returns its deliveries.
3. **Dispatch.** Permit one live turn per provider session. Preserve an editable follow-up while busy. Offer **Send** when idle. Never automatically send a draft, silently cancel, steer or combine prompts. If the user explicitly stops a turn, wait for the terminal result before allowing the next dispatch.
4. **Report.** Show **Starting** while opening or writing. **Working** requires a correlated start or meaningful event. An adapter claim alone only means received. An answer becomes **Finished** after validation and durable publication. Distinguish refusal, cancellation, failed persistence, truncated output and ending without a usable answer. Commit a late success only if it won the close race.
5. **Recover.** Persist a write-intent marker before the first possible provider write. If delivery is provably unsent, retry the same intent. Once a write might have occurred, never automatically repeat it. After a crash or lost acknowledgement show **Couldn’t confirm**. Reconcile by exact provider IDs when supported. Otherwise offer **Check in agent** and an explicit **Send again…** warning about duplicate work or charges. A new attempt gets a new run. Block competing writes to an uncertain session.
6. **Stop.** Close Scratch read and publish access independently of provider cancellation. Show **Stopping…** while awaiting confirmation. If the provider is unreachable, say **Access ended · Agent stop unconfirmed**. Reject later publications. Never infer that revoking Scratch access stopped remote computation.
7. **Return.** Persist opaque resume handles separately from credentials. Show when a [temporary conversation expires](errand-protocol.md#deadlines-persistence-and-recovery) and offer **Keep conversation** for longer projects. Reconnect to the exact account, workspace and session or offer **Start fresh** with a preview. Never silently replay transcript history. Expired grants require renewed approval, even when the provider can resume. Earlier shared content may remain in that session. If the user wants a narrower conversation, start fresh. After-Quit execution is a separate capability and stays off for an app-owned child process.

## What the Paper screens require

[All 17 frames](agent-workspaces.md) are studies. This mapping resolves ambiguities in the drawings. Proposed type names below describe responsibilities in the existing `scratch` namespace.

| Screens | Shared implementation | Required correction or test |
| --- | --- | --- |
| 01, 06, 10, 15 | One composer and one immutable outbound packet. Render compact summary and expanded preview from the exact same data. | 06 includes the complete edited group as a named attachment. Never synthesize the attachment from the visible diff. 10 appears only for a detached runner. |
| 02, 11, 12, 16 | Project each run's delivery, last complete answer and access state into one participant row. | A pickup-only agent is visibly different from one that can start. Show recovery and access separately from presence. |
| 03–05 | Pin versions by identity. A draft is an editable group with its own history. | 03 must expose the editable margin calculation to reach 04. Both answers get their own Edit and Keep actions. Label changes by group and turn. |
| 07–09, 17 | Stage one ordered delta, preview and consume one decision at most once. | If the insurance paragraph was taken in 05, show it in 07 and insert it in 09 unless explicitly deselected. A changed prose quote in 08 cannot prove a recomputed price. 17 offers insertion first for unrelated text. |
| 13–14 | Use the same decision presenter and action validation as 05, 08 and 17. | Combine Drafts and pending live reviews in one toolbar entry with distinct counts. A live proposal never confers run access. |

In the local strict Folio rendering test for 100 copies, changing the margin from 15% to 20% raised the unit price from $7.35 to $7.80. Changing structured freight from $104 to $118 at 20% gave $7.98. Screen 08 can show those prices only if the formula uses that verified field. For a prose-only change, show the two passages and offer **Ask for a new estimate**.

### Implementation seams

- **Pane and focus.** Add a side pane alongside the [reference column](../src/ui/shell/bui_shell.blood#L89). Share one auxiliary slot with Reference, restoring the previous view on Back. Avoid `b.panel` for side-by-side work. It suppresses [shortcuts](../src/ui/shell/bui_shell.blood#L28) and [input flushing](../src/ui/shell/bui_host.blood#L105). Choose side, full-width comparison or compact Back routes from measured available space after sidebar, minimum text width and controls. Save the calling field, selection and scroll anchor. Resizing changes placement only.
- **Edit target.** Bind every queued field or Folio action to `(surface, document/draft ID, stable block ID, revision)`. Resolve indices just before applying. Extract a reusable buffer with Document, History and active block plus a separate [editor view](../src/ui/editor/bui_editor.blood) holding fields, selection, composition and layout. The note alone owns its file session. Never swap `b.s` temporarily to draw a draft. Prototype a dedicated draft tab before two simultaneous editors. Route Undo to the focused editor. Never run [library move recovery](../src/ui/shell/bui_actions.blood#L11) on a private draft.
- **First edit.** Pin fully loaded bytes before [composition](../src/ui/editor/bui_editor_input.blood#L347) can delete a selection. Start provisional local editing and keep the original selection until commit. Restore it on cancellation. Make the first successful input one normal undo step. Background publication advances the head only. For a Folio control, validate the page stamp and run [folio_replacement](../src/folio/render/folio_reader.blood#L87) on the draft document. The current [queued replace](../src/ui/folio/bui_folio.blood#L317) implicitly addresses the main note and cannot be reused unchanged.
- **One decision path.** Extract the domain checks from [bag_accept](../src/ui/agent/bui_agent_review.blood#L94). Source-specific adapters produce a pinned delta, guards and preview stamp. Recheck access, target, placement, inputs and effects on the UI thread before [ag_merge](../src/agents/agent_delta.blood#L199), validation and one [ag_commit](../src/agents/agent_engine.blood#L121). Separate human import history attribution from agent ownership. Preserve the caret by stable ID and end the typing group. **Undo insertion** is available only while that exact entry is on top. The [existing line diff](../src/tools/playground/playground_diff.blood#L197) is for display. Never apply a heuristic hunk from a fallback diff.
- **Storage.** One locked run store per library. Start embedded, with ordered durable writes on a bounded worker off the UI thread. Later run the identical store in a separate process when background execution is enabled. Change mode only when idle and the previous owner releases the lock. No active migration, quota split or second store. Use the [private atomic write pattern](../src/agents/agent_store.blood#L101) and treat an uncertain sync as unknown. A worker publishes immutable completions to the event loop. No worker holds mutable UI state.

### Prove before expanding

Start with a frozen local fixture. Insert an ordered three-block answer above the caret, undo once and verify note bytes, block identities and selection. Then drive one runner through three turns, switching focus mid-stream. Kill it before write, after write and during stop. Confirm a draft never changes the open note, one duplicate click never starts a second turn, and a missed acknowledgement never resends a paid prompt. Only then add a second provider, grouped results and background execution.
