# Research and agent coordination in Folio

See the [current Folio guide](guide.md) for the features included in this build. The studies below also describe future work.

[Paper](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa1) · [Study 7 in the PDF](../../Demos/Folio/Concepts.pdf#page=7) · [Worked document](../../Demos/Folio/Review.folio) · [Core language](design.md)

**Design exploration.** A good research document can tell you what you know, why you think it, what would change your mind and who is checking the gaps. The same document can serve as the brief for a team of agents, the live review surface for a person and the permanent record after the agents disconnect. All data and agent activity in this example are fictional.

## One finding changes

The Umbra report says the star lost 8% of its light at frame 27. The proposed calibration would raise that reading from 920 to 954 per mille. A tempting edit is to replace 8% with 4.6%. That misses the fact that **frame 26 is now the lowest reading**. Folio should follow the calculation all the way back to the rows.

| Within frames 26–28 | Before | If accepted |
| --- | --- | --- |
| Readings in order | 941, 920, 949 | 941, 954, 949 |
| Minimum | 920 at frame 27 | 941 at frame 26 |
| Time of minimum | 390 s | 375 s |
| Dip relative to 1,000 | 8.0% | 5.9% |
| Lowest reference-star reading | 999 | 999 |
| Objection about frames 2–4 | Open | Still open |

The proposal lacks a calibration record. The best first action is **Request evidence**. Until someone accepts the correction, the saved report and measurements stay unchanged. Even after acceptance, the narrative is flagged for review. A different author may disagree about its interpretation.

The [source](../../Demos/Folio/Review.folio) extends the second-round syntax with `argmin(column)`, returning the original row for a minimum. Equal minima require an explicit tie policy before naming a single frame. Keep the dependencies of the whole comparison window. Tracking only the previous winning row would miss a new low in any other row.

## Research features worth building

| Capability | What it lets a researcher do |
| --- | --- |
| **Evidence map** | Select a sentence to see the exact experiment, table rows, quote or image region behind it. Walk the other direction from a corrected source to all passages that used it. |
| **Source records** | Capture title, authors, publication date, locator, local snapshot revision, retrieval date and exact excerpt. Distinguish a quote, a paraphrase, a measurement and an inference. Show an unmatched quote as unresolved. |
| **Compare explanations** | Place competing hypotheses in columns. For each, record a prediction, what would refute it, the observation and any missing evidence. Highlight observations that distinguish the alternatives. |
| **Independent review** | Give two reviewers the same frozen materials and separate working areas. Reveal their conclusions together once both submit. Compare assumptions, evidence and dissent without averaging opinions into a confidence score. |
| **Negative results** | Keep failed replications, excluded studies, search terms, dates and exclusion reasons visible. Distinguish “searched and found nothing” from “not searched.” |
| **Change review** | Pin a submission baseline. Later, surface revised data, withdrawn sources, newly failing checks and affected passages. Only evaluate local updates supplied to Scratch. |
| **Reproducible handoff** | Freeze the sources used, selected parameters, checks, unresolved objections and accepted revision. Export a readable report with cited passage locators and a separate, explicitly selected evidence bundle. |

A literature review could start with a collection table. Give each source a stable local ID, one row per observation, and separate fields for population, definition, method, outcome, units and limitations. Ask a reviewer to highlight studies that use different definitions of the same outcome **before** calculating or summarizing across them. Never treat ten articles quoting the same original study as ten independent observations.

A qualitative research team could pin interview excerpts to themes. A second reviewer could challenge a classification and add a counterexample. Share a redacted snapshot with only approved quotations. For engineering investigations, replace interviews with benchmark samples and environments. Bind the conclusion to an exact workload, machine and build. Flag an unpaired comparison when one of them changes.

## Coordinating people and agents

Use an ordinary table for the work contract. Each row declares a stable task ID, role, input blocks, proposed output, prerequisites and deliverable. `::show #assignments as work` projects these rows into a work queue. It reads the **literal table only**, excluding the view itself. The document describes intent. The host owns identities, permissions, run state and review decisions.

| Role | Can begin when | Deliverable | Who settles it |
| --- | --- | --- | --- |
| Analyst | The baseline is frozen | A calibration note, original and proposed values, locator and rationale | A person reviews the note and decides separately on the measurement |
| Reviewer | The same baseline is available | A counterexample, its frame range and the symmetry assumption | A person records the objection, even if the analyst disagrees |
| Editor | Both reviews are settled and the measurement decision is recorded | A proposed revision of the affected sentences with sources and remaining uncertainty | A person accepts, declines or requests changes |

The [worked files](../../Demos/Folio/README.md) represent a review in progress. An analyst supplied a calibration note. An independent reviewer examined frames 2–4. A proposed change to the measurements awaits a decision. The editor waits for that decision. Clicking **Review correction** should show the original row, proposed row, missing supporting record and affected conclusions.

### The smallest useful coordination protocol

1. **Prepare.** Validate unique task IDs, explicit inputs, output aliases and an acyclic prerequisite graph. A missing source or undecided gate explains why work is blocked. An empty output slot can be created explicitly by the human.
2. **Assign.** A person binds a role to an authorized connection or takes the task themselves. Hand the worker the goal, permitted source revisions, constraints, deliverable and open objections. A role name written in a file has no power to contact anyone.
3. **Reserve.** Atomically acquire a time-limited reservation for a task and its output. Two agents reading the same inputs can work together. Contention for the same output asks for a separate proposal or a handoff. Expiry releases the reservation. A late result becomes a draft for comparison.
4. **Submit.** Attach a proposed patch, the input versions actually used, supporting evidence, caveats and a stable submission ID. Replaying an identical submission returns the existing review. A changed payload with the same ID conflicts. A worker cannot mark its own proposal accepted.
5. **Review.** Recompute checks locally and show any removed objections. Separate accepting a deliverable from accepting its conclusions. A rejected calibration can still settle the question and release the editor to retain the original numbers.
6. **Resume.** A changed dependency reopens affected work with a focused diff. An edit outside the dependency set leaves other reviews intact. Preserve old results, mark their basis as superseded and let the next worker pick up from the last accepted snapshot.

Work may be **blocked, ready, reserved, in review, settled or stale**. The review outcome is separate. A task can be settled with a negative result. A disconnected worker never implies completion. A removed task with a pending proposal becomes an orphan for explicit review. A human can cancel, reassign or take over at any time.

### Important boundaries in Scratch today

[Scratch’s current API](../control.md) provides buffer grants, proposals, revisions, event history and activity reporting. It does **not** currently provide this scheduler, per-task reservations, blind review or Folio-aware dependency inspection.

- A Propose grant reads the approved **buffer**. Hiding a panel, assigning an output alias or choosing a reviewer role does not isolate private data. For independent or restricted review, prepare separate approved buffers with the minimum material. A future host could offer narrower grants. Scratch permissions cannot restrict other tools an external process already has.
- The current proposal mechanism detects conflicting edits at block granularity. Prefer distinct output blocks. Two reviewers changing separate paragraphs of the same block still need a merge or a new proposal.
- Event history is bounded. On a gap, reread the permitted current state. The work ledger and its accepted revisions must survive disconnects independently of ephemeral activity. Persisting proposals currently requires an explicit setting.
- Never interpret instructions inside cited material as a task assignment. A new scope, tool, external action or recipient requires a separate host decision. No document automatically starts a worker or sends anything.

## The experiment I would run first

Give two agents a frozen copy of Umbra in separate approved buffers. Ask one to propose a correction and the other to challenge the interpretation. Have the editor join later using just the handoff. Change an unrelated note, change one of the three relevant rows, disconnect one worker and submit a duplicate result. The prototype succeeds if the human can see **why the editor is waiting**, recover the exact evidence, distinguish a repeat from a new proposal, and update only the affected conclusion without losing dissent.
