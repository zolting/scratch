# Scratch on Blood UI

Open Scratch.app or run `./scratch`. Both start the same Blood UI window. Press **⌘ Return** for a new block, **⌘ L** to choose its language and **⌘ E** to switch between source and preview. **⇧ ⌘ P** lists commands.

## Start with a thought

Press **⌥ ⌘ P** on Mac or **Ctrl+Alt+P** on Linux. Type a thought and press **Esc**. Open the pad again. The writing line is empty and the thought is at the top of the stack. Press **↑** to resume it. Pick **Math** from the language menu and try `6 * 24` to see a result as you type.

- **Keep** protects a block when clearing the whole stack. To clear a kept block, explicitly select it first. Find it again under **More → Cleared blocks**.
- **Dock** appears when the pad fits beside an ordinary note. While docked, **Esc** saves and returns focus to the note. **Hide** gives the note the full width again.
- Drag a timestamp to the line between two blocks, or use **More → Select blocks → Move to note → Position**. On an existing note the right arrow opens the position picker. The original block order carries over to the destination.
- Use **More → Undo last move** to review the last destination after closing and reopening the pad. Scratch checks the moved blocks again before restoring them.

The full Scratchpad note is still available in the library for editing attachments, folding blocks and working with previews. Links and calculations use the order of that note. The most recent block appears first in the pad.

### Work beside a note

With an empty Scratchpad draft, press **↓** to browse captures. Press **⌘ C** on a text capture to copy it without opening the editor.

Click between the note and the dock to switch where you type. Your unfinished draft stays in place. On Mac, calling Scratchpad from another app brings that same draft into a floating panel. Close the panel to return it to the dock.

If the window gets too narrow, the pad floats on Mac. On Linux it opens over the note if you were typing in the pad. Otherwise it stays hidden so you can keep working in the note. Widen the window to dock it again on Linux, or choose **Dock** again on Mac. Scratch starts undocked after a relaunch.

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
- **⌘ W** deletes the active block, even with Rex layout shortcuts enabled. **⌘ Z** restores it. **⌥ ⌘ W** closes the active tab.
- **⇧ ⌘ W** or the red button closes a window. **⇧ ⌘ T** reopens a tab. **Window → Reopen Last Window** restores the group, skipping notes already open elsewhere. The last window only hides, and a click on the Dock icon shows it again. **⌘ Q** quits after every window has saved its notes.

Windows return where they were the next time you open Scratch. There can be up to 12.

The menu bar follows the window with keyboard focus. When an About panel or a system dialog has the keyboard, note commands are unavailable. Commands that don't apply there are dimmed, and shortcuts you changed under **⌘ , → Shortcuts** appear beside their commands.

## Arrange blocks

Hover a block header to bring its controls into focus. Pause over an icon to see its name. In narrow blocks, open **…** for the actions that don’t fit.

- **Split right** or **Split below** adds an empty block and puts the cursor there. Drag a divider to resize the two sides. Double-click it to balance them.
- **View block in full** fills the workspace with one block. Click the inward arrows or press **Escape** to return to the same layout. This works in stacked notes too.
- **Float block** lifts a tile above its neighbors. Drag its header to move it, or its right or bottom edge to resize it. Press **Escape** during a drag to cancel. Click the overlapping rectangles again to dock it. If you expand a floating block, the first **Escape** returns it to its floating position and the second docks it.

You can float one tile at a time. Floating and full view are temporary. Both use the original block, so your edits stay in the note. Choose **Stack blocks** from **…** to return to a single column.

## Review and reset settings

Open **Settings → Changed** to compare your choices with their defaults. **Reset** on a row restores just that choice. **Reset…** beside a section or **Reset all…** at the top shows a preview. Each arrow points from your current value to the value Scratch will restore. Press Escape to cancel.

After a section or library reset, **Undo** in Changed restores the previous settings in one step. It stays available until you change another setting or quit Scratch. Your notes, note history, saved themes and custom shortcut definitions stay intact. Resetting Shortcuts switches the active key bindings to Default. If a global shortcut is unavailable, Scratch still restores your settings. Open **Shortcuts → From any app** to edit the shortcut or turn it off and on to retry.

On Linux, reset launcher update preferences individually.

