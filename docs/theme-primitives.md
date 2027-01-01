# Theme primitives

**Design contract for Blood UI on macOS and Linux** · [Visual acceptance](theme-acceptance.md) · [Exchange schema](themes/theme-v2.schema.json) · [Current Theme Studio](blood-ui.md#theme-studio)

A user should be able to borrow Junction’s joined tabs, keep Galley’s serif prose and put photographs on Darkroom’s neutral gray. Changing the accent must leave all three choices intact.

**A new theme must ship as data.** Theme names and saved IDs select data. No drawing, measurement, input, preview or accessibility code may inspect a theme name, a core ID, or a palette fingerprint to decide how to render. The catalog and legacy importer may identify designs. Keep Marker and Nocturne as the default pair.

This design covers the editor, its controls and Theme Studio. It does not rename Scratch, change the note format, redesign Classic, install fonts or introduce scripts, shaders, arbitrary paths or a new layout engine. The examples below double as importable version 2 fixtures. The release checks are tracked in the acceptance plan.

## What authors can change

| Control | Choices and behavior |
| --- | --- |
| **Colors** | Keep the 16 existing controls. Show which places use a color. Editing a role updates every reference to it and leaves literal overrides alone. |
| **Surfaces** | Choose Navigation, Page, Writing, Code, Math or Image. Start with Inherit, Tint, Inverse or Custom. Reveal local colors under Advanced. Reset one ink or the whole surface. |
| **Shapes** | Extend the existing tab choices with Joined and Underline. Add a selected row treatment, selection mark and enabled tool treatment. Show the combination on the current palette. |
| **Writing** | Offer a theme default of System, Sans, Serif or Mono. An explicit Markdown face always wins. Keep code fonts, language overrides, UI scale, line height and sizes under user control. |
| **Canvas** | Keep the existing backgrounds, photos, ornaments and motion settings. No new materials in this release. |

Place the controls under **Settings → Appearance**. Selecting a sample element opens the corresponding role on the selected side. Show the parent source, authored value, effective swatch and any contrast adjustment. Changing a local ink creates an override. **Inherit** removes it and reconnects the parent. **Reset** restores the saved design’s baseline, which may itself have a local override.

Use one live sample with navigation, an enabled control, text selection, code, a result and an image. Include a keyboard-operable state selector for active, inactive and error examples. Show selected options with a label or check. Keep focus on the edited control during preview. Escape cancels a draft. One continuous drag commits one edit.

### Reference designs

| Fixture | What the data must express |
| --- | --- |
| [Junction Day](themes/junction-day.json) | Cream page `#FFFAEB`, pale blue navigation `#D5E0F4`, navy code `#182442`, vermilion square `#FF3715`. |
| [Junction Night](themes/junction-night.json) | Same geometry. Midnight page `#15213B`, cream type `#FFF5DB`, slate navigation `#293B5D`, code `#0A1122`, rule `#98B3D9`, square `#FF6139`. |
| [Darkroom](themes/darkroom.json) | Near-black window, red controls, neutral writing and results. An opaque `#767676` image surround gets white tools. A bright bar supplements the dark red selected row. |

The [Paper studies and checks](theme-acceptance.md) define the visual targets. Preserve existing editor behavior where a static study is silent. In particular, opening a theme never moves the user’s blocks into the sample’s tile arrangement.

## One resolver per appearance

Today [BTheme](../src/ui/settings/bui_theme.blood), [BInks](../src/ui/settings/bui_inks.blood) and six syntax colors are resolved for a window. [Personal colors](../src/ui/settings/bui_settings.blood) can clear the core ID, dropping [the built-in treatments](../src/ui/settings/bui_core.blood). Replace that coupling with a declared style and a resolved value for each surface.

1. **Identify the owner.** Resolve the displayed side or the explicit preview side to a catalog ID or saved UUID. Load its baseline palette, finish and style. Apply that owner’s edits by field. A saved copy owns a snapshot, never a pointer to another editable theme.
2. **Resolve colors.** Convert the final 25 palette entries once with the existing Display P3 conversion. Bind named references to these entries. Keep authored values separate from derived screen colors.
3. **Build surfaces in parent order.** Start with the parent’s authored inks, apply the fill recipe, then local inks. Compute the actual backgrounds, including header treatment, active line, selection and inactive appearance. Apply state treatments and contrast rules to those backgrounds.
4. **Publish together.** Use one immutable result for the window or preview. The block frame, header, editor, gutter, selection, syntax, results, tools and media overlays must agree on their surface. Never temporarily mutate the window palette while painting a block.

Cache by owner, edit revision, appearance, relevant layout and accessibility settings, and material revision. Refresh only affected entries on change. An active row, caret move or scroll selects cached values. No per-line contrast search, theme parsing or cache per document block. A writing face change invalidates text measurement and preserves the caret and scroll anchor. Paint-only edits preserve layout, hit targets, undo history and note bytes.

### Which surface wins

Use the same classification at [block layout](../src/ui/blocks/bui_blocks.blood) and [body dispatch](../src/ui/shell/bui_shell.blood). Pick by the block’s language, including while folded, tiled, floating or in preview.

| Surface | Parent or starting fill | Consumers |
| --- | --- | --- |
| Navigation | Window inks on `$side` | Sidebar, tab strip and their controls. Menus use their own raised ground. |
| Page | Window inks on `$raised` | Default block, Text, Plain Text, unknown language and unclassified content. The space between cards uses `$canvas`. |
| Writing (`prose`) | Page | Markdown in Source, Live and Reading. Writing Focus keeps this surface. |
| Code | Page | Other [recognized languages](../src/editor/syntax/languages.blood), including CSV and JSON. Folio, Mermaid and LaTeX switch to Page for rendered previews. |
| Math | Page | Math expressions, results and errors. |
| Image | Page | Standalone Image blocks, including the frame and tools. |

Embedded media and fenced snippets retain the host surface in this release. Preserve authored media colors, diagram fills and photo pixels. Only the surround and app controls change. An image with an explicit custom fill keeps that opaque surround even when inactive. Minimal layout hides decorative edges and wallpaper. Retain necessary backing under text, images and controls.

### Surface recipes and inks

**Inherit** keeps the starting fill. **Tint** mixes 12% of the parent accent into it using the existing sRGB mix. **Inverse** swaps the starting fill and primary text. **Custom** requires an explicit fill. The remaining inks inherit independently. A change away from Custom removes its local fill. Resetting the surface clears the current edit for the whole surface.

For example, this fragment gives code its own dark background while keeping the user’s caret color.

```json
{
  "mode": "Custom",
  "inks": {
    "fill": "#182442",
    "text": "#FFFAEB",
    "caret": "$cursor",
    "keyword": "#FF8A6E",
    "comment": "#ACB9D2"
  }
}
```

Each surface resolves the following groups. Missing values inherit the parent’s overrides. Derive any remaining defaults from the local inks.

- **Base** uses text, muted, border and accent from `$text`, `$muted`, `$stroke` and `$accent`. Rule follows border and mark follows accent unless set. Content uses the host’s text. Keep `$code` available as an explicit binding.
- **Editing** uses `$cursor`, `$selection` and `$onSelection`. An absent current-line fill is transparent. A selected run uses selected text over the selection, including syntax. Find, diagnostics and keyboard focus retain a distinct outline or underline where they overlap selection.
- **Content** uses the six [token roles](../src/ui/editor/bui_editor_draw.blood) in their existing order. Link follows accent, quote follows muted, and wash follows the existing Markdown treatment. Result, error, warning and checked text start from `$positive`, `$negative`, `$warning` and `$checked`. Keep the lexer unchanged.

`style.selection` defaults to Solid. Paint the full selection fill while focused and mix it 55% into the local ground when unfocused. Wash retains the legacy overlay at 28% focused and 14% unfocused. Check text and caret against the composited result. Keep a readable selected token's syntax color under Wash.

Apply inactive contrast to the surface’s own fill. Preserve the current mix toward the canvas for inherited cards. On a custom or inverse surface, keep the fill and soften the frame and secondary tools instead. Code must stay dark when a cream writing block takes focus.

## Interaction and geometry

Resolve state locally. A selected note, a toggled tool, a keyboard focus ring and selected text can coexist. A tool can be available without being toggled on. Apply the following layers in order. A field omitted by a layer keeps its prior value.

| Layer | Rule |
| --- | --- |
| Ground | Use the local surface for the control, including the block header. Check both gradient endpoints. |
| Persistent state | Apply `row` to the current note, `command` to the highlighted action, `tab` to the open tab, `tool` to a toggled control and `check` to completed tasks. Rows and commands default to `$active` and `$onActive`. Tabs open onto Page. Checks use checked ink and a tick. |
| Window | A background window retains selection and its shape. Apply `rowInactive` or `commandInactive` over the active values. Default to mixing the selected fill 45% toward the host. Hide the caret and focus ring. |
| Pointer | Pressed wins over hover. Mix text into the current fill at 14% or 7% respectively, then apply the corresponding sparse `pressed` or `hover` inks. Preserve the selected mark and toggle shape. A disabled control suppresses pointer feedback and uses muted ink. |
| Keyboard | Focus adds an inset ring using `focus.border` or local accent. Preserve the underlying choice. A lifted tab or block gets an opaque floating surface. Show a separate drop target. |
| Feedback | Keep diagnostics visible across selection and hover. Pair errors with a glyph or message. Never use the caret or red alone to convey failure. |

State inks are local to the named component. Apply only the roles it paints. Keep unused roles through a round trip. Preserve existing native focus behavior and pointer routing. A mark, rule or curved corner has no hit target or accessibility node of its own.

During migration, capture the stock interaction values from the existing helpers, including hover and disabled treatments. For example, Galley uses an ivory row with a blue mark in the sidebar and reverses those colors for a selected command. The two scopes must stay independent. A two-color Caret icon uses `text` for its stroke and `mark` for its detail, defaulting to the stroke when no detail is specified. For a completed task, `check.fill` and `check.mark` set the box and tick. Use Solid for the three core themes and Wash for the legacy translucent selection.

### A small set of tested shapes

- **Rows** use Fill or Inset. Inset adds a one-point inner keyline. **Marks** are None, Slash, Bar, Dot or SplitSquare. A row without a mark still changes weight and fill. Use a leading inset for simple marks. Command rows use a simple inset mark, with Slash as the fallback for SplitSquare.
- **SplitSquare** paints two straight parallel rules on the sidebar boundary. Replace one selected row’s segment with a fixed pair of bends around a tilted square. Paint the backing in the selected row’s fill. Clip to the visible list. Draw straight through when the row is hidden, collapsed or partially clipped. Never move the bend with the text caret. Keep the resize target and cursor independent.
- **Joined** draws the strip rule and the selected tab outline as one stroke with fixed curved ends and a stretchable middle. Erase the lower edge inside the active tab. Stop at the divider, clip at the strip viewport and use Underline when a tab is too short for both ends, during drag or when the joint would cross a split. Keep the other [tab styles](../src/ui/library/bui_library_tabs.blood).
- **Compact** follows existing sidebar visibility. When the sidebar is absent, move the SplitSquare symbol into the active tab’s icon slot. If no slot fits, use Underline. No extra row, reserved gutter or forced minimum window width. With the sidebar present but too little space for the bend, use a Bar.
- **Tools** use Fill, Outline or Underline for the on state. Default to accent fill with contrasting text, or a one-point border or two-point rule in accent on the existing ground. Honor the existing control curvature setting.

Draw in logical points, snap rules to device pixels, and reuse fixed end pieces. The geometry must work with zero corner radius, long or clipped titles, reordered tabs, empty lists, nested tiles and a hidden sidebar. No shape may change row measurement, overlap a label or affect the scroll extent.

### Readability

Measure final composited colors in linear sRGB. Target at least **4.5:1** for text, including muted labels, syntax and selected text, and **3:1** for required marks, focus rings and carets against each touching background. Decorative rules may recede. Check the actual host rather than forcing one foreground to pass against unrelated grounds.

1. Keep passing values. For failures try mixing toward black and white in 5% sRGB steps, choosing the smallest passing change. Break ties toward the higher contrast. Test the same candidate against every ground it must span.
2. When no single ink passes, resolve separate inks for normal and selected runs, or give the control an opaque local backing. For unknown wallpaper or glass content use a solid backing where needed. Recheck after compositing. Never tint photo pixels.
3. Keep authored colors intact. Show automatic repairs and measured ratios in the preview, including repairs to mixed or imported styles. Increased contrast uses solid grounds and stronger outlines. Retain visible marks in grayscale. Respect reduced motion and reduced transparency.

A low-contrast selection fill needs a separate passing indicator. When no mark is requested, add an inset keyline if the fill alone fails. In Darkroom, keep the deep red row and add the brighter bar. On Junction Day the square must sit entirely on cream. On Night it sits on the midnight page color.

## Theme Studio and persistence

### Mixing and undo

Resolve the source and destination independently before copying. Copy declarations, including references, then resolve against the destination. Never copy cached or repaired colors. Preview the result with the destination’s actual text, focus and selection states.

| Choice | Replace | Keep |
| --- | --- | --- |
| Everything | Use today’s whole-theme assignment | Other Automatic slot and global preferences |
| Colors | All 25 palette entries | Destination ID, preset, local overrides, shapes and effects |
| Effects | Canvas, ornaments and shapes, including mark, row and tool recipes | Palette, surface and state inks, writing face |
| Surfaces | All surface recipes and their local inks | Palette, shapes, state overrides and face |
| Details | Mark, row, selection and tool recipes, tab style and state inks | Other finish fields, palette, surfaces and face |

Keep current tone restrictions on Colors and whole-theme assignment. Allow cross-tone Surfaces, Details and Effects with contrast preview. For example, mixing Junction Details into Galley binds `$solid` to Galley. A literal ink stays literal subject to display-time repair. Plain resets only Effects. Partial mixes keep the target’s face and extensions. Keep layout, gap, inactive contrast and transparency across all choices.

Store edits against the [owning design](../src/ui/settings/bui_theme_memory.blood), including when two designs share the same Light or Dark preset. Preserve both slots across system switches, relaunch, renames and other windows. Follow the [alternate-side preview](../src/ui/settings/bui_theme_editor.blood) for draft, reset, import, export and Save as. Only the preview changes when editing the other side. A commit updates every window displaying that owner. Cancel restores the pre-edit state.

A partial action records the owner ID, changed fields and their prior declarations, including absence. Undo restores only those fields, even after an OS appearance change. An overlapping edit invalidates that inverse. Unrelated edits survive. Include styles in Previous, displaced and paired backups, saved copies, comparison, normalization and recovery. Keep the 24-copy limit, photo ownership rules and existing rename and deletion semantics.

### Exchange and migration

The [version 2 schema](themes/theme-v2.schema.json) describes **one appearance per file**. Each example is a complete file. The schema validates shape. The importer also checks byte limits, duplicate keys, ownership and the preset registry.

**Import** previews the file independently of local edits. From Saved themes, Save as creates a new UUID and baseline and leaves both assignments intact. From Colors, Apply replaces the edited owner’s declarations in one undoable edit. Preserve its identity and rebase the palette on its existing preset as in Colors mixing. In Automatic require the file’s preset to match the chosen side’s tone. A mismatch offers Save as. Never infer the side from a code block or image fill.

- Keep `preset` as a known non-System palette base and `colors` as exactly 25 unsigned 48-bit Display P3 values in [scheme order](../src/appearance/schemes.blood). These preserve the nine slots that Studio currently hides. A style ink accepts the same integer, opaque sRGB `#RRGGBB` or a case-sensitive `$role` from the schema, listed in palette order. References point only to base palette entries, so cycles are impossible.
- Export the effective authored declarations after merging the design baseline and edits. Include `finish` and `style` even if empty. Never depend on a local UUID, filename or gallery entry to reconstruct the style. Missing fields use [Finish defaults](../src/appearance/looks.blood), inherited surfaces, no state overrides, None mark, Fill rows and tools, and System writing. Export photos as Plain. Exclude local IDs, paths, global layout, transparency and undo data.
- Preserve the [existing import preview](../src/ui/settings/bui_settings_colors.blood), regular-file and 8,192-byte limit. Validate before mutation. Reject duplicate keys, invalid values, unrecognized fields outside `extensions`, unknown marks and future versions with a field-specific reason. Preserve bounded `extensions` values without interpretation through import, save and export. Never replace unknown data with defaults. On cancellation or failure keep the current theme, slots and Previous untouched. Use deterministic serialization and atomic writes. Check size before export.
- Keep version 0 and unversioned palette imports on their existing path, preserving the applicable styling. Version 1 keeps its finish and gains the legacy rendering defaults. Preserve the existing treatment of personal palettes that already lost core styling. Capture their effective appearance once, then keep the style independent of subsequent color edits. Never write settings just because a library was opened.
- Persist added declarations under a versioned top-level `theme_styles` settings member keyed by owner ID. Include copies for saved baselines, edits and inverses as needed. Retain legacy palette and finish projections for older clients, including a Default fallback for unsupported tab shapes. The [settings writer](../src/appearance/settings.blood) preserves unknown top-level members. Validate against existing owners and preset on reload, ignore orphaned records and preserve an unsupported member verbatim. Block destructive style saves if it cannot be understood. Preflight the existing 1 MiB settings limit before committing. Classic uses the legacy projection only.

## Delivery order

1. **Freeze the baseline.** Capture the [core screens and states](theme-acceptance.md). Encode Marker’s chisel and filled tools, Nocturne’s outline, Galley’s inset row, command highlight, underline and serif default as data. Remove core switches from controls, Markdown, menus, thumbnails and settings samples. A syntax-only edit and a navigation edit must both retain each design’s character.
2. **Resolve surfaces and states.** Pass the same result through the [card and header](../src/ui/blocks/bui_blocks.blood), [editor](../src/ui/editor/bui_editor_draw.blood), previews, floating windows and tiles. Check adjacent light and dark grounds, focused and inactive, including selection across syntax tokens.
3. **Add the two new tab treatments and marks.** Exercise long lists, sidebar collapse, drag and split layouts. Render all three fixture files through the same resolver used by saved themes.
4. **Expose and persist.** Wire Studio edits, projection, Mixing, undo and exchange. Test malformed input, round trips, old libraries and multiwindow Automatic mode. The [acceptance plan](theme-acceptance.md) is the release gate. No new default, native theme engine or font-size migration is part of this work.
