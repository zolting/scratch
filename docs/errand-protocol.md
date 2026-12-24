# Errand protocol v1

**Proposed contract.** Read [Working alongside agents](agent-workspaces.md) for the interaction. Each [message](agent-turns.md) starts an isolated assignment with its own access checks. A participant can continue the same provider conversation across assignments. The [live review profile](live-collaboration.md) still handles agents with access to notes. Neither profile implies the other. V1 is local and single-user.

## Authority

| Operation | Editor acting for a person | Participant adapter | Run host |
| --- | --- | --- | --- |
| Freeze inputs, approve recipients and scope | Yes | No | Accept only an approved packet |
| Read originals, other runs and local drafts | Within the current library | No | No originals or drafts |
| Read assigned input and own output | Yes | Until closed | Check run and deadline on every request |
| Publish, finish or report failure | No | Own active run | Validate and serialize |
| Stop, discard, keep, compare, import | Yes | No | Persist stop or discard. No note access. |

One writer holds the [library lock](../src/ui/shell/bui_host.blood). The run store has its own exclusive lock, independent of the library lock. Use one run store per library. Choose embedded or standalone ownership before dispatch. Switch owners only when idle, after the previous owner releases the lock. Never transfer live runs or create a fallback store. A standalone host accepts owner operations on a separate private local socket. Check peer user and store identity, use an owner-only directory and restrict sockets and data to that user. The owner endpoint trusts the OS account. A run token confers no owner methods. A hostile program with the same filesystem privileges is outside this isolation model.

For ordinary text replies a trusted runner accepts the packet privately and publishes the final answer on behalf of the participant. The model needs no Scratch credential. For richer interactions an adapter negotiates `errands.v1` and its supported output types on a human-approved connection. Allocate one private capability per recipient and run. Deliver it to the adapter over that connection outside model-visible results. Keep it in memory and out of prompts, arguments, stored state and logs. Public IDs and labels never authorize lookup. No background access through an editor grant. No browser endpoint, remote listener or arbitrary method executor.

## Data model

Use opaque, randomly generated, non-recycled IDs. Only the editor knows which local block, document, library and version correspond to each packet input. Validate references before computing versions. Never expose original metadata, paths, hidden neighbors or the identities of the other recipients in a participant projection.

| Value | Required data |
| --- | --- |
| Errand | Editor-chosen ID, schema version, instruction, frozen inputs, ordered output groups and slots, recipient bindings, deadline, background choice, retention. Optional parent pointer visible only to the editor. |
| Input | Packet-local name, allowed kind and approved UTF-8 content. An excerpt contains only its selected bytes. The editor keeps the original guard, including the whole containing block for an excerpt. |
| Run | ID, errand ID, one recipient binding, state and vector of current group revisions. Each turn starts with empty group heads in the existing participant scratchbook. |
| Checkpoint | Run, group, next revision, every slot in declared order, input basis inherited from the errand and operation receipt. Immutable after commit. |
| Final manifest | Exact vector of head revisions of all declared groups in this run. Determines a completed answer. |
| Local draft | Fresh local ID, pinned base group and source basis, editable contents, local revision and recovery state. Never a live pointer into an expiring store. |
| Import | Fresh local ID per deliberate action, explicit destination, pinned groups and draft revisions, input versions, target guards, preview stamp and resulting change set. |

For a working Folio binding, expose the exact alias in the approval and use it as the packet name. If refused, offer a text excerpt only. A group encodes what must move together. Default to one group with one plain text slot. Templates may group a report and its data. Each group is self-contained apart from approved inputs. Use independent groups only when meaningful on their own. Reject cross-group references. Each committed publication pins a snapshot of the run’s group heads. Present one answer per turn, marked unfinished until the final manifest commits. A group revision belongs to its named group. Never present a mix of independently selected revisions as the original answer.

Record the entire input packet and previously disclosed inputs in this provider session as conservative dependencies of every group. Track earlier inputs locally without granting the new run access to older packets. If provenance has expired, disable live calculated imports and offer a fresh session or an inert copy. Verify any quoted evidence by packet input, UTF-8 byte offset, length and exact excerpt. Only the editor supplies original page labels. A verified quote alone cannot establish a numerical dependency. Keep original values for reproducibility. The app cannot verify semantic agreement between free-text statements.

### Example exchange

The following four JSON lines show the participant's view after delivery, two writes and a finish. Each write returns a receipt. The example omits transport credentials. Every published version contains a complete group, even if only one cell changed.

