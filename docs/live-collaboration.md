# Live collaboration in Scratch

**Proposed live review profile.** See [Working alongside agents](agent-workspaces.md) for the architecture and the separate path for frozen inputs and agent scratchbooks. This document covers human-reviewed edits to live notes while the desktop is running. The [control guide](control.md) describes what ships today. The [Paper studies](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4) show the original directions in A and B and the proposed behavior in C. They are editable snapshots.

A writer can finish a sentence while an agent checks a quote, another agent drafts a paragraph, and a third loses its connection. Nobody takes the keyboard. A decision belongs beside the work it affects. Scratch can explain exactly what will change before the writer agrees.

## Walk the prototype

| Paper frame | Action and expected result |
| --- | --- |
| [C1 · Write](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/a6AI) | Type the printer note. Codex has submitted a freight change and started a separate task on the back cover. Only the submitted change counts toward **1 to review**. |
| [C2 · Review](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/a6HF) | Open the freight mark. Inspect the source, unit cost, total and break-even point. The text and caret stay fixed. Accept once. |
| [C3 · Compare](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/a6OC) | Codex submits its back-cover draft. You then add “turned off their phones”. Open Compare. Your words stay in the note. The draft is beside them. Revert is still available for freight. |
| [C4 · Compact](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/a6X8) and [C5 · Open](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/a71X) | The same work in a narrow pane. Open the check mark. Keep the selected row, its column headers, total and typing line visible. |
| [C6 · Long draft](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/aAZH) and [C7 · Read in full](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/aB74) | A 60-word alternative takes two lines in the margin. **Compare draft** opens the current text and the proposal at reading width. **Back to Print run** returns to the same caret. |

The order in C3 matters. Scratch holds both versions once a proposal lands. If the writer changed the block **before submission**, reject the stale write and return a fresh read path. Never invent the missing base for comparison.

## Primitives

The desktop editor owns each library document. The [run host](errand-protocol.md) owns only isolated assignments and published results. The UI, CLI and MCP adapter use the same validation and staging functions. Renderers choose how to show a change. A client cannot provide button labels, render markup in the controls, or authorize itself.

| Value | Fields and lifetime |
| --- | --- |
| Session | Random public ID, display name, grant reference and negotiated features. Issue on approval. End on revoke, expiry or quit. The private grant token stays in the adapter. |
| Reference | Library-local document ID and optional block ID. An optional range adds a block version, UTF-8 start and byte length. Resolves to one object or fails. |
| Observation | A reference plus the version read. A citation may add a locator such as a page number. An observation can supply context without granting permission to write. |
| Task | Session, task ID, target references, short activity label, sequence and expiry. A session can work on several tasks. A task conveys presence only. |
| Change set | Versioned, immutable ordered steps for one document, write guards, read dependencies, optional citations and optional predecessor. One decision covers the entire set. A task may submit several independent sets. |
| Preview | Scratch computes a delta, consequences, diagnostics and a review stamp for a specific live state. Rebuild on demand. Never write a preview into the document. |
| Proposal | Submitted change set, author session, saved base and proposed blocks, decision state and ID. Can outlive a task. |
| Receipt | Accepted proposal ID, affected block IDs, postconditions and inverse delta. Local to the running app and bounded. |
| Event | Ordered record of a transition, scoped to the recipient. Used for refresh, progress, revision requests and decisions. A snapshot remains authoritative after a gap. |

A range locates a highlight. A block version protects a text edit. A document revision protects structural changes. None of these confers access.

### Resolve and guard

1. Authenticate the session, check the method and grant, and resolve the document inside the current library. Verify its UID even when the path matches. Use the approved project membership and epoch. Check again at publication and at each decision.
2. Mask out-of-scope references **before** computing versions, outlines, effects or events. Reject edits touching masked data. Return the same `unavailable` for missing and unauthorized targets. A new reference never widens the grant.
3. Bind targets once, when the user shares or the agent explicitly chooses them. Changing tabs, selection or focus cannot redirect a later call. A selection may locate work inside an approved note. Offer selection-only access only after reads, effects, events and errors can all enforce that boundary.
4. Issue an opaque block version for its stable ID and all [same_block](../src/editor/history.blood) fields. Use a deterministic, length-delimited encoding with explicit absent values. Fold, preview, selection and placement are presentation state for a text patch. Preserve their live values. A renamed alias or changed language invalidates the guard. Never use a version as identity.
5. Store **writes** separately from **reads**. A changed write target invalidates the edit. A changed cited source invalidates the justification even when the target matches. Derived effects can change independently of both. Record the actual inputs the renderer used. Treat an incomplete dependency trace conservatively by invalidating on any visible note change.

