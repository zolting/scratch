# Folio components

Build an interface inside a Folio note: cards, grids, sliders, buttons and your own reusable parts. Everything is text, and every control edits a `::let` or `::pick` line you can see. Open [Studio](../../Demos/Folio/Studio.folio) for a complete example.

```text
::data
::let guests = 24 from 8..48
::let price = 35
::end

::ui gap=16
card pad=20 radius=16
  title | {{guests}} guests
  slider bind=guests | Guests
  metric | {{guests * price | usd}}
::end
```

Put declarations and Markdown pipe tables in a `::data` region to omit them from the visible page. End each region with `::end`. Outside that region, ranged values and choices also get their standard text controls.

For an example with default styling, see [Press](../../Demos/Next/Press.folio). Cards use the active Scratch theme. Sliders and switches fill the available width in a stack. Default metrics in one grid row share a type size so their captions align. Use an explicit `size` for a metric that should stand apart.

See [graphics](graphics.md) for plots, layers and drawing, and [libraries](libraries.md) for `::use` and the built-in components.

## Writing a layout

- `::ui` starts an interface and `::end` closes it. Both sit at the start of a line.
- Each line is `kind key=value key=value | Text`. Everything after the first `|` is text.
- Indent by two spaces to put an element inside the one above. The first level is not indented.
- `{{expression}}` works in text and in style values. Expressions are the same as elsewhere in Folio, including `| usd`.
- Write `\n` in text for a new line and `\{{` for literal braces. Lines starting with `//` are notes to yourself.

| Elements | Use |
| --- | --- |
| `stack` `row` `grid` `card` | Hold other elements |
| `text` `title` `caption` `badge` | Words |
| `metric` | A large figure. Add a caption with `42\nGuests` |
| `progress` | A bar, with `value` from 0 to 1 |
| `divider` `spacer` | A line, or space between things |
| `button` `toggle` `input` `slider` | Change a value on the page |

## Controls

| Control | Example | Changes |
| --- | --- | --- |
| `button` | `button set=size value="M" \| Medium` | Sets the value. `value` can be a calculation such as `guests + 1` |
| `toggle` | `toggle bind=friends \| Friends rate` | Switches between true and false |
| `input` | `input bind=host \| Name` | Text or a number. The label shows while it is empty |
| `slider` | `slider bind=guests \| Guests` | A whole number. The value needs a range, as in `24 from 8..48` |

A control changes only its value on that line. It respects the choices, range and type written there. It can't overwrite a calculation. A button is inactive when it would change nothing or step past the end of a range.

Give a `dot` a [draggable coordinate](graphics.md#draggable-points) using `dragx` or `dragy`. A chart can have several such points, each bound to a different input.

Add `scrub=phase` to a `plot`, `canvas`, `progress` or `metric` to set a ranged variable by dragging horizontally. The left edge maps to the minimum and the right edge to the maximum. A plot excludes the axis margins. Keep the horizontal scale and the range of the variable in sync. See [Tape](../../Demos/Next/Tape.folio).

## Style

| Keys | Values |
| --- | --- |
| `gap` `pad` `radius` | 0 to 96 |
| `size` | 8 to 96 |
| `weight` | `regular` `medium` `semibold` `bold`, or 100 to 900 |
| `bg` `color` `border` | `accent` `muted` `surface` `text` `positive` `clear`, or `#rgb` / `#rrggbb` |
| `align` | `start` `center` `end` `stretch` |
| `columns` | 1 to 12 |
| `min` `width` `height` | 0 to 1600. `min` is the narrowest an item gets before the layout wraps |
| `grow` | Share of the spare width, 0 to 100 |

Numbers outside a range are moved to its nearest end. Prefer color names to hex values because they follow the theme.

Name a set of styles once and reuse it. Later names win over earlier ones, and an element's own keys win over both.

```text
::style panel bg=surface pad=20 radius=16
::style loud weight=bold color=accent

::ui
card style=panel,loud pad=28
  text | Hello
::end
```

## Conditions and loops

```text
when left >= goal
  badge color=positive | Funded
else
  caption | {{goal - left | usd}} to go

for person, n in @cast[scene=2]
  text | {{n}}. {{person.name}}
else
  caption | Nobody is in this scene.
```

`for` repeats over rows, one column such as `@cast.name`, or a range such as `1..5`. The optional second name counts from 1. `else` after a loop shows when there is nothing to repeat.

## Your own components

Define a component anywhere in the same note, outside `::ui`.

```text
::component figure label amount tone="text"
card pad=16
  caption | {{label}}
  metric color={{tone}} | {{amount | usd}}
  slot
::end

::ui
use figure label="Income" amount=(guests * price)
::end
```

A value ends at a space, so put parentheses around a calculation that has spaces.

- List the parameters after the name. One with `=` has a default. Leave the list out to accept any argument.
- Arguments are expressions, so text needs quotes. You can pass rows: `rows=@cast[scene=2]`.
- `slot` shows the lines nested under `use`. Lines nested under `slot` show when there are none.
- Inside a component, a parameter hides a page value of the same name. Nested `slot` lines keep the names from where you wrote them.
- To reuse a control, pass the name of the value as text: `button set={{field}} value=choice | {{choice}}`.

## Limits

Components don't run scripts, load URLs or read files. Text from your data is shown as written and never becomes layout or style. An interface can have 512 elements, 200 repeats per loop, 32 levels of nesting and 128 KB of text and style. A mistake is reported with its line number, and the rest still appears.

## For the app

[folio_component.blood](../../src/folio/components/folio_component.blood) is pure and returns the tree described in [folio_ui.blood](../../src/folio/components/folio_ui.blood).

| Function | Purpose |
| --- | --- |
| `folio_component(doc, index, bindings, line)` | Compile the `::ui` at a one-based line. Node 0 is an implicit stack. The page fills in `row` |
| `folio_component_end(lines, line)` | Last line of a `::ui` or `::component` region, including one with no `::end` |
| `folio_component_answer(action, text)` | Typed text to a `replace` action, or none if it doesn't fit |
| `folio_component_slide(action, position)` | Slider position from 0 to 1 to a `replace` action |

Buttons and toggles carry a finished `replace` action. Inputs and sliders carry an `input` action, which one of the last two functions completes. An `input` node's text is its current value, and the action's label is its placeholder.