```jsonl
{"v":1,"run":"r_A","instruction":"Compare freight and list questions","inputs":[{"name":"quote","kind":"text","text":"Freight $104"}],"groups":[{"id":"cost","slots":[{"id":"data","kind":"json"},{"id":"report","kind":"markdown"}]},{"id":"questions","slots":[{"id":"list","kind":"text"}]}],"deadline":"2027-01-10T17:00:00Z","background":false}
{"v":1,"method":"publish","run":"r_A","request_id":1,"group":"cost","expected":0,"values":[{"id":"data","text":"[104]"},{"id":"report","text":"Freight is $104."}]}
{"v":1,"method":"publish","run":"r_A","request_id":2,"group":"questions","expected":0,"values":[{"id":"list","text":"Is insurance included?"}]}
{"v":1,"method":"finish","run":"r_A","request_id":3,"heads":{"cost":1,"questions":1}}
```

## Delivery and transitions

The editor stores a local dispatch record with an errand ID, approved bytes, recipients and input guards before calling `create`. Compare the canonical request on retries, including recipients and deadline. Atomically create the packet and all run records once. Identical requests return the same run IDs. Changed payloads return `request_mismatch`. Persist IDs through retention and reject requests after deadline even if the packet is gone. Keep discard tombstones through the original deadline. Never reconstruct a lost credential from an ID. If the adapter identity is lost, stop that run and request approval for another.