### Change set v1

- Require `version: 1`, `document`, one guard and 1–128 ordered `steps`. Reject unknown fields, duplicate keys and unsupported versions. Each step names a [block operation](../src/agents/tools/agent_blocks.blood) or `folio.set` allowed by the catalog for that grant. Exclude presentation commands such as `block.fold`. Layout and navigation stay outside the change set.
- Use exactly one of `writes` or `base_revision`. In v1, `writes` contains one block ID and version in the target document. Allow one `block.patch`, `block.replace` or `folio.set` on that block. Verify the staged delta touches only its text. Patch offsets and lengths count UTF-8 bytes. An optional `expected` must match exactly. It cannot replace the version check.
- Use `base_revision` for any allowed operation, including all structural edits and batches. Check it at submission and decision. Require complete document visibility for a document guard. No partial commits. Several independent suggestions can use separate block guards and decisions.
- Optional `reads` lists required versioned observations, including sources in other approved notes. Optional `evidence` cites those observations by zero-based index and may add a display locator. Reject unknown indices. Both arrays default to empty. Scratch can check declared dependencies and its own calculation inputs. It cannot detect a source the agent omitted.

Extend this contract by adding a typed reference or renderer when the data calls for it. Add an operation only for a mutation the current steps cannot express. A new renderer must still work with the source diff, authorization and undo rules below.

## One path for every edit

Use the existing [block commands and staging engine](../src/agents/agent_engine.blood). The schema allows a closed list of typed operations. There is no arbitrary command string, network fetch or second scripting language. Each operation declares its arguments, permissions, mutations, limits and examples once. Derive validation, CLI help, MCP schemas and capability discovery from that declaration.

1. **Read.** Return a bounded outline with stable IDs, language, alias, size and versions. Fetch full text only for requested blocks. Resolve the user's selection only with explicit permission. Reuse the existing paged reads.
2. **Stage.** Validate argument types, guard kind, budgets, references and permissions. Apply steps in order to a copy of the authorized document. Validate the result. Compare actual changes with declared targets. Reject the whole batch on any failure. Reject references to IDs invented within a batch. A future version can allow a local handle bound by a successful creation step, scoped to later steps in that batch.
3. **Preview.** Compute the proposed delta and apply it to the current state with [ag_merge](../src/agents/agent_delta.blood). Produce text differences and any applicable renderer effects. Discard the working copy. No focus, undo, file, presence or approval changes.
4. **Submit.** Run the same stage again. Keep the touched before/after blocks and placement anchors. Reject an empty delta. Publish a complete proposal or an explicit error. There is no visible half-written version and no need to call preview first.
5. **Decide.** The user opens a fresh preview. Bind the decision to the proposal ID, library, document, current touched versions, placement, evidence versions and displayed effects. Drain pending human input first. On click, recheck identity, project, disk, guards and preview against live state. If anything relevant changed, refresh and require a new decision. Unrelated typing must not starve a fully traced preview.
6. **Commit.** Revalidate the merged document, reserve undo space and apply once through [ag_commit](../src/agents/agent_engine.blood). Settle the proposal and emit the outcome only after success. An open note follows normal autosave. A background operation must save before reporting success. Show a save failure and keep recovery available. Never retry a commit solely because receipt or review persistence failed.

### Writers and undo

The live collaboration profile grants **Propose** for human notes, whether visible, hidden or closed. The editor can accept a change without opening the target in a new tab. A direct write under this grant returns `suggestion_required` without writing or enqueuing anything. The client can explicitly submit a proposal. An errand grant can never target notes. An import is the writer's own decision and uses the same guarded staging and history functions.

