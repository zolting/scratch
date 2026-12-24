# Working alongside agents

**Design proposal · v1** · [Conversations and turns](agent-turns.md) · [Protocol and recovery](errand-protocol.md) · [Live review](live-collaboration.md) · [Current behavior](control.md)

Leave a block with two agents. Watch their work arrive, pull a useful part into your own draft, then keep writing while both finish. Closing a window, changing tabs or reading a result never changes anyone's permissions.

## [Nightfall in Paper](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5)

The [editable walkthrough](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5) shows proposed states. Read each row left to right. The two outcomes after choosing blocks are alternatives, as are the two outcomes after Quit. The quotes and printer names are illustrative.

| Path | Screens |
| --- | --- |
| Share and compare | [01 · Choose what to share](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a78K) · [02 · Two agents, one request](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a7IG) · [03 · Compare independent answers](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a7OU) |
| Work on a copy | [04 · Edit your own copy](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a7V8) · [05 · Compare with a newer version](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a81M) · [06 · Send an edit back](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a880) |
| Bring work into the note | [07 · Choose what to insert](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a8EE) · [08 · If a source changed](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a8KS) · [09 · If inputs match · One Undo](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a8R6) |
| Work while away | [10 · Continue after Quit](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a8XK) · [11 · Return to finished work](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a9TV) · [12 · Recover an interrupted draft](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a9TW) |
| Live suggestions on a note | [13 · Live review · A quiet mark](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a9TX) · [14 · Live review · Decide in place](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/a9YJ) |
| Inspect the boundaries | [15 · Sharing detail · Exact copies](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/aAA3) · [16 · Access detail · Stop one participant](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/aAGH) · [17 · Replacement detail · Your note changed](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa5/aAMV) |

## A first use

1. In Nightfall, select the cost table, the pricing formula and two supplier quotes. Choose **Ask agents…** and enter “Compare the quotes at 50, 100 and 200 copies. List questions for the printer.”
2. Check the actual text each recipient will receive. Add any missing formula inputs explicitly. Choose two connected agents. Scratch suggests two outputs, **Comparison** and **Questions**, from a saved template. A plain request defaults to one **Result**. Choose **Send**.
3. Keep typing. **Drafts** in the toolbar shows two participants under one request. Open it beside the note to watch each one's last complete update. The writer's scroll position and caret stay put. A connected runner shows **Starting** until the agent begins work. A pickup-only client shows **Queued**.
4. In the first comparison, change the margin to 20%. The first input creates **Your copy** from the version on screen. Folio recalculates locally. The second agent cannot see it. When the first agent publishes again, **New version · Compare** appears without changing the copy.
5. Take one of the new rows into your copy. Select **Send my edit…** to ask for another pass with the revised margin. Check exactly what will be shared. The previous answers stay available.
6. Choose **Insert blocks** to place the comparison and an independent checklist in the note. Review any required inputs. One Undo removes that insertion. Both original results and your draft survive.

Offer **Continue after Quit** only with a standalone host and independent adapters for all recipients. Otherwise show **Until you quit** with the time limit.

The interface can be as small as a selection, an instruction and a destination. The vocabulary below belongs in the implementation. Users see **Drafts**, the name of the request, the participants and their results.

## Where the work lives

| Owner | State | Lifetime |
| --- | --- | --- |
| Desktop editor | Live notes, typing, IME composition, history, local copies, review decisions, library lock and file writes | The editor alone can commit to a library. Local drafts have their own recovery files. |
| Run host | Approved snapshots, per-participant runs, output versions, terminal outcomes and access checks | May run inside the app or as a local service. Each assignment has exactly one host for its lifetime. |
| Agent adapter | Connection, private credentials and execution of the user's request | A configured runner can start or resume an agent. Continuing after Quit requires an adapter that can run independently of the editor. |
| Views | Reading position, selection, comparison layout, pinned versions, follow mode | Local to the viewer. Closing a pane leaves the work alone. |

