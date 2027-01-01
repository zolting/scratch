# Tile navigation

## Build a layout from the keyboard

Turn on **Workspace → Rex Layout Shortcuts** or **Settings → Keyboard → Rex layout shortcuts**. From one block, press **⌘D** and then **⇧⌘D**. In a wide window the original stays on the left, with two new editors stacked on the right. Focus follows each new block so you can start typing or split again immediately. Choose **Workspace → Save Workspace…** to keep this arrangement.

| In a block editor | Rex shortcuts |
|---|---|
| Split right or below | ⌘D or ⇧⌘D |
| Split in any direction | ⇧⌘ plus an arrow |
| Split right or below based on the available space | ⌘Return |
| Focus a neighbor, wrapping at the edge | ⌥⌘ plus an arrow |
| Swap the active tile with a neighbor, keeping focus | ⌥⇧⌘ plus an arrow |
| Previous or next tile in layout order | ⌘[ or ⌘] |
| Zoom or restore | ⇧⌘Return, or Esc to restore |

The switch is off by default and saved per library. Turning it on assigns ⌘D, ⇧⌘D and ⌘Return to splits, replacing Select Next Occurrence, Delete Block and Insert Below. ⇧⌘ arrows create tiles even in List view. Focus, swap, cycling and zoom take over only while tiled, including the keys for adding cursors, moving blocks and appending at the end. You can still choose Select Next Occurrence, Delete Block and Insert Below from the menus or palette. Turn off the switch to restore all standard bindings. Custom shortcuts take priority.

Undo removes a newly created tile and restores the prior arrangement, even when you started in List view. Redo recreates the split. If you have rearranged the layout since the split, Scratch keeps the newer arrangement where possible. Swapping moves tiles on screen only. The block order in the note stays the same.

## Standard shortcuts

These continue to work with Rex shortcuts enabled. **⌃⇧⌘** plus any arrow splits in that direction.

| Tag | Command | Shortcut |
|---|---|---|
| 1250 | Focus Tile Left | ⌃⌘← |
| 1251 | Focus Tile Right | ⌃⌘→ |
| 1252 | Focus Tile Above | ⌃⌘↑ |
| 1253 | Focus Tile Below | ⌃⌘↓ |
| 1254 | Zoom Tile, or restore the layout | ⌃⌘M, and Esc to restore |
| 1255 | Toggle List and Tiles | ⌃⌘Y |
| 1126 | New Tile Right | ⌃⌘R |
| 1127 | New Tile Below | ⌃⌘B |
| 1260 | New Tile Left | ⌃⇧⌘← |
| 1261 | New Tile Above | ⌃⇧⌘↑ |
| 1262 | New Tile Best Fit | ⌃⌘ and backslash |
| 1263–1264 | Previous Tile, Next Tile | Workspace menu |
| 1265–1268 | Move Tile Left, Right, Up, Down | Workspace → Move Tile |
| 1269 | Rex Layout Shortcuts | Workspace menu |

## Zoom

Zoom shows the active tile alone. The other tiles are hidden, with their editors, selections and scroll positions left in place. Edits in the zoomed tile are ordinary edits: they save, undo and sync as usual.

Restoring puts back the splits and every scroll position, including the zoomed tile's position before the zoom. The caret stays where you last put it. If the text is now too short for the old position, the tile scrolls as far as it can. If the window changed size, the saved proportions are fitted to the new size.

The line at the top stays in place as text rewraps. A very long tile is laid out in slices, so its position follows that line until the exact layout is ready. Scrolling during that time takes over.

A folded tile opens for the zoom and folds again afterwards. Folding or unfolding it while zoomed replaces that.

Zoom is never saved. These also end it:

- Splitting, resizing, swapping, rotating, or switching to List
- Adding, deleting, merging or moving a block, including through undo or an agent
- Switching buffers. The tab keeps the positions from before the zoom
- Anything that moves focus to a hidden tile, such as Find Next, Go to Block or a direction

A rejected layout command leaves the zoom alone, and so does an agent's text edit in a hidden tile. An arrow key at the end of the zoomed text stays in that tile. Backspace at its start still merges with the previous block, which ends the zoom.

## Direction