Keep existing explicit direct editing available as a separately identified compatibility mode with shared undo. Any future direct editing of notes in this profile must be visible, off by default and enabled per note. Never silently change an existing successful call into a suggestion. Before enabling direct coediting in the new flow, preserve selection and viewport through external edits and guarantee predictable undo. Guard every write path, including transactions, streams, Folio, telemetry starts, history, editor tools and library operations. A background task cannot invoke focus or layout commands through a document grant. Existing telemetry reports have specialized history rebasing. Keep that opt-in facility separate from task status.

An incoming proposal leaves undo, redo and typing groups alone. Accept, Use draft and Revert are deliberate user edits, each with one normal undo entry. They clear redo according to normal editing rules. Never skip a positional history entry to find a particular author. Revert uses a fresh inverse delta, checked against the exact post-accept blocks and any necessary structural anchors. A subsequent edit elsewhere survives. An edit to any affected block changes Revert to Compare. If the inverse is already satisfied, retire the receipt. Undoing an acceptance does not resubmit the proposal.

Limit receipts to the latest 16 or 4 MiB of retained deltas per library, whichever comes first. Evict oldest first. Offer Revert only for inverses that fit and can be checked. Keep the latest applicable receipt in the margin until displaced and the others in Activity. Release on library switch or quit.

## Worked example

Use the [Nightfall formula](../Demos/Folio/Nightfall.folio) with [costs.json](../Demos/Folio/costs.json). The prototype note has four blocks. It contains a Folio page, its JSON input named `costs`, a Markdown printer note and a Markdown back cover. The cover thumbnail is a separate pinned reference. The cited printer quote is a separate approved note. A rendered cost row points back to its JSON source. This fixture extends the demo.

The following is the proposed change payload shared by preview and submission. Substitute the IDs and versions returned by a read. Offset 144 points at the first byte of `80.00` in the checked-in JSON with its original line endings.

```json
{
  "version": 1,
  "document": "d_print",
  "writes": [{"block": "b_costs", "version": "v_costs"}],
  "reads": [{"document": "d_quote", "block": "b_quote", "version": "v_quote"}],
  "steps": [
    {"method": "block.patch", "id": "b_costs", "start": 144, "length": 5,
     "expected": "80.00", "text": "104.00"}
  ],
  "evidence": [{"read": 0, "page": 2}]
}
```

The agent cites a source. Scratch checks that it can resolve the citation and displays it as attribution. The app cannot certify what the quote says. Hide a citation on loss of access. An unavailable required source blocks acceptance. A changed source shows **Source changed** and requires a fresh submission. A locator never turns into a filesystem path or a URL to fetch.

Extract the trial evaluation in [folio.try](../src/agents/tools/agent_folio.blood) so both documents are evaluated from the same input snapshot. An effect is a typed pair of old and new values with a source reference, output reference, label and unit. The renderer chooses rows and formatting. Highlight the edited unit price and derived amount. Include total and copies needed to break even. If a mapping is ambiguous, show the source diff. If evaluation fails, is truncated or depends on unauthorized data, omit unverified results and require full review. Never display guessed consequences.

| Run | Current cost | Proposed cost | Break-even at $12 |
| --- | ---: | ---: | ---: |
| 50 | $340 | $364 | 29 → 31 copies |
| 100 | $600 | $624 | 50 → 52 copies |
| 200 | $1,120 | $1,144 | 94 → 96 copies |

A switch from 100 to 200 copies while C2 is open must invalidate the displayed effects. The first click refreshes the numbers. A second click can accept the revised preview. Changing the printer note alone leaves the calculation valid.

### Reuse beyond writing

| Task | Observations | Steps and decision |
| --- | --- | --- |
| Reconcile an invoice | Cite an approved CSV row | Set a Folio value and append a findings block under one document guard. A failure cancels both steps. |
| Prepare a gallery | Inspect approved captions and a production checklist | Move a gallery block and patch the checklist together. Submit optional caption fixes separately so the writer can choose each one. |
| Check references | Read authorized blocks and report progress by task | No steps, proposal, review count or undo entry. The task ends when the check finishes. |

The same preview and decision rules apply to every change. Only the rendering layer needs to know how a cost table or gallery looks.

## Client contract

Design target for a versioned collaboration profile. Keep the existing CLI and MCP entry points. A shared router serves both. The desktop owns live note grants, presence, proposals and their event streams. Run credentials are separate. An adapter may retain its private token but has no authority to expand access. Never put a bearer token in a skill, tool result, event, task ID, UI label or diagnostic.