A [runner](agent-turns.md#delivery-and-failure-rules) claims its assigned run and sends one prompt to the bound provider session. Idempotent creation of a local run does not make the provider call safe to retry. Optional external adapters receive a targeted invitation or poll their own invitations. Invitations expose only the run ID and deadline. Repeated delivery identifies the same run. Claim with the assigned capability, then read the packet. No agent directory search, guessed targets or public queue. Supply a separate adapter connection to a standalone host before enabling continuation after Quit. Closing an MCP process also closes its ability to work.

| Current | Action | Result |
| --- | --- | --- |
| None | Human sends | `offered` per recipient. Show **Starting** for a runner or **Queued** for pickup. |
| Offered | Assigned adapter claims | `active`. A repeat claim by that adapter is harmless. |
| Active | Publish a complete group against its head | Append revision `expected + 1` and remain active. |
| Active | Finish with exact, nonzero heads | `finished` with immutable final manifest. |
| Offered or active | Participant declines or fails | `failed` with bounded plain reason. |
| Offered or active | Owner stops or ordinary editor quits | `revoked`. Keep already published work. |
| Offered or active | Deadline reached | `expired`. |
| Offered or active | Host restart or lost ordinary owner | `interrupted`. Preserve committed records. |

Terminal states have no outgoing transitions. Stop all is a list of per-run decisions with per-run results. A finish racing Stop has one winner. Track Scratch revocation and provider cancellation independently. Show **Stopping…** until confirmed or **Access ended · Agent stop unconfirmed** if the provider is unreachable. A disconnect alone proves neither revocation nor host failure. A participant reconnects only to the same live host with its in-memory credential. Drop presence immediately on known disconnect. For pickup only, after 15 seconds unclaimed show **Waiting for pickup** and **Copy instructions**. After 30 seconds without a pulse or publication on a connected active run show **Received** with its last update time. Show **Disconnected** only on transport loss. Claim means received. Only fresh activity earns a working indicator.

### Small client surface

Expose these typed operations in the CLI and MCP adapter under an errand namespace. Use [existing method validation](../src/agents/agent_engine.blood) where applicable. Discovery advertises supported kinds, limits and features. No authority comes from discovery.

| Participant method | Arguments beyond version and run | Response |
| --- | --- | --- |
| `claim` | None | State, deadline and supported limits |
| `read` | Packet, status or own group with exact revision, optional byte cursor | Bounded content or current authorized heads. Bind paging to immutable bytes. |
| `publish` | Request ID, group, expected revision, all slot values | Receipt with run, request ID, group and committed revision |
| `finish` | Request ID, exact heads | Receipt with final manifest |
| `fail` | Request ID and reason | Terminal receipt |
| `pulse` | Increasing sequence and optional short activity label | Expiring presence only |

The owner can `create`, `inspect`, `stop` and `discard`. Follow-up uses create with a new errand ID and the same participant binding. Import and comparison are editor-local. Change notifications only invalidate cached results. On reattach or a gap read the current manifest and fetch the required versions. Never replay notifications as actions.

### Ordering and retries

1. Authenticate the transport and run binding. Reject unknown methods, duplicate keys, unsupported versions and invalid shapes. Use exact UTF-8 strings, unambiguous typed fields and canonical key order for comparing request bodies.
2. Serialize mutations per run. `publish`, `finish` and `fail` share increasing positive request IDs. Send one at a time. Join identical concurrent retries. A committed ID with identical payload returns only the original receipt while its capability is valid. A different payload gives `request_mismatch`. A lower unknown ID gives `outcome_unknown`. Never execute either. Only commits consume IDs.
3. Allow a receipt-only retry after a normal finish or failure with the original in-memory capability, including on a new connection, until the earlier of deadline or host exit. Revocation, expiry and host loss invalidate even this access. Unknown or unauthorized resources return `unavailable` without metadata. No participant content reads after closure. Stopping an already finished run leaves its outcome intact and disables receipt retries.
4. Validate allowed kinds, group completeness, byte limits and expected group head before staging. Return `invalid_output`, `limit`, `revision_conflict` or `incomplete` without changes. A conflict requires a fresh read. Unverified disk failures return `outcome_unknown`. Resolve by the same ID, never a fresh duplicate.
5. Serialize control and publication at the same commit point. Check terminal state, expiry and, for ordinary runs, owner channel liveness there, after staging the upload. Process a pending owner disconnect before a queued publish. Once the record is installed, a later Stop cannot retroactively cancel it. A successful checkpoint and its receipt become one durable record. Publish state and notify only after persistence succeeds. Finalization uses the same rule. The host never calls the editor to commit a note.

**Initial bounds to test.** Up to four recipients, 32 inputs, eight groups, 16 total slots, 64 checkpoints per run, 4 MiB per frame and 16 MiB stored output per run. Limit stored packets and outputs to 128 MiB per library. Account for outstanding writes, reserve terminal record space and reject excess work without evicting active or kept material. Cap plain labels at 40 characters and failure reasons at 256. Support text and Markdown first. Negotiate JSON and Folio separately. Untrusted content cannot invoke a command or fetch a resource.

## Deadlines, persistence and recovery

- Default to **Until I quit** with a one-hour maximum. Allow an explicit earlier or later time up to 24 hours from approval. For the same conversation, prefill the unchanged deadline when ten or more minutes remain. If shorter, require the user to choose another time. A follow-up always has its own grant. **Continue after Quit** requires a visible fixed deadline, a standalone host and an independent adapter. Expire at the earlier of the wall deadline or the corresponding sleep-inclusive elapsed duration. Check before delivery, reads, commit and presence. Activity never renews access.
- Hiding or closing a pane changes nothing. Quit, update or switching libraries closes ordinary runs before detach. A crash closes ordinary grants on owner connection loss. A standalone host detects owner loss on its control channel. Background runs may continue from their packets until Stop or expiration. Reopening the library lists surviving runs and offers Stop. The host never opens library files to find new work.
- Run all storage I/O and evaluation off the UI thread even when embedded. Bound queued work and apply backpressure before accepting uploads. Use a private versioned store outside note search, export, indexing and normal sync. Use restricted regular files, no followed links, bounded decoding and immutable records. Write a complete record to a private temporary file, sync contents, atomically install and sync the containing directory before success. Reconstruct heads from the valid committed sequence. A partial temporary file has no effect. On a corrupt committed record or uncertain persistence, block further writes and offer recovery. Preserve unknown versions.
- Failure to contact the host never justifies starting a competing writer. Only after acquiring the exclusive store lock may a successor inspect terminal records and mark remaining runs interrupted. No automatic restart of agent work or persisted credentials. A disconnected editor can still use its already loaded copies. A version mismatch offers a read-only compatible view or a clear update requirement.
- Keep temporary results until 24 hours after the last run ends. Apply this default to temporary conversation history, outbox payloads and resume handles too. Preserve a minimal unresolved delivery marker to prevent automatic resends. Before expiry offer **Keep conversation** to retain the history, input guards and resume handles locally until discarded. Provider retention and resume availability are independent. Show the deletion time in Drafts. **Keep a copy** and the first edit promote the entire displayed group, approved frozen input bytes and versions, comparison base and source guards into private local draft storage. Protect in-use versions from collection until the view closes or a durable copy exists. Owner discard first stops active runs, then removes temporary data. Kept drafts, accepted changes and their undo remain. Clear expired records on the next store open if the host has exited.
- Stopping prevents further API access after the stop commits. Bytes already delivered cannot be recalled. Removing an original note cannot remove its shared copy from an external agent. Show outstanding shares when deleting a source and offer to stop them. Packet retention is separate from the opt-in [saved review store](../src/agents/agent_store.blood).

## From a published version to a note

1. **Pin.** At selection or drag start capture each group by `(run, group, revision)`, or a local draft ID and local revision. Fetch all bytes before editing. Show participant names, checkpoint status and input basis. A partial run may supply a complete group labeled **Unfinished**. New checkpoints never silently replace a pinned version.
2. **Resolve.** In the editor recheck the original inputs and destination by identity, access and version. A missing source or different basis disables live import of linked or calculated content. Standalone text and Markdown without live references remain insertable with **Inputs changed**. Replacement still checks the target and requires a fresh decision. Offer **Review inputs** or **Insert as snapshot** with a date and inert text, subject to continued access to the retained result. Never substitute a file at the same path. Show updated numbers only when a verified formula can be reevaluated locally on the two input sets. Otherwise show just the source diff. Excerpts have no implicit right to replace a whole block.
3. **Validate.** Group members can refer only to their own slots or explicit inputs. Restrict evaluation to approved bytes with bounded time and memory. Disable external sources, actions, embedded requests and automatic link loads. Reject ambiguous or unresolved references. A live import requires each external input to resolve to the exact approved block in the destination. On an alias collision offer a guarded replacement of a previously imported group or inert text. Never capture an existing alias by accident. For mixed groups show each author and basis. If calculated groups have different input bases or need cross-group links, allow only separate validated imports or inert snapshots.
4. **Stage.** Translate inserts into one document-guarded batch with new block IDs. Bind generated IDs to this import before commit. For replacement use an exact block guard for one eligible target or a document guard for a group. Preserve destination IDs and presentation state. Verify all members of a replaced group against their last imported versions. Missing provenance requires explicit new target selection and full review. Re-evaluate the staged destination and display source changes, effects and omissions using the [review rules](live-collaboration.md#one-path-for-every-edit).
5. **Decide.** Drain editor input. Refuse while composition or drag is unfinished. Check the pinned draft and destination stamp again, including placement and displayed consequences. A changed target opens Compare with **Keep mine**, **Insert below** and **Review replacement…**. The latter two start new guarded decisions. A changed draft refreshes the preview. Cancel stale clicks. No change of tab or caret may redirect an import. Never auto-apply an agent checkpoint.
6. **Commit.** Consume the import ID once on the editor thread. Reserve history space and apply the complete delta through [the commit path](../src/agents/agent_engine.blood). Preserve the [local undo stack](../src/editor/history.blood). Import is one normal edit. Undo never requests another agent action. A repeated UI event with the same ID cannot commit twice. Selecting Insert again later is a new user decision.
7. **Recover.** Write a local recovery marker before applying with the import ID, destination ID, planned IDs and before/after fingerprints. On failure to reserve or record it, abort. Track applied-in-memory separately from [saved](../src/library/storage.blood). Preserve the edited note and expose save errors. On restart an exact after-match supports showing **Already present**. Absence can also mean Undo. Mixed state requires Compare. Never automatically replay an import or infer authority from this marker. Record group provenance only after checking actual saved membership. Missing or stale provenance disables automatic target matching.

## Release gates

First run the [reference model](../tools/check-errands.py) from the repository root with `python3 tools/check-errands.py`. It tests selected orderings of the rules, not the app, filesystem durability or typing latency. Replay the following traces against embedded and standalone implementations on macOS and Ubuntu, over CLI and MCP where relevant.

| Exercise | Required observation |
| --- | --- |
| Send three replies, switch recipients mid-turn, reopen and send another. | One session per participant while resumable. Separate drafts. No cross-delivery. An unavailable session offers explicit recovery. |
| Lose the provider acknowledgement after writing a prompt. | Show uncertain delivery. Never auto-resend, advance the queue or guess a session. |
| Two participants share a label. Replay create and lose a reply. | One errand, distinct runs. No read, guess, events or authority across participants. No duplicate invitation side effects. |
| Publish half a group, publish twice, replay after finish, finish on stale heads. | Only complete groups become visible. One receipt per committed ID. No mismatched final vector. |
| Change quantity from 100 to 200 during work. Swap a referenced file. | No notification to agents. The writer sees changed inputs. No silent live import. |
| Type into v2 as v3 arrives, including a reversed selection and CJK composition. | Local draft starts at the painted version. No dropped character or focus shift. V3 remains comparable. |
| Mix a report and stale JSON, collide on an alias, discard the parent. | No implicit rebinding. Kept drafts and inserted groups still open. |
| Delay a packet past expiry, roll the clock back, suspend the host, press Stop, resume. | Earliest deadline wins. No false stop confirmation and no successful publication after closure. |
| Kill either process before and after each persistence boundary. Fill the disk. | No lost acknowledged checkpoint, fabricated finish, revived capability, automatic import retry or second writer. Unknown outcomes remain visible. |
| Replay 10,000 editor actions including 500 continuous characters, 20 undos and composition while two clients publish. Stall the disk worker for 2 seconds during a maximum-size upload. | Text, selection and undo match the baseline. No synchronous run-host call on the input path. Target p99 added input-to-paint under 1 ms and cold start overhead under 100 ms on the same machine. |
| Quit with one ordinary run and one allowed to continue. Relaunch. | Only the latter can publish during absence. A fresh app can inspect and stop it. Killing the host instead leaves both closed. |

Ship the embedded version independently. Keep the separate service experimental until it passes these gates and a real unattended job completes with the desktop process gone. If a platform lacks durable storage, safe local transport or a sleep-inclusive clock, leave background operation disabled there.