## Adjust in note

Choose **Adjust** in the toolbar or **Adjust in note** from Commands. You can also open it from **Markdown**, **Block layout**, **Code & text**, the active theme’s **Canvas**, or **Transparency** in Settings. The inspector shows the current note. In a narrow window it sits below the note. Changes apply across the library.

Drag either end of the Markdown ruler to try a different column width. **Compare** shows the note with the settings you started with. Choose **Show current** or edit a control to return to your changes. Each drag saves once when released.

Choose **Canvas** to try a background, adjust its intensity and add ornaments to the theme in use. Use **All settings** to choose a new photo or customize the other theme in Automatic. **Transparency** is shared across themes on Mac. Set the editor, toolbar and sidebar separately, or choose **Reset to Auto** to let the toolbar or sidebar follow the window material.

Use **Undo** in the inspector to step back one adjustment. **Done** returns to the note and offers **Undo session**. If the system switches themes, you can still undo shared changes without changing the new theme’s canvas. Undo also preserves newer edits from another window. Neither action changes note text. **All settings** returns to the corresponding Settings section.

## Theme studio

Open **Settings → Appearance → Browse**. **Classic** has the built-in palettes, including Junction Day, Junction Night and Darkroom. **Funky** has 50 decorated looks, grouped by collection. Both galleries offer search. In Automatic, choose which side to set up. In a fixed appearance, filter by light or dark. In a narrow window, click **All collections** to browse the Funky collections. Select a card to apply it. **Previous** switches back to your last look. Click it again to compare the two. **Scratch · Auto** in Classic restores the default appearance.

The first three cards show Scratch’s core themes. All three use the [Caret icon set](../tools/caret/) for common actions. The short mark beside a selected note or command shows where you are. Each theme also has its own way to show which tools are on.

- **Marker** pairs graphite type with a lime selection. Enabled tools use dark buttons with lime details.
- **Nocturne** uses charcoal surfaces, warm text and amber accents. Enabled tools have a fine amber outline.
- **Galley** uses navy type on ivory, an inset paper selection and blue rules beneath enabled tools. With the Markdown writing font set to **System**, prose and headings use a serif face. Pick **Sans**, **Serif** or **Mono** to keep a specific writing face across themes.

In Classic, search for **Junction** to find both halves of the pair. Day sets navy code blocks against cream paper. Night uses the same joined tabs and square marker with a midnight page. Try **Darkroom** for a neutral gray surround on photographs and a bright bar on the selected note.

Automatic starts with Marker for light appearance and Nocturne for dark appearance. Existing saved light and dark choices take precedence. On macOS, open windows follow changes to the system appearance. On Linux, Automatic uses the dark choice.

In **Appearance**, select either half of the preview. The underline shows which side you’re editing. Choose a swatch to apply a theme, or open **Browse** for the full gallery. In the gallery, **Undo** reverses the last assignment without rolling back other edits.

To customize the selected theme, open **Colors**, **Surfaces**, **Canvas**, **Shapes** or **Writing**. The preview, **Save as** and **Export** follow your selection. You can edit the dark theme in daylight while the window stays light. Each theme remembers its own colors, canvas and shapes. Transparency and block layout apply across themes.

[Browse the Web 2.0 collection](images/theme-studio.png) · [See Glitter ’08 in the editor](images/glitter-08.png)

Try **Piczo Sticker** for pink polka dots or **Skyblog ’06** for square tabs and cyan confetti. **Blingee Gold** adds sparkling hearts over champagne facets. For something quieter, try **Wet Slate**, **Herbarium** or **E-paper**.

