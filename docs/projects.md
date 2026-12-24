# Scratch Projects

Use **Project → Show Projects** to see your work beside Scratchpad and Today. Existing libraries keep their files and settings. A project is a folder with its own tabs, selection, scroll position, reference pane and folder expansion. Named workspaces remain available separately.

## Try the Nightfall demo

Run this from the repository root on a Mac. It makes a fresh, writable copy of the sample library.

```sh
demo=$(mktemp -d "$TMPDIR/Scratch-Studio.XXXXXX")
ditto Demos/Projects "$demo"
open -n --env "SCRATCH_FILE=$demo/Studio.json" "$PWD/Scratch.app"
```

1. In **Print run**, move the slider. The total, break-even quantity and profit change together. The pinned printer quote remains the original estimate for 100 copies.
2. Click **Nightfall** in the toolbar and choose **Signal Lab**. Use **⌘P** to return to Nightfall. The three tabs and printer quote should be back.
3. Open **Brief** and follow a note link. Use **⌥Return** on a search result to pin a second source without leaving the current project.
4. In Quick Capture, press **⌘D** until you see another project's Inbox. Save with Return, then use **Undo** on the confirmation to remove the test capture.

## Start with the work you already have

- **New Project** starts with an editable Folio Brief. **Create Project From → Make Folder a Project** keeps existing notes in their original folder. Subfolders are fine. Project roots cannot overlap, including archived roots.
- **Create Project from Blocks** lets you choose blocks in a note. **Move** puts them into a new note. **Link** keeps the originals and adds references. If moving would break local named references, review the warning before continuing.
- **Undo Project Move** reverses the latest move. The library keeps records for up to 32 moves. Use **⌘Z** in the original note to undo its own most recent change. Scratch checks the destination before bringing blocks back and recovers interrupted moves on launch. If the destination changed, review the prompt. A completed reversal clears the destination note’s local undo history. To repeat a reversed move, use **Create Project from Blocks** again.
- **Open Scratchpad** returns to loose work. The Inbox is created on demand. **Capture → Undo Last Capture** applies to the latest background capture this session, as long as its block can be safely removed.

## Navigate a large library

**⌃0** opens and focuses the sidebar. Use the arrows and Return to navigate. Escape returns to the editor. **⌘P** searches note names and full paths. An exact note name beats a longer prefix, and a tie favors the open project. Type a folder name with the note to disambiguate. Narrow windows keep the active tab visible. **More tabs** opens the rest.

**⌘↑** and **⌘↓** jump to the start and end of the focused block. **⌃⌘↑** and **⌃⌘↓** move between list blocks or focus a tile above or below.

Choose **Workspace → Focus Reference** to move the keyboard into the pinned pane. Tab and Shift-Tab step through rendered note links. Return opens the target and Option-Return pins it beside the editor. **Swap Reference and Editor** switches to the target’s owning project and pins the previous note there. Use **Back** to return.

## Link, resume and review

Use `[[Print run]]`, `[[Nightfall/Print run|Budget]]` or `[[Print run#cost]]` to jump to a note or named block. Click in preview or ⌘-click in source. Hold Option to pin the target note. Names resolve in the current folder, then the project root, then the library. Give a full path for ambiguous names. These links are text and may need editing after a rename.

**Pin Block to Brief** tracks the source by identity. The read-only excerpt refreshes when you reopen the Brief or refresh through **References**. Use **Open Excerpt Source** to edit the original. When a pinned source is missing, choose **References → Find in Library** to look for moved blocks. Opening the Brief checks its known sources only. **Manage Project → Reconnect Missing Notes** scans for unique IDs from missing tabs in the current layout. A new document with the same filename does not inherit an old ID.

**Activity** shows changed notes and pending proposals. Scratch checks notes in small batches while the app is idle, so you can start typing as soon as a project opens. It finishes recording pending visits when you quit. The visit log stores fingerprints without copying note bodies. Earlier text is available only when a retained version matches the previous visit. Notes with more than 8,192 blocks can show “Edited” without a block breakdown. Review checks the source again before applying an edit.

Under **Project → Manage Project**, **Archive Project** hides the project while keeping its folder and layout. Open **Archived Projects** to bring it back. **Remove Project Status** leaves the folder and notes in the library. Both revoke the project's agent grants. Restoring it requires a fresh grant. Moving a note outside a project ends the project’s existing agent grants. Scratch warns you before moving a note with active grants or pending proposals. Notes newly sent to Trash follow the project if you rename it before restoring them. Older Trash records and notes whose project status was removed use their original paths. See [Agent control](control.md) for named edit permissions and how to grant new arrivals access.

Keep the library files together when backing up. The versioned `.projects` file holds the project list and layouts, `.visits` holds change baselines and `.gather` records move recovery. Scratch refuses to overwrite unreadable or externally changed project metadata.

## Repair a project

- If you renamed a folder in Finder, choose **Project → Manage Project → Locate Folder…** or right-click the project and choose **Locate Folder…**. Scratch looks inside the current library for folders with matching note IDs. Confirm the folder to reconnect it in place. If there are no known IDs, check the folder yourself.
- If another file takes the Brief’s name, Scratch will resume a different known note when possible. Otherwise, keep the project closed while you restore the original, or explicitly choose a new Brief.
- Rewriting the project list with identical contents does not interrupt navigation. When two copies differ, use the Project menu to choose the in-memory layout or reload from disk. Scratch saves the other version beside the library before applying your choice.

