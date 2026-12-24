# Folio libraries

Keep components in one Folio block and use them from any note in the same buffer. Eight libraries come with Scratch.

```text
::use @charts, @planning as plan

::data
## Costs
| label | value |
| --- | --- |
| Clay | 108 |
| Kiln | 85 |
::end

::ui gap=16
use charts.bars rows=#costs title="Where it goes"
use plan.budget label="Spring firing" spent=sum(#costs.value) total=600
::end
```

## Use a library

| Line | Then write |
| --- | --- |
| `::use @kit` | `use kit.price` and `style=kit.panel` |
| `::use @kit as k` | `use k.price` and `style=k.panel` |
| `::use @kit, @charts as c` | Both |

Put `::use` at the start of a line, anywhere outside `::ui` and `::component`. It prints nothing on the page. Everything else works as described in [Components](components.md): arguments, defaults, `slot` and styles.

## Make your own

Name a Folio block, such as `kit`, and define components and styles in it.

```text
# Studio kit

::let tax = 0.13
::style panel bg=surface pad=20 radius=16

::component price label amount
card style=panel
  caption | {{label}} with tax
  metric | {{amount * (1 + tax) | usd}}
  slot
::end
```

A note beside it can then use the component:

```text
::use @kit
::let guests = 24 from 8..48

::ui
use kit.price label="Tickets" amount=guests*35
  slider bind=guests | {{guests}} guests
::end
```

- Only components, styles, `::let` values and `::use` lines are read. The library's own `::ui` and prose stay in its block.
- A library sees its own `::let` values and its own tables, such as `#rates`. It can't read a value or table from your page. Pass those as arguments.
- To change a page value, pass its name as text: `field="guests"`, then `slider bind={{field}}` in the component.
- Lines nested under `use` keep the names, styles and libraries of the note you wrote them in.
- Start a name with `_` to keep a component or style private to its library.
- A library can use other libraries. Their names aren't passed on to your page.

## Bundled libraries

`rows` is a table, such as `#costs` or `@costs`, with the columns shown in parentheses. Extra columns are fine. Arguments with a default, and `title`, `unit`, `tone`, `note` and similar labels, can be left out. If one is needed, the page says so.

In `forms`, `field` is the name of a page value in quotes and `current` is the value itself: `use forms.stepper label="Seats" field="seats" current=seats`.

### @charts

Compare numbers.

| Component | Shows | Arguments |
| --- | --- | --- |
| `bars` | Horizontal bars | `rows` (label, value), `title`, `unit`, `tone` |
| `bar` | One bar, for a table with other column names | `label`, `value`, `max=100`, `unit`, `tone` |
| `columns` | Vertical bars | `rows` (label, value), `title`, `unit`, `tone`, `height=120` |
| `share` | Parts of a total, with percentages | `rows` (label, value), `title`, `unit` |
| `heat` | A grid shaded in four steps | `rows` (label, value), `title`, `columns=7`, `low=0`, `high=100` |
| `stat` | One figure and a note | `label`, `value`, `note`, `tone` |
| `change` | A figure and how far it moved | `label`, `before`, `after`, `unit` |

### @planning

Plan time, work and money.

| Component | Shows | Arguments |
| --- | --- | --- |
| `agenda` | Times and what happens | `rows` (time, task), `title` |
| `schedule` | Bars on a shared scale | `rows` (label, start, end), `from=0`, `to=12`, `unit="Week"`, `title` |
| `board` | Tasks in three columns | `rows` (task, state), `first="To do"`, `second="Doing"`, `third="Done"` |
| `milestones` | Dates and whether they are done | `rows` (label, date, done), `title` |
| `checklist` | Tasks with a running count | `rows` (task, done), `title` |
| `budget` | Spending against a total, in dollars | `label`, `spent`, `total` |
| `decision` | What you chose. Nest the reasons | `question`, `answer`, `owner` |
| `risks` | Risks scored from 1 to 25 | `rows` (risk, chance, impact, plan) |

### @science

Record measurements and tests.

| Component | Shows | Arguments |
| --- | --- | --- |
| `measurement` | A value with its error | `label`, `value`, `error`, `unit` |
| `replicates` | Mean and range of repeated runs | `label`, `values` (one column, such as `#runs.mass`), `unit` |
| `compare` | Observed against expected | `label`, `observed`, `expected`, `tolerance`, `unit` |
| `intervals` | Estimates with their ranges | `rows` (label, low, value, high), `from`, `to`, `unit`, `title` |
| `conditions` | Settings for a run | `rows` (name, value), `title` |
| `protocol` | Numbered steps and total time | `rows` (step, minutes), `title` |
| `hypothesis` | A claim and what would disprove it. Nest the evidence | `claim`, `predicts`, `fails_if` |

### @editorial

Lay out a story.