- **Mix…** lets you choose what to borrow from a tile. **Everything** applies the entire theme. **Colors** keeps the canvas and shapes. **Effects** copies canvas and shape choices. **Surfaces** copies block and navigation colors. **Details** copies the interaction colors, selection, mark, tabs, row and tool treatments. A linked color follows the destination palette. Choose **Plain** in Classic to remove effects. In Automatic, choose the side first. You can borrow effects from either light or dark designs.
- **Colors** gives you 16 controls, including syntax, caret and selection. Click a heading, keyword, string or math result in the sample to select its color. **Reset color** restores that role’s original value.
- **Surfaces** lets you change Navigation, Page, Writing, Code, Math and Image independently. Start with Inherit, Tint, Inverse or Custom. Under Advanced, choose a palette color or enter a hex value. Inherit reconnects the parent color. Reset restores the saved design, including its local overrides.
- **Writing** sets the theme’s Markdown face. An explicit choice under Markdown takes precedence. Use System there to follow the theme.
- **Canvas** changes the background, intensity, ornaments and twinkle. **Shuffle** changes pattern or ornament positions. Minimal layout and reduced transparency hide the wallpaper.
- **Shapes** changes block edges, headers, controls, the sidebar and tabs. Try Joined or Underline tabs, then choose how to mark the selected row and enabled tools. Under **State colors → Focus ring**, choose the outline you see when you press Tab. Scratch adjusts its contrast against each control. **Block layout** controls spacing, gap, corners and inactive contrast across themes. These stay in place when you apply, import or mix themes.
- **Transparency** controls the window across all themes. **Reset** restores the defaults, including automatic toolbar and sidebar levels.
- On Mac, the picture picker accepts PNG or JPEG up to 8 MiB, 4,194,304 pixels and 4,096 pixels per side. Scratch keeps a static PNG copy beside the library, scaled to at most 1,920 pixels on the longest edge. The copy must fit in 8 MiB. Scratch keeps it while it belongs to a theme, Previous or any saved look. The original picture stays untouched.
- **Controls → Auto** follows the corner radius and uses sharp corners for square tabs. Choose **Square**, **Soft** or **Round** to override it. **Sidebar → Auto** follows the theme. Choose **Plain**, **Tint**, **Ink** or **Gloss** for an independent finish.
- Open **Appearance** to choose a color mode, set light and dark palettes for automatic switching, or adjust window transparency.
- Open **Saved themes** or click **Save as…**. Give the design a unique name and click **Save theme**. Each library holds up to 24 copies. In Automatic, **Use for light** or **Use for dark** assigns only that side. Choose **More** to rename, replace or remove a copy. Confirm a replacement to update the saved colors and effects. The most recent removal can be undone until another theme operation replaces Previous.
- **Export…** shares the edited appearance as [version 2 JSON](themes/theme-v2.schema.json). Pictures stay local. **Import…** shows a preview before applying a file. In Saved themes, enter a name to keep a separate copy. Applying a version 2 file in Colors keeps the selected theme’s identity. In Automatic, a file for the opposite appearance can be saved as a copy. Scratch also reads legacy palettes and version 1 files.

Scratch renders Tide, Bloom, Silk and Prism with Blood’s shader package. It caches a 72 × 48 map and recolors it when the palette changes. The editor and sample share a texture per window. Grids, dots and ornaments use bounded drawing commands. Twinkle updates at most twice per second, pauses while typing and respects Reduce Motion and the Off animation setting.

## Liquid Glass on Mac

Offscreen previews of the Nightfall demo show the [light workspace](images/blood-ui-light.png), [dark workspace](images/blood-ui-dark.png) and [command palette](images/blood-ui-palette.png). The native desktop backdrop and window buttons appear only in a live Mac window.

Open **Settings → Appearance → Liquid Glass**. On supported Macs it starts on. Try **⇧ ⌘ P** over a colorful document, then press Escape or click outside the palette to dismiss it. **⌘ P**, **⌘ L**, Find, the project switcher, Quick Capture and the new and rename dialogs also float over the workspace.

Blood UI hosts one native macOS glass backdrop behind the toolbar and sidebar. The active tab, menus and floating palettes use Blood UI's Metal glass rendering. Palettes and menus blur the content behind them. Blood UI still handles text, focus, keyboard input and hit testing.

The editor starts opaque. Toolbar and sidebar transparency can be adjusted independently, including setting either to zero. macOS **Reduce Transparency** makes the surfaces solid. Other hosts without the macOS glass capability keep the standard Blood UI appearance.

## Compatibility

Both interfaces use the same library and its exclusive file lock. Quit one before opening the other. The classic interface is available with `./scratch --classic`. Use it for features still tied to the native editor, including rectangular and cross-block selections, per-language fonts, spelling, annotation of pictures embedded in text, and direct manipulation of diagram nodes. The HTTP request pad and local model panels also remain in classic. The two interfaces have different command menus. The keyboard reference in the main README covers classic.

