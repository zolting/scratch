# Folio work queues

A Folio page can turn a table of assignments into a work queue. The queue shows what is ready, what is waiting and why. Each step is an edit to the page's own text, so it saves, undoes and goes through review like any other edit.

## Write the assignments

```text
## Assignments
| id | role | reads | output | after | deliverable |
| --- | --- | --- | --- | --- | --- |
| measure | Analyst | @frames | @calibration | | Justify a correction. |
| challenge | Reviewer | @frames | @objection | | Test the prediction. |
| write | Editor | @frames, @calibration, @objection | @report | measure, challenge | Revise the report. |

::show #assignments as work
```

- All six columns are required, in any order. Extra columns are kept. Rows need outer pipes and one cell per column. Write a literal pipe as `\|`.
- `id` uses letters, digits, hyphens and underscores, up to 64 bytes. A page holds up to 128 assignments and one queue.
- `reads` lists blocks: `@frames`, a heading such as `@report#method`, or a filter such as `@frames[frame=26..28]`. A filter tracks the **whole block**, so a new row is never missed.
- `output` is one whole named block. Leave it empty for a decision that produces no block. Create a missing output block yourself.
- `after` lists assignments that must settle first.

If a person decides on the measurement separately, give that decision its own row and list it in `after`. The queue only waits for what the table names.

## Work through the queue

Choose **Start ledger** once. It adds an `Assignments ledger` table below the `::show` line. The assignments stay as written.

| State | Meaning | Steps offered |
| --- | --- | --- |
| Blocked | A source or output is missing, a prerequisite is unsettled, or another assignment holds the output | None |
| Ready | Everything it needs is present | Reserve task |
| Reserved | Someone recorded that they are working on it | Submit for review, Release task |
| In review | The output was recorded as submitted | Accept result, Decline result, Request changes, Withdraw submission |
| Settled | Accepted or declined. **Either outcome releases the next assignment.** | Reopen task |
| Stale | An input, the assignment, a prerequisite or the submitted output changed | Depends on the stage, listed below |
| Needs correction | The table or ledger row is invalid | None. Edit the source |

A stale reservation offers **Use current inputs**. A stale submission offers **Return to work**. A stale settlement offers **Confirm result** or **Reopen task**. Moving forward waits until the prerequisites are settled again. An empty output cannot be submitted.

Once a later assignment starts revising a block, the assignments before it stop treating changes to that block as stale. The later assignment answers for them.

If an assignment is removed, its ledger row stays and is shown as orphaned. A new assignment offers **Add to ledger**.

## Ledger columns

| Column | Contents |
| --- | --- |
| `task`, `state` | The assignment ID, then `open`, `reserved`, `review` or `settled` |
| `holder` | A label. Reserve task keeps one already written, otherwise it copies the role |
| `until` | Optional text. **Nothing checks the time.** Release an expired reservation yourself |
| `basis` | Fingerprints of the assignment, its inputs and its prerequisites' outcomes |
| `result` | Fingerprint of the submitted output, or `none` |
| `outcome` | `accepted` or `declined` once settled, or `changes requested` while reserved |
| `history` | Earlier outcomes and their result fingerprints |

Extra ledger columns are preserved.

## Agents

1. Call `folio.read` with the Folio block's ID. Each available step includes a `block.patch` with the line it expects.
2. Call `folio.try` with that step to see its effect without saving.
3. Send the same step to `proposal.new`. Include the output edit in a proposal too. A person reviews both.

Submit after the output edit has been accepted, because the result fingerprint covers the output as it is at that moment. A reservation is exclusive only once it is saved: two proposals to reserve can both be pending. If text edits leave two reservations on one output, neither can advance until one is released.

There is no submission ID in the ledger. The recorded result fingerprint shows whether the output is the same one.

## What the ledger does not do

- It does not identify anyone. Holder names, decisions and history are text that any editor of the page can change. Use Scratch's proposal records to see which connection proposed an edit.
- It does not grant or limit access, and it does not stop anyone accepting their own work. [Scratch's grants](../control.md) decide who can read and write.
- Fingerprints detect ordinary changes. They are not signatures, and someone can write matching ones by hand.
- It never starts an agent, sends a message or runs anything written in the page.
