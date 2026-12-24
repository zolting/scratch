# Workspaces

A workspace is what you have on screen: the open buffers, how their blocks are tiled, and a reference if you pinned one. Everything for arranging, pinning, saving and returning to one is in the **Workspace** menu. The layout button beside Find opens a shorter version of the same menu.

## Tiles and references

| | Tile | Reference |
| --- | --- | --- |
| Shows | One block from this buffer | Any buffer from your library |
| Editable | Yes | No. The header says **Read-only** |
| Add one | **New Tile Right**, **New Tile Below** | **Pin Reference Right**, **Pin Reference Below** |
| Best for | Working on several blocks at once | Reading one buffer while editing another |

A new tile splits the selected tile and adds an empty block. Press **⌃⇧⌘** and an arrow to split on any side. With **Workspace → Rex Layout Shortcuts** enabled, press **⌘D** to split right and **⇧⌘D** to split below. See [Tile navigation](TILE_NAVIGATION.md) for focus, movement and zoom.

## Work with a reference

1. Choose **Workspace → Pin Reference Right** or **Pin Reference Below**. The current buffer is pinned first.
2. Switch to another buffer. The reference stays beside it.

To pin a different buffer, use **Choose Reference…**.

| Action | What it does |
| --- | --- |
| **Edit Source** | Opens the reference's buffer at the block you were reading. **Window → Go Back** returns. |
| **Swap Reference and Editor** | Edits the reference and pins the buffer you were editing. |
| **Next Reference** | Moves through your other buffers. |
| **Change Reference Side** | Switches between right and below. |
| **Reset Reference Size** | Makes both sides equal. |
| **Close Reference** | Removes the pane. The buffer is unchanged. |

Drag the gap between the editor and the reference to resize them.

The reference stays current as its source changes, including changes made outside Scratch, and keeps your reading position. Updates can take about a second. Large sources wait for you: when the header says **Refresh to update**, choose **Refresh Reference**. This applies to files over 4 MB, and to the buffer you are editing once it passes 2 MB.

If the source is deleted, cannot be read or is replaced by a different buffer with the same name, the header says **Unavailable** and the pane explains why. It never shows another buffer in its place. If the source was moved outside Scratch, **Refresh Reference** finds it. To use the replacement, pick it with **Choose Reference…**.

## Save a workspace

Choose **Workspace → Save Workspace…** and name it. Saving under an existing name replaces that workspace.

| Saved | Not saved |
| --- | --- |
| Open buffers, their order and the active one | The text of your notes, which is always saved separately |
| Each buffer's tiles and proportions, or List view | Window size, sidebar and Focus Mode |
| The active block, selections and scroll positions | Zoom Tile |
| The reference, its side, size and reading position | Text selected inside the reference |

Later changes to the arrangement are not added automatically. Save again under the same name to keep them.

## Return to a workspace

| Action | What it does |
| --- | --- |
| **Open Workspace…** | Choose from saved workspaces. **Delete…** is here too. Deleting one never deletes notes. |
| **Reopen Last Workspace** | Returns to the workspace you last saved or opened. |
| **Next Workspace** | Moves through saved workspaces. |

Opening a workspace changes the arrangement, never the writing:

- You see the latest version of every note.
- Unsaved edits and undo history stay.
- Pinned tabs stay open. Other tabs outside the workspace close, and **Window → Reopen Closed Tab** brings them back. Scratch closes at most ten and leaves the rest open.
- Blocks added since you saved are still in the buffer.
- In a narrow window, tiles stack. Their saved proportions return when there is room.

Workspaces are stored with the library, so they are there after you quit and reopen Scratch.

## When something is missing

Scratch recognizes a buffer by its permanent ID, not just its name:

| What happened | What opens |
| --- | --- |
| The buffer was renamed or moved within the library | The buffer, under its new name |
| A different buffer now has the old name | The original if it is elsewhere in the library. Otherwise it is listed as missing, and the replacement is not opened in its place |
| The file no longer has an ID | The buffer if it still contains a saved block. Otherwise it is listed as missing |
| The workspace was saved without an ID for it | Whatever has that name |

If a buffer, block or reference is gone, Scratch lists what is missing before anything changes. Choose **Open Available Items** to continue or **Cancel** to stay where you are.

The saved workspace keeps the missing entries, so they return if the files do. Saving again under the same name replaces it with the tabs you have open, which drops buffers that are missing. **Show Missing Items…** shows the list again.

## Good to know

- Buffers with more than 32 blocks open in List view.
- In List view, only the active block's selection is saved.
- Tabs other than the active one take their saved position when you first open them. If you close one before that, its position is not used.
- **Window → Open Read-Only Window** is a separate snapshot. It does not update on its own.
- Layouts saved by earlier versions contain only a reference. They still open, and saving again under the same name makes them complete.

## Agents

Agents with full control can use the same workspaces through `layout.save`, `layout.restore`, `layout.cycle` and `layout.ls`. These never open a dialog.

- `layout.save` saves everything listed above. If the workspace file cannot be written, it returns an error and your saved workspaces stay as they were.
- `layout.restore` and `layout.cycle` return an error if nothing could be opened, or if the current buffer has a conflict that needs you. The view does not change.
- If only some items are available, they open. The reply has `complete: false` and lists the rest in `missing`.
- `warning` is set when a workspace opened but could not be remembered for the next launch.

## Files

Workspaces are in the `.workspace` file next to the library. If Scratch cannot read it, it copies it to `.workspace.damaged` before starting a new one. Saving a workspace also saves the current buffer and gives open buffers and blocks a permanent ID if they lack one. If a file cannot be written, its ID is left out of the workspace and it is found by name instead.
