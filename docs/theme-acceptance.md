# Theme acceptance plan

Use this plan to check [Theme primitives](./theme-primitives.md) in the Blood UI.

## Current implementation notes

- Compare SplitSquare with a plain divider at the same sidebar width. Long names should truncate in the same place. Check that the favorite button stays put, that dragging the edge still works and that the square follows the selected note.
- Set a distinctive focus border in Shapes and press Tab. Check for one two-point inset ring on the control, including a selected note and a control whose visible face is smaller than its hit area. Check contrast against the local fill. Clicking a button should remove the keyboard ring.
- For Joined tabs, zoom in on the solid area above and below the title and the two inside corners. The fill should be uniform. A diagonal hairline or vertical stripes indicate antialiasing on shared triangle edges. Keep antialiasing on the outer contour.

## Check the design fixtures

Run from the repository root. This checks the file structure and byte budget. The importer also checks the semantic rules in [Exchange and migration](theme-primitives.md#exchange-and-migration).

```sh
uv run --no-project --with jsonschema python - <<'PY'
import json
from pathlib import Path
from jsonschema import Draft202012Validator

root = Path("docs/themes")
schema = json.loads((root / "theme-v2.schema.json").read_text())
Draft202012Validator.check_schema(schema)
validator = Draft202012Validator(schema)
for name in ("junction-day", "junction-night", "darkroom"):
    data = (root / (name + ".json")).read_bytes()
    assert len(data) <= 8192, name
    validator.validate(json.loads(data))
    print(name, len(data), "bytes")
PY
```

## Record the baseline first

Build from the commit before any theme work and keep the pictures.

```sh
tools/blood-queue build --release -o scratch
demo=$(mktemp -d)
umbra=$(mktemp -d)
shots=$(mktemp -d)
cp -R Demos/Projects/. "$demo/"
cp -R Demos/Umbra/. "$umbra/"
for theme in Marker Nocturne Galley; do
  SCRATCH_FILE="$demo/Studio.json" ./scratch --blood-ui --snapshot "$shots/before-$theme.png" --look "$theme"
  SCRATCH_FILE="$umbra/Observatory.json" ./scratch --blood-ui --snapshot "$shots/before-image-$theme.png" --look "$theme"
done
```

Repeated snapshots of both demos gave identical files on one Mac. Record the commit and macOS version. Use the same machine, scale, fonts and library copies for both builds. Each snapshot needs a new filename.

These snapshots show a focused window at 1100 × 740 points. Check hover, an inactive window and the title bar buttons live.

## Keep the core themes unchanged

Move Marker, Nocturne and Galley onto the new primitives before adding anything else. Take the same pictures as `after-` files and compare each pair.

**Pass** when every pair is identical. Use `cmp` first. If PNG encodings differ, compare decoded pixels and report any differences. Keep the baseline intact. Review any intentional accessibility fixes separately from the parity refactor.

Use the [core theme boards](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/PaM) to check hover, inactive windows, enabled tools and keyboard focus.

Then change the accent in each theme. Today an accent edit can turn off the theme's own row, mark and tool styling. Repeat with a keyword edit as a control. **Pass** when only the edited color and the inks that depend on it change.

## Load the new themes as data

| Draft file | Studies |
| --- | --- |
| [Junction Day](./themes/junction-day.json) | [Writing](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa13/a2NJZ), [compact](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa13/a2NK0), [code](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa13/a2NK1) |
| [Junction Night](./themes/junction-night.json) | [Writing](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa13/a2OD8), [compact](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa13/a2OLK), [code](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa13/a2OQK) |
| [Darkroom](./themes/darkroom.json) | [Photo and writing](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa14/a2O5U) |

Use the same binary for each fixture. Compare the gallery entry with the file. For a persistence check, import the file into the copied library in a live window, apply it as a fixed appearance and quit. Then capture the saved appearance without `--look`.

```sh
for theme in junction-day junction-night darkroom; do
  SCRATCH_FILE="$demo/Studio.json" ./scratch --blood-ui --snapshot "$shots/$theme.png" --look "docs/themes/$theme.json"
done
SCRATCH_FILE="$umbra/Observatory.json" ./scratch --blood-ui --snapshot "$shots/photo.png" --look Darkroom
SCRATCH_FILE="$demo/Studio.json" ./scratch --blood-ui --snapshot "$shots/reopened.png"
```

**Pass** when each theme loads without a rebuild and looks the same after you save it under another name. Drawing code must never test for a theme's name.

The boards are larger than a snapshot, so don't overlay them. With the same user settings and typeface, text, rows and click targets must sit where they do in Marker. Marks and edges paint inside that layout.

Use the Umbra library for Darkroom. Keep today's picture margin, though the study draws a wider one. **Pass** when the margin is exactly `#767676`, whether or not the block is active, and the picture matches its pixels under Marker away from the corners and controls.

## Check contrast where it is drawn

Normal text needs 4.5:1. Marks, focus rings, carets and other essential indicators need 3:1. Measure the final colors after dimming, selection and transparency. These checks are the most likely to fail.

1. **Inverse blocks.** `bui_lift` looks for one ink that works on both the window and the block. Junction Day's cream page and navy code have no such ink. Resolve text, muted text, links, errors, syntax, selection and caret for each surface.
2. **Inactive blocks.** Under the current fade, mixing 22% cream into Junction Day's navy would drop keyword contrast from 6.65:1 to 3.33:1. At 40% inactive contrast it would reach 1.08:1. Keep the fill solid while the frame and secondary tools soften.
3. **Darkroom's selected note.** The red bar is 1.6:1 against the sidebar and can't show selection alone. The draft's `#FF5A45` mark is 4.0:1 on the bar, so it must always appear.
4. **Darkroom's quiet red.** `#BC6354` passes on the window at 4.8:1 and misses on writing blocks at 4.3:1. `#CC6C5C` reaches 5.0:1 there.
5. **Junction's square.** Vermilion is 3.5:1 on cream and 2.7:1 on the pale blue sidebar. Keep the square on cream by day.

If Scratch repairs a color, the test output must list the authored and final values.

## Check states without color

Capture selected, focused, enabled, hovered, disabled and inactive states. Include a selected row with focus and an enabled tool under the pointer. Then view gray copies.

```sh
sips --matchTo "/System/Library/ColorSync/Profiles/Generic Gray Profile.icc" "$shots/junction-day.png" --out "$shots/junction-day-gray.png"
```

**Pass** when someone who hasn't seen the theme can name the selected note, active tab, focused control and enabled tool. An error needs an icon or words, especially in Darkroom, where the whole interface is red.

## Protect saved themes

- Export, import and export again. Both canonical exports must match, including the nine hidden palette slots and the original authored values before contrast repair.
- Reject an unknown mark before Apply. Preserve an unknown `extensions` entry across save, quit, reopen and export. For an unsupported version, a duplicate key, an invalid preset, a 24-entry palette, an out-of-range channel, or a file larger than 8,192 bytes, leave the library and undo state untouched.
- Load libraries and theme files from before this work. Their pictures must match the old build.
- Mix colors and marks from different themes. Inks must resolve again on the new surfaces.
- Assign Junction Day and Night to Automatic, then edit Night during the day. Preview and export Night without changing the live Day window. Switch macOS appearance mid-edit, cancel, then repeat and commit. Check both slots in two windows after relaunch. On Linux check the dark slot and each fixed design.
- Mix Details, change a keyword, then undo the mix. Keep the keyword edit. Rename a saved theme, remove it, undo removal and verify its identity, edits and assignments. Try a 25th saved copy and check for zero partial writes.

## Decide what the studies leave open

Where the main spec is silent, keep today's core behavior.

- **Divider.** Draw straight through if the selected row scrolls out of view or its project closes. Hide the divider with the sidebar. The square never follows the caret.
- **Compact layout.** Junction moves the square to the active tab. Darkroom has no compact study. No snapshot option captures the plain editor at 480 points, so check it live. `--adjust "Markdown" --compact` includes the inspector.
- **Other views.** Check focus rings, tab overflow and dragging, floating blocks, Folio, agents, menus, errors and increased contrast against the state and geometry rules. Verify legacy behavior for views outside the proposal.

## Finish

Run the focused suites while working.

```sh
tools/blood-queue test src/appearance/theme_{exchange,styles}_tests.blood \
  src/ui/settings/bui_{core,settings,studio,studio_style,surfaces}_tests.blood \
  src/ui/library/bui_library_shapes_tests.blood src/ui/shell/bui_focus_tests.blood
```

Before merging, run `check`, `test`, `lint` and the release build through `tools/blood-queue`. Compare `./scratch --ui-stress --themes` with the baseline build on the same Mac. Explain any consistent slowdown.