| Component | Shows | Arguments |
| --- | --- | --- |
| `opening` | A title block. Nest anything below it | `title`, `intro`, `byline`, `tone="surface"` |
| `quote` | A pull quote | `text`, `by` |
| `aside` | A side note. Nest its contents | `title` |
| `facts` | Labelled facts | `rows` (label, value), `title` |
| `chapter` | A numbered heading | `number`, `title` |
| `figure` | A caption around nested elements | `caption`, `credit` |
| `question` | A question. Nest the answer | `text` |
| `versus` | Two passages side by side | `left`, `right`, `left_title="Before"`, `right_title="After"` |
| `correction` | What was wrong and what is right | `date`, `was`, `now` |

### @forms

Collect answers.

| Component | Shows | Arguments |
| --- | --- | --- |
| `section` | A titled group. Nest the fields | `title`, `note` |
| `answer` | A text or number field | `label`, `field`, `hint` |
| `switch` | A true or false value | `label`, `field`, `note` |
| `amount` | A slider with its value | `label`, `field`, `current`, `unit` |
| `choices` | Buttons for each row | `label`, `field`, `current`, `rows` (name) |
| `choice` | One of those buttons | `field`, `value`, `current` |
| `stepper` | Minus and plus buttons | `label`, `field`, `current`, `step=1`, `unit` |
| `rating` | A row of numbers | `label`, `field`, `current`, `low=1`, `high=5`, `low_label`, `high_label` |
| `progress` | How many are answered | `done`, `total` |
| `review` | Answers to check | `rows` (label, answer), `title` |

### @maps

Show places.

| Component | Shows | Arguments |
| --- | --- | --- |
| `plan` | A floor plan of squares, counted from the top left | `rows` (x, y, label), `width=6`, `height=4`, `title` |
| `seats` | Seats and how many are free. Each row needs a seat 1 | `rows` (row, seat, taken) |
| `route` | Stops and the time between them | `rows` (stop, minutes), `title` |
| `legend` | What the colors mean | `rows` (label, color) |
| `place` | A place and its coordinates. Nest directions | `name`, `lat`, `lon`, `note` |
| `scale` | A scale bar | `distance`, `unit="m"`, `width=120` |

### @media

Work with sound, film and color.

| Component | Shows | Arguments |
| --- | --- | --- |
| `tracks` | A track list with times | `rows` (title, seconds), `title` |
| `cuts` | Clips in proportion to their length | `rows` (label, seconds), `title` |
| `shots` | A shot list | `rows` (shot, action, seconds) |
| `swatches` | A color palette | `rows` (name, color) |
| `credits` | Who did what | `rows` (role, name), `title` |
| `cues` | Timed cues. Those up to `now` fade | `rows` (at, cue), `now=0` |

### @engineering

Describe a system.

| Component | Shows | Arguments |
| --- | --- | --- |
| `endpoint` | An API call. Nest its parameters | `method`, `path`, `about` |
| `services` | What is up and what is down | `rows` (name, up, note), `title` |
| `layers` | A stack, top layer first | `rows` (layer, about) |
| `pipeline` | Build stages: passed, failed or waiting | `rows` (stage, state) |
| `limit` | Use against a limit | `label`, `used`, `max`, `unit` |
| `spec` | A specification table | `rows` (name, value, unit), `title` |
| `checks` | Passes and failures | `rows` (name, pass), `title` |
| `tolerance` | Whether a part is in tolerance | `label`, `measured`, `nominal`, `plus`, `minus`, `unit="mm"` |

If your columns have other names, loop over the table and use a single-item component:

```text
for r in @costs
  use charts.bar label=r.item value=r.amount max=max(@costs.amount)
```

## When names collide

- Imported names always need their library's name. `price` is yours and `kit.price` is the library's, so neither can replace the other.
- Two libraries can't share a name on one page. The first stays and the second is reported. Rename it with `as`.
- A Folio block you named `charts` is used instead of the bundled one. Data blocks with that name don't affect it.
- If two blocks have the same name, a page can't use either until you rename one.

## Limits

A page can load 12 libraries, including those its libraries use. Each can be up to 128 KB, with 256 KB in total, and a page can hold 400 components and styles. The usual [interface limits](components.md#limits) apply to the finished result. Libraries come only from blocks in the open buffer and from Scratch itself. They can't load files or web addresses, or run code.

A problem inside a library names your line first, then the library's: `Line 8: @kit line 12: …`.

## For the app

[folio_library.blood](../../src/folio/components/folio_library.blood) loads libraries and resolves names. The bundled ones are Folio text in [folio_library_data.blood](../../src/folio/components/folio_library_data.blood) and [folio_library_page.blood](../../src/folio/components/folio_library_page.blood). `folio_library_names()` lists them and `folio_library_text(name)` returns their source.
