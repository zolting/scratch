# Folio graphics

Overlays, gradients, shadows, scoped themes, drawings and plots inside `::ui`. This builds on [Folio components](FOLIO-COMPONENTS.md): every key takes `{{expressions}}`, every key works in `::style`, and everything works inside `::component`, `for` and `when`.

Quote a value that contains spaces: `d="M 0 0 L 10 10"`.

```text
::ui theme=dark paper=#0B1020 accent=#FFB454 pad=20
layers height=360 radius=18 collapse=560
  canvas at=fill view="-200 -120 400 240" fit=cover gradient="160 #0B1020 #1B2A55"
    circle rx=150 ry=62 rotate=-14 stroke=muted dash="3 5"
      dot along=0.18 r=6 fill=accent shadow="0 0 14 accent/80"
    circle r=26 gradient="radial@35%,30% #FFE7B0 #F08A24 #8A3510"
  card at=bottom-left x=16 y=-16 max=260 bg=#101935/80 shadow=large
    caption | Next pass
    metric | 42 min
::end
```

## Layers and position

`layers` puts its children on top of each other. Later children are in front. It is as tall as its tallest child, or `height`.

Any element with `at` leaves the normal flow and is placed inside its parent. This works in `layers`, `card`, `stack`, `row`, `grid`, `canvas` and `plot`.

| Key | Values |
| --- | --- |
| `at` | `top-left` `top` `top-right` `left` `center` `right` `bottom-left` `bottom` `bottom-right`, or `fill` to cover the parent, padding included |
| `x` `y` | Move from there, in points or as a percent of the parent. Right and down are positive |
| `anchor` | The point of the element that lands there. It takes the same names and starts out equal to `at` |

`at=top-left anchor=center x=50% y=20%` centers an element on a point. An element always stays inside its parent. Only `layers` makes room for its placed children; elsewhere, give the parent enough height.

There is no z-index. A control hidden behind a later card can't be clicked. A partly covered control responds in its largest uncovered strip.

## Responsive

| Key | Effect |
| --- | --- |
| `above=600` | Show only when the interface is at least 600 points wide |
| `below=600` | Show only when it is narrower |
| `collapse=560` | Below this width, `layers` or `row` becomes a stack, and its children ignore `at` |
| `width=40%` | A percent works for `width`. Two `50%` items fit in a row, gap included |
| `max=420` | The widest an element gets |
| `aspect=1.6` | Height follows width. For containers, `canvas` and `plot` |

## Paint

| Key | Values |
| --- | --- |
| Colors | `accent` `muted` `surface` `text` `positive` `paper` `clear`, the hues `red` `orange` `yellow` `green` `teal` `blue` `violet` `pink`, or hex. Add `/40` for 40% opacity, as in `accent/40` |
| `gradient` | `"135 #111827 accent"`: an angle, then 2 to 8 colors. 0 points up and 90 points right. Give a stop with `@`, as in `#fff@30%` |
| | `"radial #fff accent"` starts at the center, `"radial@30%,20% #fff accent"` somewhere else |
| `shadow` | `small` `medium` `large` `none`, or `"x y blur color"`. A glow is `"0 0 24 accent/70"`. An element with no fill casts it from its text |
| `opacity` | 0 to 1. It also fades everything inside |
| `border` `radius` `bg` | As before. `gradient` is drawn instead of `bg` |

Text on a gradient or a see-through color picks a readable ink. In `layers`, later children take their ink from a full-size backdrop.

## Theme and type

Set these on `::ui` or any container. Everything inside follows, and the page theme is used for the rest.

| Key | Values |
| --- | --- |
| `theme` | `light` or `dark` |
| `paper` `ink` `accent` `positive` | Hex colors. `theme` or `paper` also fills the element unless it has a `bg` or `gradient` |
| `font` | `sans` `serif` `rounded` `mono` |
| `tracking` | Letter spacing in points, -4 to 20. Not inherited |

## Drawings

`canvas` holds shapes. `view="x y width height"` sets its units, with y pointing down. The default is `0 0 100 100`. Its height comes from `height`, `aspect` or the shape of the view.

`fit` is `contain` (default), `cover` or `stretch`. Shapes scale with the canvas. Line thickness, dashes, `dot` sizes, corner radius, shadows and text stay in points, so they are crisp at every width.