## Design appendix

[Studio screens in Paper](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa3) · [Original exploration](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa2)

The following scenarios describe the design target. The mockups use illustrative review data and audio. The editable demo above has no fabricated activity history.

**A project remembers what you were working on and why.** Keep the first keystroke as easy as it is today. Test the design by returning after three weeks, switching tasks mid-thought and starting a project from notes that already exist.

## Vocabulary

| In the interface | What it means |
| --- | --- |
| Library | The existing local collection of notes, projects and settings. Switching libraries remains explicit. |
| Scratchpad | The permanent home for loose blocks. Always reachable, never automatically emptied. |
| Project | A folder the user has chosen to give a stable identity, a remembered layout and an optional brief. Any existing folder can become one in place. |
| Note | A buffer containing one or more blocks. Keep “buffer” as a search synonym and in the existing CLI and MCP API. |
| Brief | An optional, editable Folio note with pinned passages, values, tasks or decisions. Opening a project resumes work. The brief opens when chosen, or as a starting point for a newly created project. |
| Inbox | A regular note created only on first capture to a project. It can be processed a block at a time. |
| Reference | A link to an original note or block. The owning project remains visible. |
| Layout | An intentionally saved arrangement, backed by the existing workspace model. Automatic resume never overwrites named layouts. |

## Walkthrough

1. **Return and review, screens 1–3.** Nightfall reopens with the cursor beside the unfinished spine check. The reference stays pinned. Review shows the quote, its source page, the old and new rate, and the impact on two derived values. Applying the change edits only the source. Scratch recalculates the total and rounds up the number of copies needed to break even. Undo reverses the source edit.
2. **Switch, screens 4–5.** ⌘P searches projects, notes and blocks. Exact project names rank first. Within a project, prefer local results for equal matches. Tab cycles scopes. Return resumes the project or opens the note in its home. Open alongside pins a reference without replacing the current layout. Back goes to the previous place, including the selected block.
3. **Capture, screens 6–7.** Quick Capture opens immediately. Scratchpad remains the fallback. ⌘D cycles visible destinations. Display the destination before saving. Saving to another inbox leaves the current project untouched and offers Undo. Never reroute a draft because a window lost focus or a project was renamed.
4. **Organize, screens 8–9.** Select two unrelated-to-the-rest blocks in Scratchpad and choose Create project. Offer Move and Link with a plain-language consequence. Move keeps the selected order, block identities and attachments together. Link keeps the source exactly where it is. The original scratch note remains available. The first brief can show live excerpts from the new note. The tide illustration is sample content.

## Rules for long-lived work

- One original per note. Physical organization stays compatible with folders. A project can contain subfolders. Start with a single project boundary per path to keep ownership unambiguous. Links can cross projects. A linked note is read-only until explicitly opened in its home.
- Add projects incrementally. On upgrade, no files move. Keep unassigned notes, Favorites and old saved workspaces accessible from the library. Offer to promote a folder from its context menu. A workspace spanning several folders can remain global.
- Store project identity and resume metadata in a separate, versioned library sidecar. Bind notes and blocks by stable ID. Update folder mappings on rename. If a path is reused with a different ID, show a missing item and offer relinking. Never silently reattach. Cross-note references need new ID-based resolution and cycle handling. Existing local aliases retain their meaning.
- Record tab order, active note, split proportions, selection, scroll anchors, pinned reference and outline state. Save changes incrementally on idle and flush on switch. Restore the visible note first, then lazy-load the rest. If saving fails, keep unsaved work visible. Never open every project to paint the sidebar.
- After a long absence or a pending review, show a dismissible change strip. Count actual changes since the last visit and keep pending proposals separate. A local index can store revision fingerprints and timestamps. Only show before/after text if a baseline exists. No invented history or implicit transcription. Preserve the user's version-retention choices.
- A project grant should be explicit and revocable. Default to read or propose. Editing requires named targets. References never confer access to another project. Invalidate access on removal or archive. New arrivals require an explicit grant expansion. Recheck target IDs, permissions and source revision when applying a proposal. If stale, refresh the preview before applying.
- Archive hides a project from active navigation and pauses its grants. Keep files, references and saved layouts. Search finds archived projects through a visible scope. Restore without reviving old grants. Removing project status leaves an ordinary folder. Deletion remains separate.
- Promotion needs an atomic move across two documents, including undo and recovery. If moving breaks formulas or links, show the affected references and offer Link instead. If the destination changed after the move, offer a reviewed reversal rather than overwriting later edits.

## Original validation plan

1. Project identity, folder promotion, automatic resume, ⌘P, capture routing and archive. Keep all existing workspace shortcuts working. Measure warm switch latency and ensure switching never scans closed notes synchronously.
2. Move or link selected blocks, then live Folio briefs and cross-project references. Test rename, missing sources, conflicts and interrupted moves.
3. Persistent activity, permissions and proposal previews. Test revocation, stale proposals, disabled history and indirect references.

**Decision test** — Give someone a project they last used three weeks ago. Can they resume the correct block within ten seconds, explain what changed from a source, and capture a thought for another project without losing their place?

The Paper boards and HTML walkthrough simulate selected paths. They do not modify any Scratch library. Search, audio, agent events and calculations are illustrative.
