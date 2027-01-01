# Scratch

[<img src="docs/images/icon.png" alt="Scratch app icon, Slipstream in Junction Day" width="112" height="112" align="right">](packaging/icons/)

A local, keyboard-first scratchpad for Apple Silicon Macs, with [experimental Linux support](#linux-preview), inspired by [Heynote](https://github.com/heyman/heynote). The application, tests and icon generator are written in [Blood](https://github.com/anomalyco/blood). The default window uses [Blood UI](https://github.com/anomalyco/blood/tree/HEAD/pkg/ui) with Metal on macOS and Vulkan on Linux. Blood bindings handle macOS services.

**[Blood UI guide](docs/blood-ui.md)** · Start here for the current shortcuts, demo library, stress test and migration status.

[Documentation](docs/README.md) · [Source map](src/README.md) · [Demo projects](Demos/README.md) · [Build and verify](#build-and-verify)

![Nightfall in Blood UI with the project sidebar, interactive Folio print estimate and a printer quote beside it](docs/images/blood-ui.png)

## Run from source

On an Apple Silicon Mac with macOS 15 or later, install [Blood 0.0.30](https://github.com/anomalyco/blood/releases/tag/v0.0.30) and the Xcode Command Line Tools with Apple Clang 17 or newer. If you already use Blood, run `blood toolchain install 0.0.30`. Scratch and the icon generator select that version through their package manifests.

With `blood` on your PATH, run

```sh
git clone https://github.com/zolting/scratch.git
cd scratch
blood pkg fetch
blood check
blood build --release -o scratch
./scratch
```

To explore a project without touching your notes, follow the [Nightfall demo](docs/blood-ui.md#try-a-project). For a double-clickable macOS app, see [Build and verify](#build-and-verify).

## Linux preview

Download an [AppImage for Intel/AMD or ARM64](https://github.com/zolting/scratch/releases) and follow the [installation and update guide](docs/releases.md). Open **Settings → Updates** to switch between Stable and Nightly or check for updates.

Use the main menu in the header or press **F10**. **Ctrl+T** opens a tab and **Ctrl+Shift+N** opens a window. Drag a tab along the strip to reorder it, onto another window’s strip to transfer it, or down into the editor to open it in a new window. Right-click a tab for the same move commands. **Ctrl+Page Up/Down** cycles through tabs. **Ctrl+W** closes a tab, **Ctrl+Shift+W** closes a window, and **Ctrl+Q** saves the workspace and quits. Scratch restores open windows on launch. On Wayland, the compositor places them.

### Build Linux from source

For Ubuntu 26.04 ARM64, use Blood 0.0.30, Clang 21 and a Vulkan driver. Install the Linux ARM64 archive from [Blood releases](https://github.com/anomalyco/blood/releases/tag/v0.0.30) and put `blood` on your PATH. Install the system dependencies and unpack the matching [wgpu-native 29.0.1.1 release](https://github.com/gfx-rs/wgpu-native/releases/tag/v29.0.1.1) with its `include/webgpu/*.h` under `/usr/local/include/webgpu/` and `lib/libwgpu_native.so` under `/usr/local/lib/`. Run `sudo ldconfig` after installing the library.

```sh
sudo apt install clang libc6-dev git pkg-config libgtk-3-dev libwayland-dev libx11-dev libxkbcommon-dev libxcb1-dev libxcb-randr0-dev libfreetype-dev libharfbuzz-dev libfontconfig-dev libdbus-1-dev libvulkan-dev mesa-vulkan-drivers
```

Blood UI requires Clang 19 or newer for C23 `#embed`. On Ubuntu 24.04, install `clang-19` and run `export PATH="/usr/lib/llvm-19/bin:$PATH"` first. From the repository root, use the [Clang wrapper](tools/linux/scratch-clang) to integrate Blood UI with GTK and Wayland.

```sh
export BLOOD_CC="$PWD/tools/linux/scratch-clang"
blood pkg fetch
blood check
blood build --release -o scratch
./scratch
```

GTK 3 hosts the Linux window on Wayland or X11. Drag the empty tab strip to move the window, double-click it to maximize or restore, and drag the edges to resize. On Wayland, a Vulkan pass samples Blood UI’s texture directly into a transparent subsurface. GTK handles decorations and input. X11 and unsupported Wayland configurations fall back to Cairo with CPU readback. Set `SCRATCH_PRESENT=cairo` to force that path. The startup log identifies the active presenter.

In **Settings → General** (Ctrl+,), set **Window buttons** and **Shadow and rounded corners** independently. Auto leaves both to the compositor on Hyprland, Sway and niri, and enables both elsewhere. On and Off take effect immediately and are saved with the library. With buttons hidden, use your desktop’s window shortcuts. Block language (Ctrl+L), Commands (Ctrl+Shift+P), Go to, Find, Projects, New note, Rename and Quick Capture open over the editor. Press Escape or click outside to dismiss it.

From a Wayland desktop, run `python3 tools/linux/test-presentation.py ./scratch` to smoke-test both presenters with temporary libraries. Add `--x11` to check automatic fallback under XWayland.

With `xvfb`, `xauth` and `xdotool` installed, run `python3 tools/linux/test-windows.py ./scratch` to drag a tab between windows and verify the workspace after relaunch on a private X server. Run `./scratch --ui-stress --tabs` for offscreen timings. The input timing covers event handling. Total time includes rendering and excludes compositor scanout.

Press **Ctrl+Enter** to add a block, **Ctrl+N** to create a note and **Ctrl+F** to search the current note or block. Choose **Replace** or press **Ctrl+Alt+F** to edit one hit or all matches in a single undo step. **Ctrl+Alt+R** toggles regex. Literal search uses ASCII case folding. Linux Find and the Regex Playground use Blood’s Unicode Pike engine. In replacement text, use `$1` for a capture, `$name` for a named capture and `$$` for a dollar sign. Lookbehind, positive lookahead and pattern backreferences require the macOS ICU engine. Notes autosave to `~/.scratch-blood.json` and adjacent files. Set `SCRATCH_FILE` to a separate path for testing. Daily notes use UTC.

This preview focuses on text editing. Classic mode, agent commands, the macOS menu bar, global hotkeys, image and diagram rendering and library-wide search remain macOS features. Some labels still show Mac shortcuts. For a focused test run, use `blood test --release src/editor/model_tests.blood src/ui/editor/bui_editor_app_tests.blood src/ui/search/bui_literal_tests.blood src/search/portable_regex_tests.blood src/ui/media/bui_math_tests.blood`. The full suite includes macOS-specific tests.

## Start writing in Blood UI

Open **Scratch.app** on macOS 15 or later and start typing. Press **⌘ Return** to add a block, **⌃ Return** to split at the cursor and **⌘ L** to pick a language. Press **⌘ E** to toggle preview and **⇧ ⌘ P** to search commands. Changes save automatically.

## Classic interface

The remaining screenshots and detailed menu reference describe the classic interface. Quit Scratch and run `./scratch --classic` to use it with the same library.

![Scratch using Abyssal Trench with the outline, tabs and three blocks](docs/images/abyssal-trench.png)

Open **Scratch.app** on macOS 15 or later. Start typing in the first block. Press **⌘ Return** to add a block below or **⌥ ⌘ Return** to split at the cursor. Changes save automatically.

Try `pythn` in the language picker or `skblg` in Theme Studio’s Funky gallery. Commands, languages and themes rank abbreviations when there are no literal hits. Commands and languages highlight the matching letters.

Choose a language in each block header. Drag its language icon to move the whole block. The insertion line shows the drop position. One undo restores the original order. Use the sidebar heading to switch between **Outline**, **Buffers** and **Projects**. On narrow windows, the sidebar tucks away and the toolbar selector and **⌘ P** stay available.

Press **⇧ ⌘ P** for suggested actions on your block or selection. Start typing to search commands, buffers, saved workspaces and blocks. Press **Tab** to change scope, or start with `>` for commands and `@` for blocks. Use the arrow keys and Return to choose a result. Escape closes the palette.

Try **Query Beside Source** on a CSV block or a JSON array of objects. Edit the source or the SQL and the result updates after a short pause. Numeric columns show totals. **Insert as Block** makes an editable CSV snapshot that you can undo in one step. See the [palette and query guide](docs/palette.md) for examples and limits.

**File → Toggle Favorite Buffer** stars the current buffer in the sidebar. The buffer switcher lists favorites first, then recent buffers, then the rest of the library.

[Light appearance](docs/images/light.png) · [Command palette](docs/images/commands.png) · [Narrow window](docs/images/narrow.png)

## Keep work together

Choose **Project → New Project** to start with an editable Folio Brief, or **Create Project From → Make Folder a Project** to keep existing notes where they are. Switch with **⌘P**. Press **Return** to resume the selected project or **⌥Return** to read its Brief beside the current note. **Project → Open Scratchpad** returns to loose blocks.

Try the [Nightfall demo and Projects guide](docs/projects.md). It includes three editable projects, a live printing estimate and a pinned quote. [Nine editable Paper screens](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa3) show the design direction.

## Arrange a workspace

The button beside Find opens the **Workspace** menu. Choose **New Tile Right** or **New Tile Below** to add an editable block. Split again inside either side to create a nested group. Each tile scrolls independently. Hover in the gap between tiles for a hand cursor. Drag to resize or double-click to balance. Drag a language icon to the center of another tile to swap positions. Drop it on any edge to nest the block on that side.

To build a three-pane layout from one block, turn on **Workspace → Rex Layout Shortcuts**. Press **⌘D** to open a tile on the right, then **⇧⌘D** to split that tile below. Press **⌥⌘←** to return to the original block. **⌘Return** picks a direction based on the active tile’s size. Scratch remembers the switch for this library. Turn it off to restore Select Next Occurrence, Delete Block and Insert Below on those keys.

With either setting, press **⌃⇧⌘** and an arrow to create a new tile in that direction. Hold **⌃⌘** and press an arrow to focus a neighboring tile. Press **⌃ ⌘ M** to zoom in on one tile, then **Esc** to return with your edits intact. **⌃ ⌘ Y** switches between the list and tiles. See [Tile navigation](docs/tile-navigation.md) for the full shortcut list.

Choose **Workspace → Save Workspace…** to remember open tabs, tile proportions, your reading position and a pinned reference. **Open Workspace…** restores the arrangement using the latest note contents. See [Workspaces](docs/workspaces.md) for how Scratch handles missing items.

**Rotate Split** changes the orientation of the closest group. **Rotate Parent Group** acts one level above it. **List** leaves the arrangement saved, and **Resume Tiling** restores it. Switching tabs or reopening a closed tab in the same session restores selections and scroll positions in tiles when the file is unchanged. The order of the text in the buffer stays independent of the arrangement. Narrow layouts stack tiles when there is too little room for columns. Tiling is available for buffers with up to 32 blocks. The ordinary virtualized list handles larger buffers.

![Three editable tiles in Main and Stack with a Markdown checklist beside JavaScript and live calculations](docs/images/tiles.png)

[Light appearance](docs/images/tiles-light.png) · [Narrow window](docs/images/tiles-narrow.png)

## Work with agents

Use **Ask** in a block header or press **⌘J** on Mac or **Ctrl+J** on Linux. Share a selection, add read-only references and keep writing. [Review the reply](docs/agent-turns.md#ask-from-a-block) from the block header or Outline before changing your note.

Open **Chat** to write alongside Codex, OpenCode, Claude or Gemini. Use the model picker to star favorites or switch providers in the same conversation. On Send, the new provider receives recent [conversation history](docs/agent-turns.md#what-a-provider-receives). Choose **Attach block** to preview and share a copy of the current text. **Suggest edit** lets you [compare a rewrite](docs/agent-turns.md#review-a-rewrite-while-you-work) without interrupting your own edits. [Chat setup and storage](docs/agent-turns.md#chat-alongside-a-note) covers sign-in, saved conversations and how to start fresh.

### Connect an external agent on macOS

Open **View → Agents** (⇧⌘A) and turn on **Allow connections**. If prompted, choose **Install Command…**. Copy the command, run it in Terminal and return to Scratch to approve the request. Connections start off each time you launch Scratch. Even remembered agents need your approval to reconnect.

Choose **Review** under **Needs review** to compare edits. Accepting a proposal keeps unrelated edits and creates one undo step. A conflict leaves the whole proposal pending. **Recent changes** lets you open the affected note and undo or redo eligible changes.

Pending reviews normally disappear when you quit. **Agents → Settings → Keep reviews after quitting** saves them for this library, including text from the affected blocks. The activity timeline lasts only for the current session.

Press **⇧ ⌘ P** and search by menu or task, such as `tile columns` or `agent review`. Compatible MCP clients can [discover the built-in Scratch skill](docs/control.md#discover-the-built-in-skill) and load editing and Folio examples on demand. The [agent guide](docs/control.md) covers the CLI, MCP stdio configuration, local skills, grants, transactions, events and Rex project commands.

## Capture and organize

Click the stack in the toolbar or press **⌥ ⌘ P** (**Ctrl+Alt+P** on Linux) to show the Scratchpad. On macOS it floats above your work. On Linux it opens in the current window. **Return** adds a line. **⌘ Return** (**Ctrl+Enter** on Linux) saves the block and starts a fresh one. **Esc** saves and hides a floating pad or sheet. In the dock, it saves and returns focus to the note. From a blank line, press **↑** to edit the latest block or click a recent text block. The pad groups blocks by day and shows the newest first. The full Scratchpad note keeps its original order. Click a date to fold that day or use **Search** to find a block even when its day is folded.

Click the bookmark beside a time to keep a block. **More → Clear Scratchpad** includes all days and leaves bookmarked blocks in place. **More → Cleared blocks** lets you search, restore or permanently erase cleared blocks. They stay there until you erase them. Erasing a block leaves independent copies in saved versions, exports and backups alone.

Use **More → Select blocks** or **⇧ ⌘ A** to select several blocks. Space toggles a block and Shift extends the range. **Clear** in the selection bar affects just those blocks, including any bookmarked blocks you explicitly select. **Move to note** shows the blocks in the order they will have in the destination. Type a new name to create a note or choose an existing note from the list. Use **Position** to choose an insertion point. **Esc** backs out without moving anything.

Choose **Dock** to keep the Scratchpad beside an open note when there’s room. Drag a block by its time and drop it at the line between two blocks. To move a group, select the blocks first. The **Position** picker works in narrow windows too. A move that gives another agent access needs a separate **Move and share** confirmation.

Click **Undo** after a move or choose **More → Undo last move…** after reopening the pad. The transfer log keeps up to 32 recent moves within a space limit. If you’ve edited the moved blocks, Scratch leaves those edits in place and refuses the undo.

Choose **File → Add Page…** in a note to make a sibling page. If the note is at the library root, Scratch previews a folder for both pages. You can change the folder name or cancel before anything moves. Scratch checks existing note links and reports any it can’t check.

In **Settings → Appearance**, the Light and Dark defaults use separate colors for the workspace, navigation, writing surfaces and Math results. Choose **Colors** to adjust them or choose a preset.

Use **Capture → Quick Capture** to jot down text or paste an image. Click the destination in the header or press **⌘ D** to cycle through the current buffer, Scratchpad, Today’s Note, available project inboxes and recent buffers. **⇧ ⌘ D** goes back. Choosing a destination keeps your draft and leaves the main editor in place.

**Return** appends the draft. Capturing to a project inbox or sending a thought elsewhere while working in a project leaves the editor in place. Use **Undo** on the confirmation or **Capture → Undo Last Capture** for the last such capture this session. Regular captures open their destination and support **⌘ Z** there within the usual history limits. **⇧ Return** adds a newline and **Esc** cancels. Choosing Today’s Note creates the dated buffer under `Daily` only when you append.

If the current buffer changes, another file takes the chosen name or the date changes after you pick Today’s Note, check the destination before pressing Return again. For a destination over 4 MiB, Quick Capture checks file metadata and asks again after any outside edit. If a recent buffer is missing, use **⌘ D** to choose another.

When a save fails, the panel keeps the draft for retry. If you merged conflicting edits and saving that merge failed, the capture stays in the unsaved buffer instead.

On macOS, click the Scratch menu bar icon to show the pad from another app. Right-click for the menu. To assign a global shortcut, open **Settings → Shortcuts → From any app → Show Scratchpad**.

On macOS, open **Settings → Shortcuts → From any app** to enable Quick Capture (**⌥ Space**) or append the clipboard to the current note (**⇧ ⌥ Space**). Choose **Edit**, press a combination, then choose **Use shortcut** to change and enable it. **Esc** cancels recording. If macOS declines the new combination, the previous shortcut stays in place. **Open Today’s Scratchpad** opens the daily buffer directly. You can also float a selection or block as a snapshot, optionally for ten minutes.

Clipboard history is off by default. Enabling it keeps up to 32 recent text clips in memory for this session. Disabling clears them. Scratch skips items marked concealed or transient. Unmarked sensitive text can still be captured. Capturing content from another application may store that app’s name with the block.

Choose **Workspace → Pin Reference Right** or **Pin Reference Below** to keep a read-only buffer in view. Switch tabs to work alongside it. **Focus Reference** moves keyboard focus between panes. **Edit Source** opens the block you were reading. Swapping in a reference from another project opens that project. Small references update automatically. Use **Refresh Reference** for large documents and detached snapshots.

[Split view with linked blocks](docs/images/split.png) · [Quick Capture](docs/images/quick.png)

## Write equations

In Blood UI, choose **LaTeX** for a block, type an expression such as `\frac{1}{2}` and click the eye to preview it. **Math** blocks still run calculations.

In Markdown and Folio, write `\(x^2 + y^2\)` inline or put `$$ E = mc^2 $$` on its own line. For multiline equations, use a fenced block marked `latex`, `tex` or `math`. Short agent replies also render display equations. Unsupported expressions stay visible as source.

A Folio slider can supply a live value in a display equation. Fenced code stays literal.

```text
::let side = 4 from 1..10

$$ A = {{side}}^2 $$
```

## Work with data

- Use **Tools → Edit CSV** for a sortable, filterable table. Click a cell to edit, Tab to advance and Return to confirm. **Apply** writes the edited cells in source order as one undo step. **Inspect JSON** filters by text or a path such as `$.orders[0].item`. Copy the selected value or its path.
- Name a JSON or CSV block `orders` using **Block → Name Block**. In a Math block named `total`, enter `sum(@orders.amount)`. Reference the answer in Markdown with `{{@total}}`. Use **Linked Preview**, **Show Dependencies** or **Plot Data** to explore the result. Links are local to one buffer.
- Press **⌘ K** to transform a selection or block. Preview the operation, press Return to apply or ⌘ Return to copy. Tab stages an operation, Shift Tab backs up and ⌘ S saves a recipe of up to 12 steps. Recipes store operation names only.
- The **Tools** menu includes read-only queries over JSON and CSV, Markdown and diagram previews, clipboard comparisons, a regex playground and inspectors for logs, URLs, colors, hex and timestamps.

![CSV editor with padded cells and aligned amounts](docs/images/csv.png)

[CSV editing in Merino Dark](docs/images/csv-dark.png) · [JSON inspector](docs/images/json.png) · [Transform preview](docs/images/transform.png)

### Optional connections

**File → Open Rex Project** runs the CLI inside `/Applications/Rex.app` with `ls --json` on demand. Choose a session label to open or create `Rex/<label>`. This does not follow session changes automatically or read the terminal. Sessions with the same label share notes.

**HTTP Request** requires review and confirmation before sending. It accepts HTTPS and local HTTP, rejects redirects and limits response data to 1 MiB. Check the address, headers and body before sending secrets. **Ask Local Model** previews the prompt before sending it to a separately installed Ollama-compatible service at `127.0.0.1:11434`. The service controls what happens to its inputs. Results can be edited or copied before explicitly inserting them. Neither tool is required for editing.

## Color themes

Open **Settings → [Appearance](docs/blood-ui.md#theme-studio) → Browse** in the Blood UI. **Classic** combines the built-in color themes with ten quieter studio designs. **Funky** has 50 designs with patterns, ornaments and distinctive finishes. Search by name, filter by light or dark, or try **Mix…** to combine one theme’s colors with another’s styling. [Browse the Web 2.0 collection](docs/images/theme-studio.png) or [see Glitter ’08](docs/images/glitter-08.png).

**Marker**, **Nocturne** and **Galley** lead the Classic gallery. On a new Mac installation, Automatic pairs Marker with Nocturne and follows macOS as the day changes. In a fixed mode, select **Scratch · Auto** in Classic to restore this pairing. Existing saved light and dark choices are preserved. The [Caret icons](tools/caret/) pick up the colors of whichever theme you use.

### Classic color themes

**⌥ ⌘ T** opens **View → Color Theme**. Filter by name or type `light` or `dark`. Use arrows, Page Up, Page Down or the scroll wheel to preview a palette on the open document. Press Return or click a row to apply it. Escape restores the original appearance. The picker sits on the right to leave the start of each line visible.

Scratch includes three core themes, all 41 presets from the Rex 1.0.1 catalog, and System, Light and Dark. The [compiled colors](src/appearance/schemes.blood) use Display P3. Syntax colors come from the theme’s ANSI palette, adjusted for at least 4.5:1 contrast against the editor background. Native search fields, standard buttons, menus and dialogs use the matching macOS appearance. The themes work without Rex.

Use **View → Customize Theme** to change colors, import or export a palette, and **Font for This Language** for per-language typography.

In **Settings → Appearance**, choose **Automatic** to follow your Mac. Select either preview to edit that side, then choose a swatch or open **Browse** for the full gallery. Each theme keeps its own colors, canvas and shapes. Pick **Light** or **Dark** to keep one scheme active.

[Theme gallery](docs/images/themes.png) · [Merino Dark](docs/images/merino-dark.png) · [Theme picker](docs/images/theme-picker.png) · [Alpine Milk](docs/images/alpine-milk.png) · [Oxblood Library at minimum width](docs/images/oxblood-library.png)

### Glass and transparency

Open **Settings → Appearance** with **⌘ ,**. Liquid Glass is on by default where available on macOS 26 and later. The [Blood UI interface](docs/blood-ui.md#liquid-glass-on-mac) uses it for the sidebar and toolbar, with glass styling on the active tab, menus and floating palettes.

The editor starts opaque. In [Appearance](docs/images/appearance.png), adjust the **Editor**, **Toolbar** and **Sidebar** sliders independently from 0 to 85%. Text and images stay fully opaque. Try 15–25% with **Blur behind window** for a softer backdrop. **Opaque when Scratch is inactive** restores the solid background when you switch apps. Changes save to this library as you make them.

In **Settings → Block layout**, choose Comfortable or Compact block spacing, set inactive contrast from 40% to 100% and choose Snappy, Natural or Off for animations. Use the Settings search field to find a control or a theme by name. **Changed** lists overrides by section and lets you reset one setting at a time. In narrow windows, **‹ Settings** opens the section list.

The macOS **Reduce Transparency** setting overrides glass, transparency and blur. **Reduce Motion** disables transitions. A busy desktop may lower text contrast at higher transparency levels.

## Keyboard reference

| Shortcut | Action |
| --- | --- |
| ⌘ Return / ⌥ Return | Add a block below / above |
| ⇧ ⌘ Return / ⇧ ⌥ Return | Add a block at the end / start |
| ⌥ ⌘ Return or Ctrl Return | Split at the start of the selection |
| Backspace at the start | Join with the preceding text block |
| ⌘ ↑ / ↓ | Go to the start / end of the focused block |
| ⌃ ⌘ ↑ / ↓ | Go to the preceding / following block in a list, or focus the tile above / below |
| ⌥ ↑ / ↓ or ⇧ ⌥ ↑ / ↓ | Move or duplicate the selected lines |
| ⇧ ⌥ ⌘ ↑ / ↓ | Move the active block |
| ⌘ K | Preview text transformations and recipes |
| ⌘ L | Choose the block language |
| ⇧ ⌥ F | Format the block |
| ⇧ ⌘ F | Search across the library |
| ⌥ ⌘ . / [ / ] | Toggle fold / fold / unfold |
| ⌘ D / ⇧ ⌘ L | Select the next / all matching occurrences in a block |
| ⇧ ⌘ D | Delete the current block |
| ⇧ ⌘ K | Delete the current line |
| ⇧ ⌥ D | Insert the local date and time |
| ⌘ / or ⇧ ⌥ A | Toggle a line or block comment |
| ⇧ ⌘ M | Toggle preview inside the current Markdown block |
| ⇧ ⌘ Space | Toggle a Markdown task |
| ⌘ A twice | Select the block, then all editable blocks |
| ⇧ click or ⇧ arrow | Extend through adjacent editable blocks |
| ⇧ ⌘ ↑ / ↓ | Extend to a block boundary |
| ⌥ click or ⇧ ⌥ drag | Toggle a cursor or select a rectangle |
| ⌥ ⌘ ↑ / ↓ | Add a cursor above / below |
| Escape | Return to one cursor |
| ⌘ Z / ⇧ ⌘ Z | Undo / redo in the current tab |
| ⌘ F | Focus search. The magnifier menu controls scope, case, word and regex options |
| ⌘ G / ⇧ ⌘ G | Next / previous match in this buffer |
| ⌥ ⌘ G | Find the query in another buffer |
| ⌘ R | Open Replace in the same bar, with a preview. Return replaces one match and ⌘ Return replaces all. See [Find and Replace](docs/find.md) |
| ⌘ N | Create a buffer, including nested names such as `Projects/Launch` |
| ⌘ P or ⌘ T / ⇧ ⌘ P | Open the buffer list / search everything in the palette |
| ⌘ S | Move the block to another buffer. Type a new name when there are no matches |
| ⇧ ⌥ ⌘ S | Save immediately or retry a failed save |
| Ctrl Tab / Ctrl Shift Tab | Next / previous open tab, or cycle the library with one tab |
| ⌘ W | Close the current tab, or close the last window |
| ⌘ O / ⇧ ⌥ ⌘ E | Import a Heynote or UTF-8 file / export a Heynote file |
| ⇧ ⌘ I | Insert a bitmap image from disk |
| ⇧ ⌘ S or ⌥ ⌘ S | Show or hide the sidebar |
| ⇧ ⌘ E | Open the buffer tree |
| ⇧ ⌘ T | Reopen a closed tab |
| ⌘ 1 through ⌘ 9 / ⌘ 0 | Select a tab / select the last tab |
| ⌘ + / ⌘ − / ⌥ ⌘ 0 | Enlarge, reduce or reset editor text |
| ⌥ ⌘ F | Toggle Focus Mode to hide tabs, sidebar and status bar. Escape exits |
| ⌥ ⌘ T | Preview or choose a color theme |
| ⌘ , | Change appearance, keyboard mode, spelling and the global shortcut |

The **Block** menu also includes Duplicate and Delete. **File → Rename or Move Buffer** accepts folder paths up to eight folders deep. The permanent Scratchpad stays at the root. **File → Archive Scratchpad** copies its contents into a new buffer before clearing it. Deleted buffers can be recovered through **File → Restore Deleted Buffer**. Drag tabs to reorder them. Drag the sidebar divider to resize it.

Right-click a tab, note, folder, project, block header or text selection for its actions. On macOS you can also Control-click. From the keyboard, press **Shift+F10** on the focused item, use the arrow keys to navigate, then press **Enter** to choose or **Escape** to go back. **Move to Folder** stays within the current project. Right-click a block header and choose **Arrange** to move or split the block.

Library search groups matching lines by buffer. Try `lang:JSON project:Work -draft`, `kind:image`, `has:todo`, `modified:today` or `app:Safari`. The optional local search index can accelerate repeated searches. It is stored alongside the notes and can reveal information about them. Use arrows to navigate or expand groups, Return to jump, and Escape to dismiss. Its previews include pending edits. The initial scan has limits of 512 buffers, 4 MiB of scanned text, 256 KiB per block, 8,000 lines, 100 groups and 400 matching lines. A limited scan is marked in the results. Use local Find for matches beyond these limits.

Use the Markdown header or command palette to switch between **Source**, **Live** and **Reading**. Live is the default for editing. It shows headings, emphasis, links, tasks and figures in place. Move the caret into styled text to edit its punctuation, or choose Source to see all the Markdown. Reading remembers its state per block. The choice between Live and Source lasts while the editor is open. **⇧⌘M** toggles Reading.

Type `/` on an empty line for inserts, live values, charts, tasks, and note links. Open **Outline** to navigate or reorganize sections. Choose **Copy or export…** in the block menu to share a snapshot. See the [Markdown guide](docs/blood-ui.md#writing-in-markdown) or try the [Field Notes demo](Demos/Field%20Notes/December.json).

Choose **Writing Focus** in the block menu to give the current block the whole window. Escape restores the layout. In **Settings → Markdown**, choose the writing font, size and column width independently of code. [Try the Umbra demo](Demos/README.md).

Preview shows pasted images, library images and embedded PNG, JPEG, GIF and WebP data URLs. To bring in a file with relative links such as `![Cover](art/cover.png)`, choose **File → Import Heynote or Text…** and select the original `.md` or `.markdown` file. Scratch copies supported images from the document’s folder and its subfolders into the library. The original text stays intact. If you imported the file with an older build, import it again into a new buffer to bring those images along.

Local import accepts PNG, JPEG, GIF, WebP and HEIC. It considers up to 64 distinct destinations with a combined 50 MiB limit on converted PNGs. Parent paths, absolute paths, hidden files and symbolic links are skipped. Remote images are never fetched. Missing images fall back to their description.

In Markdown, Return continues lists. Click a task marker to toggle it. Command-click an HTTP or HTTPS link to open it in the default browser.

## Folio live documents

Try the [nine live Folio documents](Demos/Next/README.md). In Signal Lab, adjust gain inside a node, scrub between two mixes and inspect the sample processing trace. In Flight Deck, choose a route, play the signal or ⌘-drag a node to connect it. In Diagrams, move the cloud cover slider to update two [Mermaid diagrams](docs/folio/mermaid.md) in place. Replay a planet transit, optimize camera settings, explore a tidal causeway or audit a research claim. The examples open in their own library.

Choose **Tools → Folio → Insert Interactive Example** to try an editable print budget. Drag the quantity and change a finish to see what the run will cost. Press **⇧⌘M** to edit the source. The [Folio guide](docs/folio/guide.md) covers [components](docs/folio/components.md), [work queues](docs/folio/work.md), [agent tools](docs/control.md#read-and-try-a-folio-page) and [ten working examples](Demos/Folio/Gallery/README.md).

## Code, math and images

The picker offers 40 distinct modes, including Folio, Blood, Math, Text, JSON, Markdown, JSX, TSX, HTML, Python, Rust and SQL. The [language table](src/editor/syntax/languages.blood) maps display names and Heynote aliases. Scratch reevaluates automatic language detection as you edit. Picking a language locks it until you choose **Auto Detect**. JavaScript templates, JSX, typed script tags, Vue interpolations and labeled Markdown fences support nested highlighting. Syntax highlighting uses lexical scanners with UTF-16 ranges and skips blocks over 256 KiB.

Formatting supports JSON and conservative layouts for JavaScript, CSS, HTML and Markdown. The latter four have a 64 KiB input limit. Markdown adds spacing around top-level ATX headings and preserves fenced examples. Code formatters can leave ambiguous content alone or decline input. Use Undo to reverse a formatting pass.

**Math** uses a local floating-point evaluator. The header shows the last result. Short sheets also show line results where space permits. Each line can use variables and the preceding answer as `prev` or `ans`.

```text
hours = 3
rate = 40
hours * rate
prev * 1.2 # 144
sqrt(81)
10% of 50
2 inch to cm
32 F to C
double(x) = 2 * x
double(21)
det([[1,2],[3,4]])
```

**Scratch → Currency Rates** accepts one entry per line, in units per US dollar. For example, a sample rate of `EUR = 0.9` makes `100 USD to EUR` produce `90 EUR`. **Scratch → Refresh Rates from Heynote** requests a fresh table from https://currencies.heynote.com/rates.json. This is opt-in. Startup reads the last successful local cache. Manual entries take precedence. The evaluator supports common functions and units with a 128 KiB sheet limit.

Paste a PNG or TIFF into the text at the caret. Dropping local image files or choosing **Insert Image** creates standalone image blocks. Select an image to drag its resize handle, or use **Block → Draw on Image** to annotate a copy. Resizing and drawing are undoable. Double-click or choose **Edit Inline** to add a caption. Use the image menu to replace, crop, extract text with Vision, or export. Click an image to focus it, then use ⌘ C to copy, ⌘ X to cut or Delete to remove it. Mixed text and images retain their attachment references when copied between blocks in the same running Scratch library. Other applications get plain text for mixed selections. Removing the last image leaves a writable block. Undo restores the original. Images are limited to 25 MiB, 16,384 pixels per side and 40 megapixels.

## Preferences

Choose a color theme in Settings or use **⌥ ⌘ T**. Spellcheck applies to Text and Markdown. **⌃ ⌥ Space** can show or hide Scratch while it is running. This shortcut is off by default. Set your own combination in Settings. You can also change the font, tab width, indentation, line numbers, fold controls, whitespace display, automatic pairs, floating window, menu bar icon and Dock visibility. Launch at login and starting hidden are opt-in. macOS can require approval in Login Items.

Open **Settings → Shortcuts → Inside Scratch** and choose **Custom** to search, add or edit shortcuts. On Linux, key bindings appear directly under **Shortcuts**. Type a combination or use **Record** on macOS, then choose a command and save. Switching to Default or Emacs keeps your custom bindings. Unmatched keys retain their default behavior.

**Edit as text** accepts one rule per line and preserves comments starting with `#`. Include `cmd` or `ctrl` for printable keys so they don’t type into the note. On Linux, `cmd` means Ctrl, `ctrl` means Super and `opt` means Alt. For a navigation key without a modifier, such as `escape`, use the text editor. If a rule fails validation, Scratch keeps your last saved bindings while you correct it.

```text
cmd+shift+j=split
ctrl+enter=append
ctrl+f=moveForward:
ctrl+opt+h=focusTileLeft
ctrl+opt+l=focusTileRight
```

See [Tile navigation](docs/tile-navigation.md#custom-shortcuts) for all tile commands and [keymap.blood](src/editor/keymap.blood) for other targets. Rules are validated and compiled when settings change. The Workspace menu shows the standard shortcuts. The command palette shows Rex shortcuts when enabled. Neither display includes personal overrides.

## Local files and interchange

The main file defaults to `~/.scratch-blood.json`. Set `SCRATCH_FILE` to a different main file path for an isolated library. Back up the main file and its siblings together.

| Suffix | Contents |
| --- | --- |
| `.buffers/` | Named JSON buffers and nested folders |
| `.images/` | Local PNG attachments, retained when a block is deleted |
| `.position` | Open tabs, active buffer and cursor, zoom and sidebar preferences |
| `.windows` | Open windows on a Mac, with their tabs and positions |
| `.settings` | Appearance, shortcuts, spelling and rate settings |
| `.tree` / `.search` | Sidebar width, expanded folders, favorites, recent buffers and library search options |
| `.revisions/` | Local snapshots and optional persistent undo data |
| `.recipes` / `.workspace` | Saved operation sequences, pinned tabs and named workspaces |
| `.agents/` | Optional remembered agent choices and saved proposals, including affected block text |
| `.search-index` | Optional text-search filters |
| `.exchange` | Last validated online rates, if requested |
| `.trash/` | Recoverable deleted buffers |
| `.lock` | Exclusive process lock |

Autosave runs after a pause, periodically during typing, before switching buffers and at close. A failed save keeps changes in memory and prevents closing. Storage is plain text. Clean buffers reload when the active file changes on disk. If local edits conflict with an external change, Scratch offers to save the in-memory version to a separate recovery buffer. When two versions have independent changes in separate blocks, Scratch can also offer a merge. Review the result before continuing.

**File → Save Snapshot** saves a version on demand. **Toggle Automatic Versions** enables per-buffer snapshots and persistent undo. Consecutive automatic versions from agent edits within 60 seconds of the first save share one snapshot, updated to the newest state. Manual snapshots have priority when older versions are pruned. **Browse Versions** can restore a block or a buffer. Up to 50 snapshots fit within a 16 MiB budget per buffer, with 8 MiB per snapshot. Turning automatic versions off leaves earlier versions on disk. Keep separate backups.

**Export Portable Library** creates a new Scratch Library folder containing active buffers and their referenced images. Open it with **Open Library Folder**. This is a portable copy, excluding settings, deleted buffers and history. Markdown and plain text exports are also available. Libraries and sidecars are unencrypted.

Import reads a copy. Export uses [Heynote's version 2 text format](https://github.com/heyman/heynote/blob/main/src/common/note-format.js). Blood blocks export as Text with a Scratch metadata hint. A line beginning with the reserved block delimiter prevents export. PNG attachments travel in a sibling `.images` folder. Keep it beside the text file. Import preserves inline PNGs, display widths, timestamps, fold state, cursor ranges and unknown header fields. Remote or missing references remain text. Keep originals for unsupported attachment formats and unusual editor metadata.

## Build and verify

Use Blood 0.0.30 and Apple Clang 17 or newer on an Apple Silicon Mac.

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood pkg fetch
blood check
blood lint
blood test
blood test --release
blood run --release -- --ui-stress
blood run --release -- --ui-stress --drafts
blood run --release -- --benchmark
blood run --release -- --benchmark --palette
blood run --release -- --stress
```

The benchmark uses 10,000 synthetic blocks in a hidden native window. It measures JSON encoding and decoding, first layout, 100 single-row scrolls, 50 distant jumps, 200 insertions, undo/redo and full-buffer search misses. A separate 96 KB JavaScript block exercises mounting and an edit through highlighting. A 1 MB block exercises newline insertion near its start. Times exclude display presentation and disk writes. User notes stay untouched.

The `--benchmark --palette` variant measures the classic palette with 10 to 20,000 synthetic buffers, with and without a project. It reports median times for the initial empty filter, the query after adding suggestions and the full model setup including both passes. It excludes window setup and painting.

The stress suite also measures selection and replacement over 10,000 emoji lines, viewport movement and resizing over 100,000 blocks, dense searches, large blocks, undo, staging a 128-step transaction on 10,000 blocks and every theme preview. Its native windows remain hidden. [Performance results and feature coverage](docs/parity.md) distinguish text operations from native view work.

To rebuild the development bundle, quit Scratch first.

```sh
mkdir -p Scratch.app/Contents/MacOS Scratch.app/Contents/Resources
cp packaging/macos/Info.plist Scratch.app/Contents/
cp packaging/macos/Scratch.icns Scratch.app/Contents/Resources/
blood build --release -o scratch
cp scratch Scratch.app/Contents/MacOS/Scratch
bash packaging/bridge/build.sh
ditto dist/bridge Scratch.app/Contents/Resources/bridge
codesign --force --sign - Scratch.app
codesign --verify --strict Scratch.app
ditto -c -k --keepParent Scratch.app Scratch-macOS-arm64.zip
```

Scratch ships with Slipstream in Junction Day. [Browse the app icons](packaging/icons/) for both designs in six palettes and instructions to regenerate them. The app is ad hoc signed for local development. It has no Developer ID signature or notarization.

## Scope

Scratch primarily targets macOS on Apple Silicon. See the [Linux preview](#linux-preview) for platform limitations. Multi-cursor editing works across editable blocks. Folding persists in the library. Each open tab holds up to 200 changes and 16 MiB of undo and redo data. A move saves the destination first. Undo in the source restores a copy and leaves the destination intact.

See [the feature review](docs/parity.md) for limits on highlighting, formatting, math, search and interchange. Blood is pre-alpha. Keep backups of important notes.