### Working with selections

Select a calculation such as `24 * 4` and open **Selection actions…**. Copy the result, or insert it after the expression in Text or Markdown. Select complete lines in a Text block to split them into a Math block. Undo restores the original block in one step.

In JSON, place the caret on a field or value and choose **Path actions…**. Copy its path, copy the path together with its value, or select the enclosing object. **Check JSON and locate error** takes you to a parse error.

### Writing in Markdown

The active Markdown header offers **Source**, **Live** and **Reading**. In a narrow block, click the current mode to cycle through them or choose one from the block menu. **Writing Focus** expands the active block, keeps the current theme and hides the sidebar while you write. Press **Esc** to return.

Live and Source share the same document, selection and undo history. Live keeps punctuation in the text and gives it zero width until you edit the corresponding span. Select part of a URL and the destination stays visible. Command-click a link to follow it. Click a task box to toggle it without moving your caret. For exact punctuation, including in a long link or a code sample, use Source.

Select text to show the formatting toolbar. Use **Esc** to hide it, or turn off **Selection toolbar** in Markdown settings. The command palette also offers each format. Hold **Control + Command** with **B** for bold, **I** for italic, **S** for strikethrough, **E** for inline code, **K** for a link, or **1** and **2** for headings. Type `*` around a selection for emphasis or paste a web address over a selection to use it as the link label.

Return continues a list or quote, clears the next task box and updates the numbers of following items. Return on an empty item ends it. Tab and Shift-Tab change list indentation.

Pasting spreadsheet rows offers **Convert to table**. On macOS, compatible rich text also offers **Keep formatting** for bold and italic. Choose the conversion or press **Control + Return** to accept. **Esc** keeps the plain text. Undo once to go back to the pasted text and a second time to remove the paste.

In Live, click a table cell to edit it. **Tab** and **Shift-Tab** select adjacent cells. **Return** moves down or adds a row. Press it again on an empty final row to leave the table. Paste a tab-separated range into a cell to grow the table. The table toolbar and command palette let you insert, delete, move, widen, narrow and align columns. Widening a column adds dashes to its Markdown separator. If a table doesn't fit, its source stays editable. Use **Source** for literal changes to pipes and alignment markers.

Choose **CSV block** or **Open in Folio** to create an editable copy beside the original. **Chart** makes a linked Folio chart. Use a single table in the block with a named numeric column. Undo removes the chart and restores the original block name.

In a closed code fence, click the language to change it. The numbered list icon toggles line numbers. The return arrow switches between wrapping and horizontal scrolling. The overlapping pages copy the code inside the fence. **Extract** copies it into a new block in the matching language. In prose, search for **Insert snippet** in the command palette to bring another block into the note. Fold and display controls affect only the current editor.

Open **Outline** to jump to headings or fold a section. Drag a heading beside a sibling to move its contents, including its subheadings. In Live, the move-line shortcuts **Option-Up** and **Option-Down** move a whole section when the caret is on its heading. The command palette also offers **Move section up**, **Move section down** and **Copy heading link**. A jump to hidden text reopens its parent sections.

Type `[[` for note suggestions, `[[#` for this note’s headings or `[[Note#` to choose a heading or named block in another note. Accept with Tab or Return. Command-click a link to follow it. Block names take priority over headings. Use unique headings for links.

Start an empty line with `/` in Live to insert a heading, checklist, table, code snippet, picture, callout, equation or Mermaid diagram. Type to filter, use the arrows to move, and press **Return** or **Tab** to accept. **Esc** leaves the text alone. **Collect tasks** copies open tasks from the current note. **Ask an agent** opens the composer for review.

Name another block to use it in a report. Choose **Live calculation** or type `{{@total}}` for a Math value or `{{@sales.amount}}` for a JSON field. Bare names such as `@total` work in prose too. Move the caret inside a value to edit its source. Code and link destinations stay literal.

Command-click a rendered value or search the palette for **Trace**. In the Field Notes demo, trace `@picks` to see the formula and the rolls behind it. Choose a number, enter a new value and press **Return** to apply it. **Esc** cancels an edit or closes the sheet. Direct edits are available for simple JSON tables with matching columns, up to 64 rows and four columns. Use **Page Up** and **Page Down** to move between groups of eight rows.