**One writer per object.** The editor owns notes and the run host owns published results. Neither patches the other's storage. Both use the same types and validation rules in Scratch Core. CLI and MCP use the same operations. A native client can render and edit without a server round trip.

This preserves the useful part of a server-first design. Work has an address and can survive its viewers. A background process earns its place when an approved external participant can continue after Quit. We can test that separately from rewriting an editor as a replicated client.

## Four additions to the existing model

| Concept | Meaning | Invariant |
| --- | --- | --- |
| Errand | Frozen instructions, approved inputs, output definitions, recipients, retention and deadline | Recipients get the same new bytes. Their earlier conversations can differ. Each Send creates an errand. |
| Run | One participant's attempt at that errand | One writer. Its access covers only the approved packet and its own results. |
| Output version | Immutable contents of a named result at a particular revision within a run | A reference to a version never follows the latest update. |
| Import | A user decision converting specific versions or local drafts into one guarded change set | Exactly one destination document and at most one undo entry. |

A **scratchbook** shows one participant’s turns in a conversation. Each turn uses one run. A **checkpoint** publishes a complete group and pins the resulting answer so a reader can return to that exact version. A **draft** is an ordinary local editable copy with a pointer to its base. None needs a new document format, permissions system or model provider. An existing [presence task](live-collaboration.md#presence-and-events) can indicate activity. It cannot prove publication or completion.

## Two ways to collaborate

| Intent | Use | What the agent receives |
| --- | --- | --- |
| “Review this note as I write” | Live review, while Scratch is running | A revocable grant for the named live document or project. Propose changes for the writer to review. |
| “Work from these numbers and bring me options” | An errand | The approved packet. A continuing session can remember earlier messages. Scratch shares no later edits automatically. |

The first path keeps the [Paper review studies](live-collaboration.md#walk-the-prototype). The second lets the agent explore privately. An errand never inherits a live grant. If that agent already has other access, show it at Send and offer to disconnect it. A name is self-reported. These boundaries control the Scratch API, not a program's independent access to files or a provider's retention practices.

### Sharing

- **Ask agents…** opens a preview inside Scratch. Use the selection when invoked on selected text, otherwise the chosen blocks. Show the recipients, instruction, complete sendable text, missing inputs, expiration and whether work can continue after Quit. Editing the selection underneath the preview invalidates Send until refreshed.
- Selected text travels as a standalone excerpt. Omit neighboring text, paths, library identifiers, hidden references, attachment data and credentials. A formula referencing other inputs offers **Include inputs…** with an explicit list. Missing inputs stay unavailable. No implicit traversal, file loading or network fetch.
- Keep original identities, matching versions and the approved excerpts locally for comparison. If the source changes, the writer sees **Inputs changed** with **Review inputs…**. Never send a change notification or fresh content to a participant automatically. Group follow-ups by conversation and participant, with an optional link to the message being answered. A new request can supersede the old one. Stopping old runs is a separate, visible choice.
- Offer **Send** for a [configured runner](agent-turns.md#from-a-button-to-a-running-agent) with a return path. A skill may explain the protocol. Neither a skill, pasted text, an alias, a Folio row nor a session label may authorize a run. Offer **Queue for pickup** only to a client that supports it. Otherwise offer **Copy instructions**. Copying creates no running job.

### Reading and taking part

- A request lists participants separately, even when their names match. Give the user **Stop** per participant and **Stop all** for the request. Do not count output updates as pending review decisions. A single finished indicator per request is enough. Show partial completion, interruption and expiration by participant.
- Default to following the newest complete checkpoint. Pause the displayed group on focus, selection, pointer down, scrolling away from the end, composition, drag, comparison or a screen reader entering it. Show **Show latest** when newer work arrives. Never replace a selected range or an open preview. Pin both versions when comparing across agents.
- On the first mutation, including paste, delete or the start of composition, clone the fully loaded, displayed version into a local editor before applying input. Adopt its selection, direction and scroll anchor. A partial or unloaded block offers **Load to edit**. Cancelled composition with no changes leaves no draft. Undo of the first edit returns to the pinned base. It never edits the agent's version.
- Label the result **Your copy**. **Compare** shows the common base, the local copy and a pinned agent revision. **Use this change** applies one unambiguous hunk to the local copy with a version check and one local undo step. An overlap shows both passages for manual editing. No automatic merge. A newer update never retargets the action.
- **Reply** continues the selected participant’s exact session. Send only new text and approved attachments. Keep an editable draft while busy. Switching participants restores their own draft. **Start fresh** opens a new session with a preview of the selected inputs. Never fall back to a new session silently.
- **Send my edit…** attaches the complete edited group to the same composer. Separate **Already shared** from **Sending now**. Show the pinned base, changes and expiry. Reuse the deadline when at least ten minutes remain. Otherwise ask for a new one. Changes to recipients, input scope or background permission and expired grants require renewed approval. Earlier messages may remain in provider history. No follow-up can read an earlier run through its new grant.
- Narrow panes use one view at a time with **Back to note**. On wider panes the user may pin a scratchbook alongside the note. Only explicit navigation moves focus. Escape restores the invoking control or reading anchor. All drag actions have keyboard equivalents. Announce completion once, keep progress quiet, respect reduced motion and use labels alongside color.

### Keeping work

**Insert block** copies a pinned version with a fresh block identity. **Replace block…** opens a guarded comparison against one existing block. Show the destination, source freshness, required companions, derived effects and any omitted data. A drag pins versions at pickup and checks the destination at drop. A click to confirm import is the human decision. Never ask for a second proposal approval for that same edit.

A result can comprise several blocks that must stay together. For example, a Folio report and its JSON belong together. Import the whole group from one checkpoint. An independent checklist may come from another run. A local change to one member keeps the other members pinned. Revalidate the group. If the user wants only an excerpt, offer **Copy as text** without promising a working formula. **Keep a copy** saves a local draft independently of the run.

If your source has changed, compare against the frozen input. Plain prose stays insertable with a notice. For linked or calculated results, rerun with the new inputs or keep a dated, inert snapshot. A stale calculation cannot silently replace current figures. Stopping a participant ends access. Discarding unneeded results never deletes inserted blocks or your local edits.

### Beyond prose

- **Build investigation.** A CLI tool and a diagnosis agent work from a shared build log. One publishes a compact failure table, the other a reproduction recipe. A developer takes one table and two edited steps. Live logs still use [telemetry](control.md). Checkpoints hold complete outputs.
- **Folio work queues.** A ready [assignment](folio/work.md) can prefill an instruction, suggested inputs and a named output. The writer reviews scope, sends it, chooses a result, then follows the existing ledger flow. Publishing never reserves a task, settles a row or grants access.
- **Independent review.** Send the same frozen evidence to two reviewers. Compare answers without letting either read the other. To request a synthesis, explicitly share selected answers in a new errand.

## First implementation

1. Extract the editor commit boundary and the isolated run state machine. Exercise them in process. Prove note edits, direct CLI compatibility and review use the same validation, disk checks and history rules.
2. Exercise three turns with one configured runner, then repeat with two participants and independent sessions. Add pinned editing, comparison, follow-up, import, stop and recovery. Include a CLI producer so the test needs no model provider.
3. Add coherent multi-block outputs and sandboxed, bounded Folio evaluation over approved inputs. Offer rich imports only after resolving dependencies and verifying the destination preview. Until then show source text and offer inert text copies.
4. Compare embedded and headless hosts on macOS and Ubuntu using the [release gates](errand-protocol.md#release-gates). Enable after-Quit work only for hosts that pass. A standalone service must start on demand and exit when idle. No login item or account required.

Defer remote hosts, multi-writer text replication, automatic task chains, model orchestration, background library writes, per-paragraph permission settings and a global undo stack. Revisit a server owning the library only if an actual workflow needs another live editor of the same notes.