| Method | Inputs | Result |
| --- | --- | --- |
| `connect` | Agent label, optional project and requested edits, supported features | On human approval, public session ID, effective scope and negotiated features |
| `context` | Optional approved document and cursor | Target, authorized outline, versions, capabilities, limits, outstanding requests and next cursor |
| `read` | References, optional byte offset and limit | Authorized content, versions and pagination. Report invalid UTF-8 boundaries |
| `task.update` | Task ID, increasing sequence, state, targets and optional label | Latest sequence and expiry. States are working, waiting, done and cancelled |
| `preview` | Change set | Bounded diff, conflicts, effects and omissions with no side effects |
| `submit` | Change set, title, optional task ID and `replaces` proposal ID | Proposal ID, state, persistence status and event cursor. Always requires a human decision |
| `proposal.update` | Own proposal ID and either withdraw or acknowledge a revision request | Current status. Acknowledgement requires the request ID |
| `changes` | Cursor, optional document or task filter and optional revision listener renewal | Scoped events, next cursor and gap flag. Return only the caller’s outstanding revision requests |
| `discover` | Optional capability group or method | Runtime-supported typed signatures, access, examples and limits |

Keep specialist methods available via the existing API. Use a stable, small MCP core for hosts that cache tool lists. Advertise only supported methods, filter discovery by grant, and enforce authorization again on every call. A new tool list is a convenience. It never substitutes for checking a request. Use typed results plus text fallback. Legacy hosts retain current names through a compatibility profile. Never expose an unrestricted method executor.

### Delivery and retries

- Each mutating collaboration call after connect carries a session-local, strictly increasing integer `request_id`. Serialize mutations per session in the client transport. On a timeout retry with the same ID and payload before advancing. Reads and previews need no ID.
- Check live access before replay. Join an identical in-flight request to its original call. Keep the high-water mark and last 64 outcomes per session with a canonical payload fingerprint. An exact replay returns the original outcome and ID without effects. Never replay an old cursor as a new event or recreate a settled proposal. Reusing an ID with different data gives `request_mismatch`. An unknown ID at or below the high-water mark gives `outcome_unknown`. Inspect state before deciding what to do. Never re-execute it. Do not cache note contents. Recheck the proposal state separately after a replay.
- A connection request is tied to its waiting socket and approval ID. A dropped request, denial or timeout grants nothing. A fresh connection always requires new approval. Revocation clears session capabilities, subscriptions and retry state. A new session cannot adopt work by repeating a label.
- Return stable error codes with a retry policy. `busy` permits a new attempt with a new ID after interaction ends. `block_conflict`, `document_conflict` and `source_changed` require a read. `suggestion_required` requires explicit submission. `unavailable`, `invalid_step` and `limit` need a changed request or scope. Never report an uncertain write as a definite rejection.
- Preserve existing ceilings of 4 MiB per frame, 128 steps, 32 MiB staged block data, 16 grants and 12 pending proposals totaling 16 MiB. Limit the new profile to four pending proposals per session within the shared ceiling. Under pressure return `limit` and keep all accepted work. Validate a replacement against the net budget and swap atomically.

### Presence and events

Assign independent task IDs within a session. Track at most eight live tasks per session and 16 authorized block references per task. Treat labels as plain single-line data up to 40 characters. Use a built-in verb when the label is absent. Repeated or older task sequences never revive finished work. A terminal task ID cannot be reused in the same session. Bound retained task records to 256 per session by using monotonically allocated task numbers and rejecting evicted numbers.

A client can send a heartbeat every 10 seconds during active work. Stop showing motion after 15 seconds without a task report. Remove the claimed location after 30 seconds or immediately on finish, withdrawal of that task, loss of access or known disconnect. Expiry means no recent update. It does not establish why the client stopped. Heartbeats, event subscriptions and passive reads of the queue never extend the one-hour idle grant. Check elapsed time across sleep. Use manual clocks in tests.

Presence lives outside the note, version history and saved reviews. Receiving a proposal does not finish unrelated tasks. A client that sends no presence gets no speculative working indicator. Display authors by session, disambiguating duplicate names such as Codex and Codex 2. Session IDs distinguish connections. Labels remain self-reported.