A direction considers tiles that lie wholly on that side. The nearest wins, then the one sharing the longer edge, then the earlier one in the layout. The comparison uses the boxes on screen. When a narrow window stacks columns, Above and Below move between them, and Left and Right have nowhere to go.

Moving focus does not change a selection or scroll a tile's text. The board scrolls if the target is out of view. Moving to a folded tile unfolds it, as other block navigation does.

## Keys that keep their meaning

- While an input method is composing text, tile commands wait for the composition to finish.
- Esc closes extra cursors and selections, then Find, then Focus Mode, then the zoom.
- Custom shortcuts win over these keys, including a custom rule for Esc. The Emacs preset's Esc rule gives way to a zoom.
- In List view, ⌃⌘↑ and ⌃⌘↓ still move between blocks and ⌃⌘← and ⌃⌘→ go to the text view.
- Holding down a split, zoom or toggle shortcut runs it once.

When the editor has focus, a custom rule for Esc runs before Find or Focus Mode can use the key. When a Find or Replace field has focus, Esc closes the bar and returns you to the editor.

## Custom shortcuts

Open **Settings → Shortcuts → Inside Scratch** and choose **Custom**. On Linux, choose **Custom** under **Shortcuts**. Use **Add shortcut** to search by command name or **Edit as text** to enter one rule per line.

| Name | Command |
|---|---|
| `focusTileLeft`, `focusTileRight`, `focusTileAbove`, `focusTileBelow` | Focus in that direction |
| `zoomTile` | Zoom Tile, or restore the layout |
| `toggleTiles` | Toggle List and Tiles |
| `splitTileLeft`, `splitTileRight`, `splitTileAbove`, `splitTileBelow` | Split in that direction |
| `splitTileAuto` | New Tile Best Fit |
| `previousTile`, `nextTile` | Cycle in layout order |
| `moveTileLeft`, `moveTileRight`, `moveTileUp`, `moveTileDown` | Swap with a neighbor |

```text
# Move between tiles with ⌃⌥ H J K L
ctrl+opt+h=focusTileLeft
ctrl+opt+j=focusTileBelow
ctrl+opt+k=focusTileAbove
ctrl+opt+l=focusTileRight

# Move zoom to ⌥⌘Return and free ⌃⌘M
cmd+opt+enter=zoomTile
cmd+ctrl+m=nothing
```

A rule adds a key. The default keeps working until you map it to `nothing` or to another command. On macOS, the menu bar reflects custom Command shortcuts.

Custom rules apply to the editor in both List and Tiles. In List view, a direction or zoom rule reports that there are no tiles, so avoid keys you use for text. Holding a remapped split, zoom or toggle key runs it once. Holding a direction keeps moving.

In **Edit as text**, `escape=zoomTile` makes Esc zoom as well as restore, ahead of Find and Focus Mode. `escape=nothing` disables Esc in the editor, including for zoom, so keep another key for `zoomTile`.

## Cards

In a tiled layout, the two row arrows are replaced by **Tile actions** (split, rotate and balance) and **Zoom tile**. List view keeps the arrows. With Rex shortcuts off, ⌥⇧⌘↑ and ⌥⇧⌘↓ still swap a tile with its neighbor in block order. Drag a language icon onto any edge of a tile to split it, or onto its center to swap.

Text fades at the top or bottom of a tile only while there is more to scroll to. The fade is a mask on the scroll view, so it takes no clicks. Gaps have no handles. A movable gap still shows an open hand.

## Code

[`tile_navigation.blood`](../src/workspace/tiles/tile_navigation.blood) holds the zoom state, geometry, keys and card controls. `Tiling.zoom` lives in memory only, and `tile_prepare` clears it on every rebuild. `tile_capture` reports positions from before a zoom, so tabs and saved workspaces can call it at any time. Rex key mapping, best fit and drag targets live in [`tile_shortcuts.blood`](../src/workspace/tiles/tile_shortcuts.blood). Tests are in [`tile_navigation_tests.blood`](../src/workspace/tiles/tile_navigation_tests.blood) and [`tile_shortcuts_tests.blood`](../src/workspace/tiles/tile_shortcuts_tests.blood).