| Shape | Keys |
| --- | --- |
| `line` | `x1` `y1` `x2` `y2` |
| `circle` | `x` `y` `r`, or `rx` and `ry` for an ellipse |
| `rect` | `x` `y` `w` `h` `radius` |
| `arc` | `x` `y` `r` `from` `to` in degrees, clockwise from the top. `inner` makes a ring slice, and `fill` alone makes a pie slice |
| `dot` | `x` `y` `r`. Always round, with `r` in points |
| `path` | `d` with SVG commands, or `points="0,0 10,5"`, or `xs` and `ys`, or nested `point x= y=` lines. Add `smooth=true` or `closed=true` |
| `label` | `x` `y` `anchor` `size` `weight` `color` `rotate`, then `\| Text`. `halo=true` outlines it in the background color |
| `group` | `x` `y` `rotate` `scale`. Moves everything inside. `scale` takes one or two numbers |

`xs` and `ys` take a whole column: `path xs={{@pass.time}} ys={{@pass.height}}`. Without `xs`, points are numbered from 0.

| Paint for shapes | Values |
| --- | --- |
| `fill` `gradient` `stroke` | A line, arc or path starts with an ink stroke. A closed shape starts with an accent fill. Naming a fill or stroke replaces that |
| `thick` | 0 to 60 points |
| `dash` | `"4 3"` |
| `cap` | `round` `butt` `square` |
| `arrow` | `end` `start` `both` |
| `reveal` | Clip a shape to the left fraction of the plot or canvas. Use `reveal={{tick / 390}}` to follow a horizontal time cursor |
| `trim` | `"0 0.6"` draws only that part of the outline |
| `rotate` | Degrees clockwise around the shape's own center |

### Draggable points

Bind one coordinate of a dot to a whole-number range. Put it directly under a plot or canvas. Set the other coordinate normally. Explicit plot ranges keep the scale steady as you drag.

```text
::data
::let budget = 70 from 0..100
::end
::ui
plot height=180 xrange="0 100" yrange="0 100"
  line x1=0 x2=100 y1={{budget}} y2={{budget}} stroke=muted dash="4 4"
  dot x=70 dragy=budget r=5 fill=paper stroke=accent thick=2
::end
```

Use `dragx=start y=20` to drag horizontally. The binding supplies that coordinate, so omit `x`. Release to save one change, or press Escape to cancel. See [Tape](Demos/Next/Tape.folio) for paired markers.

### Things on a path

Nest anything inside a `line`, `circle`, `rect`, `arc` or `path` and give it `along` from 0 to 1. It is placed that far around the outline, by length. Its `x` and `y` then count from that point. `follow=true` also turns it with the path. A circle starts at the top and runs clockwise.

```text
circle rx=150 ry=60 rotate=-20 stroke=muted
  dot along={{progress}} r=5 fill=accent
  label along={{progress}} y=-12 anchor=bottom | Ringwatch II
```

Expressions have no sine or cosine, so use `along`, or a `group` with `rotate`, to place things by angle.

### Controls in a drawing

Cards, badges, buttons and other elements also work inside `canvas`, `plot`, `group` and shapes. `x` and `y` are then drawing units, `anchor` starts as `center`, and the element keeps its normal size. With `at` they are placed against the canvas instead.

```text
canvas view="0 0 400 200" height=240
  path d="M 20 150 C 120 20 260 20 380 120" stroke=blue thick=2
    button along=0.5 set=leg value=2 bg=surface | Leg 2
```

## Plots

`plot` is a canvas whose units come from data, with y pointing up. Every shape above works in it.

```text
plot height=240 yrange="0 90"
  axis side=left ticks=4 grid=true unit=°
  axis side=bottom ticks=6 | Minutes after rise
  path xs={{@pass.t}} ys={{@pass.alt}} base=0 gradient="180 accent/45 accent/0" stroke=accent thick=2 smooth=true
  line x1=0 y1=30 x2=12 y2=30 stroke=muted dash="4 4"
  dot x=6 y=71 r=5 fill=accent
  label x=6 y=71 anchor=bottom | Peak 71°
```

| Key | Values |
| --- | --- |
| `xrange` `yrange` | `"low high"`. Without one, it fits the data |
| `base` | On a `path`, fills down to this y value. It needs `points`, `xs`, `ys` or nested points |

`axis` goes directly inside `plot`:

| Key | Values |
| --- | --- |
| `side` | `left` `right` `top` `bottom` |
| `ticks` | About how many, 0 to 20. Values are rounded to 1, 2 or 5 |
| `grid` | `true` draws lines across the plot |
| `prefix` `unit` | Text around each number, such as `$` or `km` |
| `labels` | Names for 0, 1, 2 and so on: `labels="Mon,Tue,Wed"`, or a column |
| Text | The axis title |

Bars are rectangles. They can start at `y=0` with a negative `h`.

```text
for r, n in @cost
  rect x={{n - 1.35}} y=0 w=0.7 h={{r.amount}} radius=4 fill=blue
```

## Limits

A path holds up to 4,096 points. The limits on elements and text in [Folio components](FOLIO-COMPONENTS.md) apply here too. A bad value is reported with its line and ignored.