Project a bounded event stream per recipient with a fresh stream ID and a monotonic sequence. Reuse the existing 256-event bound. Filter **before** numbering so an unshared document does not leak activity through sequence gaps. Send only event type, authorized references, opaque IDs, versions and outcome. Never include note text, ranges, raw labels from other clients or unseen proposal titles. Selection tracking requires an explicit opt-in. On a gap, restart or revocation drop stale locations and rebuild authorized state via context. A grant must not expose another grant's feedback.

## Decision rules

Keep the proposal lifecycle separate from its current preview. A proposal starts `pending` and can become `revision_requested`. Terminal outcomes are `accepted`, `dismissed`, `withdrawn`, `superseded` and `already_applied`. A decision consumes one unresolved proposal on the app's UI thread. Cancel any remaining revision request on settlement. Queuing a revision leaves the existing draft available until settled.

At each decision check access and identity first, then exact after-match, write guards, required sources and finally the displayed effects. A target conflict takes the writer to Compare. If a source is also stale, disable Use draft until a new proposal arrives. An exact after-match includes structure for structural edits. A stale document guard always requires a fresh submission unless the entire change is already present.

| Condition | UI and transition |
| --- | --- |
| Submitted, target matches | Ready. Open the preview. Accept commits once. Dismiss closes without a history entry. Closing the card just collapses it. |
| Newer text on the same block | Compare. Hide Accept. Underline only edits recoverable from an exact comparison. If the proposed result is already present, close as already applied. |
| Keep mine | Dismiss the proposal. Leave the document, focus and history unchanged. |
| Use draft | Only for a complete, visible, single plain-text or Markdown replacement with unchanged block identity and metadata. Show the whole replacement and the current text. Explicitly replace the displayed block using a new guarded delta. A changed stamp cancels the click. Never force a stale merge. |
| Request revision | Keep the existing proposal and set its state to revision requested. A new submission with `replaces` must come from the same live session for the same document and targets, after a fresh read. Mark the earlier proposal superseded only when the replacement succeeds. |
| Agent withdraws | Only its own unresolved proposal can be withdrawn. Keep the note intact. An accept and a withdrawal racing each other have one winner. The loser receives the settled state. |
| Block deleted, split, moved ambiguously or replaced | Drop its range. Retain the proposal in Activity with the reason. Never attach it to a nearby block. Follow an unambiguous move only for stable text targets. |
| Multi-step conflict or incomplete preview | Open full review. One stale step holds the entire set. No per-step acceptance or forced replacement. |
| Session ends | Clear presence and private delivery queues. Submitted proposals remain reviewable under existing retention rules. Recheck project epoch, document identity, source access and review eligibility. An explicit revocation disables new agent work immediately. Expired project membership prevents acceptance. |

### Requesting a rewrite

A [configured runner](agent-turns.md) can take a follow-up in its existing conversation. Offer **Reply with my edit…** with the exact copy for approval. Its answer returns to Drafts. A live replacement still requires a current live grant and a new guarded proposal. A plain MCP connection cannot start an agent turn.

C3 depicts a client with a live revision listener. For this path only offer **Ask Codex to keep my edit** when the client negotiated revision handling and renewed its listener via `changes` within 15 seconds. Enqueue a request scoped to the original session, proposal and current version. The agent retrieves the current text through a normal authorized read. An acknowledgement records receipt, never completion.

For a pull-only client that supports revision requests and has a valid session, offer **Queue for Codex**. Show **Queued** until acknowledged. A live request with no acknowledgement in two seconds also becomes queued. A client can retrieve requests after losing events via context. On disconnect or without revision support, offer **Copy request**. Copy a short instruction on explicit click, with no credentials or note text. Keep mine and Use draft remain available where safe. Dismissal cancels outstanding delivery. A late replacement cannot reopen a dismissed proposal.

### Saving and recovery

Retain the user's opt-in for saving complete reviews. Version the [review store](../src/agents/agent_store.blood) to persist new guards and evidence references with their proposal. Read old version 1 records through full review. Never persist a live listener, task, token, queued instruction or inverse receipt. Reopened proposals have no live author session. Resolve evidence under the user's current access and the original scope. If either cannot be verified, disable acceptance and offer dismissal. Never revive the agent's grant. Do not infer identity from a label. Preserve unreadable or changed stores and show recovery options.

