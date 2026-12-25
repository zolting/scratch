# Scratch on Blood UI

Open Scratch.app or run `./scratch`. Both start the same Blood UI window. Press **⌘ Return** for a new block, **⌘ L** to choose its language and **⌘ E** to switch between source and preview. **⇧ ⌘ P** lists commands.

## Try a project

Open a disposable copy of the Nightfall print studio. Your normal notes, settings and agent permissions stay separate.

```sh
demo=$(mktemp -d)
ditto Demos/Projects "$demo"
SCRATCH_FILE="$demo/Studio.json" ./scratch
```

- Press **⌘ P** to switch projects or notes. Open the project selector beside the window buttons to manage projects.
- Press **⌘ B** to hide the sidebar. Drag its edge to resize it, or double-click to reset the width. Drag a tab to move it, or [out of its window](#windows-and-tabs-on-mac) on a Mac. Control-click it for the tab menu. **⇧ ⌘ T** reopens the last closed tab.
- Use the block menu to split the workspace. Drag the space between tiles to resize them. Turn on Rex layout shortcuts under **⌘ , → Shortcuts** for **⌘ D** to split right, **⇧ ⌘ D** to split below and **⇧ ⌘ Return** to zoom the active tile.
- Press **⌃ Return** to split the text at the selection. Press Backspace at the start of a text block to join it to the previous text block. **⌥ ↑ / ↓** moves lines, and adding Shift copies them.
- With Rex shortcuts off, **⌘ D** selects a word and then its next occurrence. **⇧ ⌘ L** selects matching text in the block. Type to replace the selections together. Escape leaves one caret.
- **⌘ F** searches the current note. **⇧ ⌘ F** searches across notes. A result opens the matching block in source mode and selects the text.
- **⇧ ⌘ R** opens References. Keep a reference next to the editor in a window at least 900 points wide.
- **⇧ ⌘ J** opens the data inspector. **⌘ K** opens tools and transformations. **⇧ ⌘ B** draws on an image block or starts a drawing. **⇧ ⌘ A** opens Agents on macOS.
- **⌥ ⌘ A** on Mac or **Ctrl+Alt+A** on Linux toggles [Chat](agent-turns.md#chat-alongside-a-note). Choose **Suggest edit in Chat** from a text block’s menu to request a rewrite. Click the mark on that block to compare versions.
- **⌘ O** imports text or a Heynote document. **⇧ ⌘ I** inserts an image. **⇧ ⌥ ⌘ E** exports Heynote text.

## Windows and tabs on Mac

Every window has its own tabs, cursor and layout. All of them share one library, its settings and one Chat.

- **⇧ ⌘ N** opens a window on a new untitled note. **⌘ T** opens an untitled note in a tab. Notes you leave empty are removed again.
- Drag a tab out of the strip to give it a window. A small preview follows the pointer. Drag it over the strip of another window to place it there. This also works for the only tab of a window, which then closes. Press Escape before you let go to cancel.
- **Move Tab to New Window**, **Move Tab to Window** and **Merge All Windows** do the same from the **Window** menu. Control-click a tab for the first two.
- Unsaved text, undo and the cursor move along with a tab. A tab stays where it is if its note can't be moved safely.
- A note is open in one window at a time. Opening it again brings that window and tab to the front.
- **⌘ `** goes to the next window, and **⇧ ⌘ [** and **⇧ ⌘ ]** to the tab beside this one.
- **⇧ ⌘ W** or the red button closes a window. **⇧ ⌘ T** reopens a tab. **Window → Reopen Last Window** restores the group, skipping notes already open elsewhere. The last window only hides, and a click on the Dock icon shows it again. **⌘ Q** quits after every window has saved its notes.

Windows return where they were the next time you open Scratch. There can be up to 12.

The menu bar follows the window with keyboard focus. When an About panel or a system dialog has the keyboard, note commands are unavailable. Commands that don't apply there are dimmed, and shortcuts you changed under **⌘ , → Shortcuts** appear beside their commands.

## Arrange blocks

Hover a block header to bring its controls into focus. Pause over an icon to see its name. In narrow blocks, open **…** for the actions that don’t fit.

- **Split right** or **Split below** adds an empty block and puts the cursor there. Drag a divider to resize the two sides. Double-click it to balance them.
- **View block in full** fills the workspace with one block. Click the inward arrows or press **Escape** to return to the same layout. This works in stacked notes too.
- **Float block** lifts a tile above its neighbors. Drag its header to move it, or its right or bottom edge to resize it. Press **Escape** during a drag to cancel. Click the overlapping rectangles again to dock it. If you expand a floating block, the first **Escape** returns it to its floating position and the second docks it.

You can float one tile at a time. Floating and full view are temporary. Both use the original block, so your edits stay in the note. Choose **Stack blocks** from **…** to return to a single column.

## Liquid Glass on Mac

Offscreen previews of the Nightfall demo show the [light workspace](images/blood-ui-light.png), [dark workspace](images/blood-ui-dark.png) and [command palette](images/blood-ui-palette.png). The native desktop backdrop and window buttons appear only in a live Mac window.

Open **Settings → Appearance → Liquid Glass**. On supported Macs it starts on. Try **⇧ ⌘ P** over a colorful document, then press Escape or click outside the palette to dismiss it. **⌘ P**, **⌘ L**, Find, the project switcher, Quick Capture and the new and rename dialogs also float over the workspace.

Blood UI hosts one native macOS glass backdrop behind the toolbar and sidebar. The active tab, menus and floating palettes use Blood UI's Metal glass rendering. Palettes and menus blur the content behind them. Blood UI still handles text, focus, keyboard input and hit testing.

The editor starts opaque. Toolbar and sidebar transparency can be adjusted independently, including setting either to zero. macOS **Reduce Transparency** makes the surfaces solid. Other hosts without the macOS glass capability keep the standard Blood UI appearance.

## Compatibility

Both interfaces use the same library and its exclusive file lock. Quit one before opening the other. The classic interface is available with `./scratch --classic`. Use it for features still tied to the native editor, including rectangular and cross-block selections, per-language fonts, spelling, annotation of pictures embedded in text, and direct manipulation of diagram nodes. The HTTP request pad and local model panels also remain in classic. The two interfaces have different command menus. The keyboard reference in the main README covers classic.

In Markdown preview, drag to select rendered text, double-click a word or triple-click a paragraph. Shift-click extends the selection. **⌘ A** selects the preview, **⌘ C** copies plain text and **Esc** clears the selection. Tables copy as tab-separated text.\n\nMarkdown shows local and embedded pictures in place while editing and reading. Click an image or move the caret into its line to edit the Markdown link. Pasting an image into Markdown inserts a local link at the selection. Remote pictures remain links and are never downloaded automatically. The default editor uses the reader’s heading and prose fonts outside fenced code. A custom editor font still takes precedence. Other source blocks show attachments below the text.

The reference column shows a read-only excerpt and has a Copy action. Its rendering is simpler than a full block. Some Folio typography, rotation and shadow effects differ. Search shows up to 1,000 results with the total match count. Agent operations that depend on unavailable views return an error.

## Implementation and verification

The package pins `ui` and `ui.desktop` in package.lock. The app is written in Blood. Blood UI supplies the macOS window, Metal renderer, input routing, accessibility tree and shared document fields. Blood calls system frameworks for desktop integration, pasteboards, image decoding, drawing and other OS services.

On macOS, [`bui_windows.blood`](../src/ui/windows/bui_windows.blood) keeps one `Bui` for each window. What belongs to the whole app, such as settings, the note list, projects and agents, is in a `BShare` that moves to the window about to act. Other windows save their notes first. Every note has one owner, and opening, agents and captures check for it. One event loop serves all windows. It waits on one of them and polls the rest. Tabs move in memory as a `BTabLoad`, whether the move comes from a menu or [a drag](../src/ui/windows/bui_windows_drag.blood). Open windows are listed in `.windows` beside the library. The menu bar and the drag preview are in [`windows.m`](../src/macos/windows.m).

The root scene in [`bui_shell.blood`](../src/ui/shell/bui_shell.blood) declares views. [`bui_host.blood`](../src/ui/shell/bui_host.blood) drains actions between events, synchronizes document changes, then presents a frame. A pending focus change settles before the next key in the same event batch. Failed writes and disk conflicts stay visible. Ordinary saves stay silent.

During a macOS resize drag, [`bui_resize.blood`](../src/ui/shell/bui_resize.blood) uses Blood UI’s `poll_live` callback to rebuild and present the scene at each new size. This lets tiles, Folio and panel layouts respond inside the macOS tracking loop. The outer loop handles file operations and refreshes image assets once the drag settles. A wide sidebar temporarily narrows to leave room for the editor and returns to its preferred width when space permits.

```sh
blood check
blood test
blood build --release -o scratch
./scratch --ui-stress
SCRATCH_FILE="$demo/Studio.json" ./scratch --blood-ui --snapshot "$demo/preview.png"
```

The snapshot command needs a fresh PNG filename. It renders offscreen without registering shortcuts or listening for agent connections. It cannot show the macOS title bar controls. Check those in a real window with the sidebar open and closed. The UI stress command posts resize events through the same live callback in a headless window with 5,003 note names. It measures initial layout and 30 warm resize samples for short notes, 200 blocks and an 8,000-line block. Times include event handling, scene work and submission, and exclude physical display latency. The tab drag samples cover moves within a strip, over the desktop and over another window. They leave out the native preview window.

On macOS, drag the empty space after **+** quickly up and down, then stop with the mouse button held. The same point on the header should stay under the pointer without bouncing. Release and immediately drag a tab across two neighbors, dropping it slightly below the strip. The tabs should reorder while the window stays put. Double-click the empty space to check the system title bar action. Drag a tab onto the desktop, back into the first window, and into a window partly covered by another. Try **Window → Fill** as well. Use a physical pointer for the movement check, since events sent directly to the app can miss WindowServer dragging.