Put `{{table @sales}}` or `{{chart @sales}}` on a line by itself to preview a named CSV, JSON or Markdown table. The preview shows the first six rows and up to four table columns. The chart plots the last numeric column and leaves missing values blank. It uses the first column for labels when available. Edit the named block to update the report. For larger plots with a field selector, use **Chart** on an editable table.

Use `==highlight==` for emphasis, `> [!NOTE]` or `> [!WARNING]` above quoted text for a callout, and `[^1]` with a matching `[^1]:` definition for a footnote. Put `<details>`, `<summary>Title</summary>` and `</details>` on their own lines to make a collapsible section. Reading shows the expanded contents.

To practice recall, put each question in a summary and its answer inside the disclosure. Choose **Hide answers** in the command palette, then **Reveal next** in the footer. These folds belong to the current editor view.

In Reading, drag to select rendered text, double-click a word or triple-click a paragraph. Shift-click extends the selection. **⌘ A** selects the preview, **⌘ C** copies plain text and **Esc** clears the selection. Tables copy as tab-separated text.

Markdown shows local and embedded pictures in place while editing and reading. Click an image or move the caret into its line to edit the Markdown link. Pasting an image into Markdown inserts a local link at the selection. Remote pictures remain links and are never downloaded automatically. Choose the body font, size and column width under **Settings → Markdown**. Source and fenced code use your code font. Other source blocks show attachments below the text.

### Sharing Markdown

Choose **Copy open tasks…** to review the unfinished tasks in the current Markdown block. The preview leaves out checked items, code examples and attachments. Confirm the list to copy it or press **Esc** to cancel.

Choose **Copy or export…** in the block menu or search the command palette for **Share**. **Copy Markdown** preserves the original block source. The other commands take a static snapshot of the visible values, including the contents of folded sections. Opening the result needs no connection to Scratch.

- **Export resolved Markdown** saves a `.md` file with current values, compact table previews and a text representation of charts.
- **Export self-contained HTML** includes styles, chart bars and embedded pictures. Remote images stay links. Mermaid and math are preserved as code. macOS can embed pictures from the local library. On Linux, HTML uses placeholders for these pictures, and resolved Markdown reports missing assets before writing.
- On macOS, **Copy rich text** supplies HTML, RTF and plain text. **Copy section as image** copies a Retina PNG of the section at the editor caret, including its subsections. Introductory prose ends at the first heading. A block without sections copies as one image. For long sections, use **Export PDF** to get a paginated document with selectable text.
- On macOS, pasting web content can offer **Keep formatting** for headings, links, emphasis, lists, quotes and code. Scratch reads the clipboard without loading the page. It decodes HTML characters and keeps indentation in code copied from syntax-highlighted examples. Scratch only offers the HTML conversion when the visible text agrees with the plain text after whitespace normalization. Undo returns to the plain text.

Open the [Field Notes demo](../Demos/Field%20Notes/December.json) in an isolated demo library from the repository root. This command opens a writable copy in a temporary folder.

```sh
demo=$(mktemp -d)
cp "Demos/Field Notes/December.json" "$demo/December.json"
SCRATCH_FILE="$demo/December.json" ./scratch --blood-ui --look "Glitter ’08"
```

Change a `Keepers` value in the JSON block. The Math total and both reports in the Markdown block update together. Compare Live and Reading, then try copying the contact sheet as an image.

### Reference column

Press **F6** to search the reference beside your note. **Return** and **Shift Return** cycle through matching lines. **Copy with source** copies the passage and citation. To insert it, place the caret in Text or Markdown and choose **Quote**, or press **⌘ Return** in the search field. Press **F6** again to return to writing. This search shows up to 256 matches and skips lines longer than 2 KiB and blocks larger than 64 KiB.

Quotes are snapshots. While the reference stays open, Scratch can compare the latest quote with a changed line in the same source block. Choose **Review quote**, then **Keep original** or **Update quote**. Scratch leaves your note alone if it cannot identify the passage or if you edited the quoted wording.