If a crash separates the note save from review cleanup, compare the stored before and after blocks with the live note on recovery. A complete after-match is already applied. A before-match remains pending for a fresh decision. Mixed or unknown state requires comparison. Never automatically reapply. Treat an already applied match as a document outcome, not proof of who wrote it.

## Editor behavior

- **Input wins.** Drain queued UI actions first. Reject document mutations with `busy` during composition, drag, resize or an unresolved editor flush. Never queue an invisible write for later. A connection request appears in the toolbar. Only a deliberate click opens consent. Keep the current approval timeout and click protection.
- **Stable reading position.** Capture document and active block IDs, all selection endpoints, focus, first visible block plus pixel offset, and the caret's screen position. For changes above the caret, compensate for the measured height delta before the next paint. Restore by ID. Map selection endpoints through a deliberate accepted replacement, clamp to valid text boundaries and preserve direction. Only an explicit navigation action changes tabs. A change to the user's active text never commits during IME composition.
- **Placement.** Measure the individual editor pane after sidebar and tile layout. At default type size and 952 logical pixels or wider reserve a 250 px review margin, 24 px gap, 48 px leading and 20 px trailing inset. Cap prose at 625 px in the reference layout. This leaves 610 px for content at the threshold. Recompute the threshold for larger type using the measured minimum content and review widths, independently of activity. Below it use a 40 px gutter. Never resize a pane when a task arrives.
- **Collision.** Show one expanded review per pane. Coalesce competing targets into a numbered mark. List proposals in arrival order, preserve selected ID and put decisions ahead of passive work. A mark opens its own entry. The toolbar opens a list grouped by note, with explicit navigation. Count unresolved decisions only. Suppress duplicate sidebar counts on the active note. Keep hidden tasks discoverable without auto-scrolling.
- **Compact review.** Measure the card against the viewport, caret line, focused control, target row, column headers and total. Place it above or below in free space. If neither fits, open a user-invoked full comparison with original and affected rows repeated. Return to the exact reading anchor on close. No automatic accordion. At larger text sizes or for long rewrites use the full comparison instead of truncating a consequential edit.
- **Long drafts.** Measure at the current font and margin width. Allow a complete inline alternative only when it fits within four rendered lines and the entire card clears the protected area. Otherwise show the author, word count and **Compare draft**. No internal scroll or acceptance of an unseen draft. Open the full comparison on demand with a single scroll surface, visible return action and decisions after the text. Recheck the live version before replacement.
- **Interaction.** Provide keyboard access via the command palette and focusable marks. Enter opens the focused mark. Escape closes the review and restores focus. Enter in an editor still inserts a newline. No default destructive key. Use text and icons as well as color. Expose author, task, target and state to assistive technology. Announce decisions once, never heartbeats. Honor reduced motion. Use a 200 ms delay for transient working marks and coalesce successive activity within 600 ms. Never delay revocation.

## What the copy should do

In [C3](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa4/a6OC), the heading **Codex’s draft** identifies the alternate text. It replaces **Compare with Codex**, which repeated the action that opened the card. **Based on your earlier text** replaces **You edited this paragraph after Codex read it**. Keep this line only when the two versions diverge. Omit **Saved locally** during ordinary typing. Surface a save failure where the writer can recover.

## Implementation and release gates

1. **Pure types and tests.** Extend [the contract](../src/agents/agent_contract.blood), [identity](../src/agents/agent_identity.blood) and [delta engine](../src/agents/agent_delta.blood). Introduce the versioned operations, reference resolver, guard validation, trial results and inverse receipts. Test with no window or socket.
2. **App authority.** Extend [Blood UI dispatch](../src/ui/agent/bui_agent_dispatch.blood), [access](../src/ui/agent/bui_agent_access.blood) and [review](../src/ui/agent/bui_agent_review.blood). Use one decision function for margin and full review. Keep new requests, receipts and task timers in the per-library agent state. Do not duplicate the editor model.
3. **Paint and input.** Add a measured overlay to the [editor](../src/ui/editor/bui_editor.blood) and a queue entry in the [shell](../src/ui/shell/bui_shell.blood). Store anchors by ID. Keep caches out of saved note contents. Compute preview effects on immutable snapshots, discard late results by generation, and check the current stamp on the UI thread. Bound work per frame and coalesce presence updates.
4. **Transport.** Adapt [CLI](../src/agents/transport/agent_cli.blood) and [MCP](../src/agents/transport/agent_mcp.blood) to the shared catalog. Expose setup, status and removal through a small skill that reads the installed CLI's guide. A startup hook may report available context but can never issue a grant. Test cached and refreshed tool catalogs. Keep the collaboration protocol independent of AppKit.
5. **Linux.** The current [entry point](../src/main.blood) and [socket code](../src/agents/transport/agent_socket.blood) disable agents on Linux. Separate platform transport, peer credentials, event-loop wakeups, clocks and in-process token storage. Verify same-user local connections, revocation and the UI suite on Linux before advertising support. No network server or second library writer.

