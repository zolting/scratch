# Reading books in Scratch

**[Try the macOS reader pilot](pilot.md)** · Setup, controls, data handling, testing and release limitations

The following product and engineering specification describes the intended Mac and Linux experience.

Baseline `57167ee` on `dev`, Blood 0.0.30. The [current app guide](../blood-ui.md) describes what ships today. The decisions below are the proposed defaults for implementation. Measurements are targets.

**A reader should be able to finish a book here.** They can close the laptop mid-sentence, return days later at a different window size, check a footnote and keep reading. They never need a note, an account, a network connection or a model. When a line matters, it can become a margin note, a quotation in their writing or the start of a conversation.

| Start here | What it settles |
| --- | --- |
| [Getting around](navigation.md) | Every place, the ways in and out, Back, Escape and the keys |
| [Reader and writing](reader.md) | Opening, typography, navigation, selection, layout, controls and accessibility |
| [Ask about a book](questions.md) | Spoiler boundary, optional sharing controls, retrieval, citations, history and failure behavior |
| [Book assistant plan](assistant-plan.md) | Decisions and next steps for the redesign of Ask |
| [Implementation](engineering.md) | Integration points, formats, ownership, positions, persistence, workers and recovery |
| [Delivery and acceptance](delivery.md) | Ordered checkpoints, user stories, fixtures, usability trials, performance and release gates |
| [C0 results](foundations.md) | Measured container costs, selection and accessibility findings, and provider eligibility |

## The experience in one walk

1. Open *The Shape of a River*. The first spread is a chapter, with the book's illustration and caption. Let the controls recede. Change type size and read another page.
2. Check the note on “oxbows.” Close it. The same sentence is still under your eye.
3. Select “You can read it in the trees.” Type a thought in the margin, or quote it into *River walks*. The quote names its source. A click takes you back to the passage.
4. Ask what the willows reveal. Follow up about the orchard. Inspect the earlier passage with a sentence on either side, then dismiss it. Your place survives.
5. Ask who planted the willows. The evidence so far doesn't say. Save the question. Read on without prompts. In chapter five, open Saved and ask again. The answer can now identify the planter. Ownership of the farm remains unknown.

The river book is an illustrative fixture. Keep this sequence reproducible with original fixture text and a deterministic provider simulator. A live model is unnecessary for the walkthrough.

## Decisions that shape the release

| Decision | Why it matters |
| --- | --- |
| Ship an offline reader first. Enable reading with notes next. Gate book questions independently. | A provider outage or an unfinished feature cannot block reading. |
| Open a book in a dedicated reading surface with a way back to the originating note. | Books have their own order and location. Opening one should never manufacture hundreds of editable blocks. |
| Keep one reading layout. Reveal one companion at a time. | Notes, Ask, contents and search can yield to each other without closing the book or stacking columns. |
| Keep the book immutable and keep the reader's work separately. | Reflow, moving the file and taking notes never rewrite the EPUB. Quotations remain readable without it. |
| Separate the current view, the place to resume and the passages available to Ask. | Checking a distant citation must not move a bookmark, spoil the next chapter or lose a sentence. |
| Remember intent. Keep automation quiet. | No repeated scope choices, unsolicited answers, suggested prompts, badges, streaks or nudges. Each model request begins with Send or an explicit Ask again. |

## Release sequence

1. **Offline reader · C0–C3.** Prove the loader, text layout and accessibility. Deliver complete navigation and durable reading progress. A person should be able to finish a novel in airplane mode.
2. **Reading and writing · C4.** Deliver margin notes, a reading notebook and verified source links into ordinary notes. A researcher should be able to reconstruct where each quotation came from.
3. **Optional Ask · C5–C6.** Default to **Avoid spoilers** with no per-question prompt. Prove what leaves the device and what stays outside the conversation. A reader should be able to ask forty questions without once being interrupted while reading.

The [first pull request](delivery.md#first-pull-request) tests feasibility before UI work. The [user stories](delivery.md#user-stories-and-acceptance) define done. Advance only when the relevant gate passes.

## What to inspect in Paper

The screens show representative states. The linked specifications govern transitions, edge cases and the proposed launch scope. The two studies are complementary. Use Galley's reader and evidence preview with the reversible Book/Note view and narrow Nocturne sheet from Margins.

| Job | Paper |
| --- | --- |
| Read and navigate | [Chapter](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a27LK) · [Contents](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a28OK) · [Type](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a28UH) · [Find](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a293H) · [Quiet](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a298D) · [Footnote](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a299V) |
| Write from a passage | [Selection](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a27PF) · [Reference beside note](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a27TZ) · [Margins](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaW/a27PA) · [Book and Note trade places](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaW/a2823) |
| Ask and verify | [First question](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a29WO) · [Follow-up](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a285O) · [Evidence](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a28CO) · [Optional scope](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a29AM) · [Excerpts](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a2A2L) |
| Return later | [Questions](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a28IT) · [Unknown](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a29H6) · [Uninterrupted reading](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a29MT) · [Saved](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a29V3) · [Ask again](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaV/a29NA) |
| Read in a small window | [Night](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaW/a28UG) · [Question sheet](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaW/a291Y) |

### Refinements since the studies

- Search initially hides snippets from unread sections. Escape closes Find. Back restores the original reading position.
- Put the evidence preview inside the answer so it cannot cover the line that prompted the question.
- The reading notebook and its margins share annotations. Adding a citation to a regular note creates an independent copy.
- Say **Ask again from here** on a saved question. Being on page one of chapter five does not grant the rest of chapter five.
- A passage asked about keeps a pale mark, with its question beside it or a pin in a narrow window. Nothing else marks a question in quiet reading. Hide Ask entirely when disabled.

## Scope

Target reflowable, unprotected EPUB 2 and 3 books, starting with prose, narrative nonfiction and technical texts within the [tested format subset](engineering.md#format-contract). Publish that subset with the reader. A novel with no illustrations and a technical book with figures both have to work. An image-only textbook, a scripted exercise or a fixed-layout comic needs a different rendering strategy.

Defer EPUB authoring, bulk conversion to projects, publisher-perfect styling, OCR, read-aloud, cross-device sync, store accounts, recommendations, automatic study guides and general agent/MCP access to books. No feature here requires adopting any of them. The classic UI and legacy note format stay compatible.