The reference column shows a read-only excerpt and has a Copy action. Its rendering is simpler than a full block. Some Folio typography, rotation and shadow effects differ. Search shows up to 1,000 results with the total match count. Agent operations that depend on unavailable views return an error.

## Implementation and verification

The package pins `ui` and `ui.desktop` in package.lock. The app is written in Blood. Blood UI supplies the macOS window, Metal renderer, input routing, accessibility tree and shared document fields. Blood calls system frameworks for desktop integration, pasteboards, image decoding, drawing and other OS services.

On macOS, [`bui_windows.blood`](../src/ui/windows/bui_windows.blood) keeps one `Bui` for each window. What belongs to the whole app, such as settings, the note list, projects and agents, is in a `BShare` that moves to the window about to act. Other windows save their notes first. Every note has one owner, and opening, agents and captures check for it. One event loop serves all windows. It waits on one of them and polls the rest. Tabs move in memory as a `BTabLoad`, whether the move comes from a menu or [a drag](../src/ui/windows/bui_windows_drag.blood). Open windows are listed in `.windows` beside the library. The menu bar and the drag preview are in [`windows.m`](../src/macos/windows.m).

The root scene in [`bui_shell.blood`](../src/ui/shell/bui_shell.blood) declares views. [`bui_host.blood`](../src/ui/shell/bui_host.blood) drains actions between events, synchronizes document changes, then presents a frame. A pending focus change settles before the next key in the same event batch. Failed writes and disk conflicts stay visible. Ordinary saves stay silent.

During a macOS resize drag, [`bui_resize.blood`](../src/ui/shell/bui_resize.blood) uses Blood UI’s `poll_live` callback to rebuild and present the scene at each new size. This lets tiles, Folio and panel layouts respond inside the macOS tracking loop. The outer loop handles file operations and refreshes image assets once the drag settles. A wide sidebar temporarily narrows to leave room for the editor and returns to its preferred width when space permits.

```sh
blood check
blood test
blood lint
blood build --release -o scratch
./scratch --ui-stress
./scratch --ui-stress --scratchpad
./scratch --ui-stress --themes
./scratch --ui-stress --gallery
SCRATCH_FILE="$demo/Studio.json" ./scratch --blood-ui --snapshot "$demo/theme.png" --look "Blingee Gold"
SCRATCH_FILE="$demo/Studio.json" ./scratch --blood-ui --snapshot "$demo/preview.png"
```

Use `--ui-stress --themes` for 30 warm resize samples per gallery look with 200 blocks and 5,003 notes. Use `--ui-stress --gallery` to measure text-size, canvas and transparency drags in Adjust, the Appearance pages including the inactive theme editor and a generated 1,920 × 1,080 photo under the same load. For snapshots, `--look` accepts a gallery name or a path such as `docs/themes/junction-day.json`. The choice affects only the offscreen window. Append `--studio` to capture its gallery. Use `--settings "Block layout"` in place of `--look` to capture a settings section by name. Use `--settings "Themes"` or `--settings "Saved themes"` for the galleries. With Automatic enabled, use `--settings "Canvas" --other` to preview the inactive theme. Use `--adjust "Markdown"` for the inspector. Append `--compact` to capture the 480 pt layout.

The snapshot command needs a fresh PNG filename. It renders offscreen without registering shortcuts or listening for agent connections. It cannot show the macOS title bar controls. Check those in a real window with the sidebar open and closed. The UI stress command posts resize events through the same live callback in a headless window with 5,003 note names. It measures initial layout and 30 warm resize samples for short notes, 200 blocks and an 8,000-line block. Times include event handling, scene work and submission, and exclude physical display latency. The tab drag samples cover moves within a strip, over the desktop and over another window. They leave out the native preview window.

On macOS, drag the empty space after **+** quickly up and down, then stop with the mouse button held. The same point on the header should stay under the pointer without bouncing. Release and immediately drag a tab across two neighbors, dropping it slightly below the strip. The tabs should reorder while the window stays put. Double-click the empty space to check the system title bar action. Drag a tab onto the desktop, back into the first window, and into a window partly covered by another. Try **Window → Fill** as well. Use a physical pointer for the movement check, since events sent directly to the app can miss WindowServer dragging.