### Scenarios that must pass

Use a temporary library, deterministic clock, simulated clients and recorded UI actions. Treat these as implementation gates. The mockups only establish the intended geometry.

| Stress case | Pass condition |
| --- | --- |
| 1,000 keystrokes while two agents submit and a third disconnects | Exact expected text, selection and undo groups. Zero focus changes. No motion from the writer's screen anchor beyond one logical pixel, except natural typing and viewport limits. |
| 100 submit retries and a lost reply | One proposal, one outcome, one event. Reused ID with changed text fails. Evicted ID never duplicates work. |
| Same text, same target, two authors named Codex | Distinct sessions. Accepting one updates the other to Compare or already applied. Killing one never clears the other's mark. |
| 12 pending proposals and 16 grants | The next submission or grant over its quota fails cleanly. Retry and replacement at capacity still work. Revocation frees only its own session. |
| Two edits in different paragraphs of one block | Compare. No automatic prose merge. Two unrelated blocks can each receive a proposal independently. |
| A 128-step transaction fails on the last step | No live write, partial acceptance, receipt or undo entry. Step 129 fails validation. |
| Source changed, output changed, target changed | Respectively require new evidence, refresh preview, or compare. A stale click never commits. |
| Data changed after acceptance | After a printer-note edit, Revert preserves that edit. After a cost-block edit, Revert becomes Compare. Undo after successful Revert restores the accepted version. |
| Emoji, combining marks, reversed selection, IME and block drag | No split UTF-8, misplaced caret or lost composition. Reject invalid ranges and retry guarded operations only after interaction. |
| Rename, project archive, hidden reference or same path reused | Follow only authorized identities. No leaked title, count, event, snippet or effect. A stale project approval never revives. |
| Event 257, stale cursor, clock jump, sleep and restart | Refresh on a real gap. No phantom worker, revived grant or silent acceptance. Pull-only requests have no indefinite spinner. |
| 320, 640, 754, 951, 952 and 1200 px panes at 100% and 200% type | No hidden decision, clipped text, covered target or overlapping controls. Check keyboard return, contrast and reduced motion on both themes. |
| Disk changes mid-review, save failure, forced quit between writes | No duplicate application. Preserve unsaved text, distinguish a failed save from a failed decision and offer recovery. |

### A reproducible ordering test

Start with C2 open at 100 copies and the first submit reply lost. Run each permutation of eight events once. Use the original review stamp for Accept.

1. Replay the original submit with the same request ID.
2. The writer sets freight to $89.
3. The writer edits the printer note.
4. The cited quote changes.
5. The print run changes to 200.
6. The author withdraws the proposal.
7. The writer clicks Accept.
8. The writer requests Revert using the current receipt, if one exists.

Accept succeeds only if it precedes events 2, 4, 5 and 6. Revert succeeds only after a successful acceptance and before event 2. Every ordering must end with $89 freight, the printer edit intact and exactly one proposal ID. A standalone model of these rules produced 32,256 runs with no acceptance, 4,704 with acceptance alone and 3,360 with acceptance followed by Revert. Use these counts as a test oracle for the eventual implementation. The model assumes serialized decisions and a complete dependency trace. It does not test the running editor or transport.

For each stage run the focused tests beside the changed code, then the repository's Blood checks, full tests, lint and release build. Exercise the same request traces over CLI and MCP. Release live coediting separately from the proposal path. Range merging, arbitrary history reordering and cross-document atomic writes remain outside this design.
