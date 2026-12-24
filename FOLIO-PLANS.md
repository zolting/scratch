# Folio plans

A plan proposes edits to `::let` and `::pick` lines and shows what they would change. `::solve` searches for the best values. `::scenario` tries values you choose. Neither one edits the note. The reader or an agent applies the proposed lines together.

```text
::let seconds = 24 from 4..60
::let frames = 160 from 40..400
::let minutes = ceil(frames * (seconds + 3) / 60)
::let peak = 115 * seconds

::solve longest "Longest safe run"
  vary seconds from 4..60
  vary frames from 40..400
  require minutes <= 90
  require peak <= 3600
  maximize seconds * frames
  compare "Run time" = minutes
::end

::scenario deep "Deep exposure"
  seconds = 30
  frames = 160
  require minutes <= 90
  compare minutes
::end
```

## Syntax

Both blocks start at column zero with a name, then an optional title in double quotes. Names must be unique among the plans in a note. Lines inside may be indented, and blank lines are fine. `::end` closes the block. Another `::` line before it is an error.

| Line | Where | Meaning |
| --- | --- | --- |
| `vary NAME from 4..60` | solve | Try each number, counting by 1 |
| `vary NAME from 0.5..2 step 0.25` | solve | Count by another amount. The end is tried only if a step lands on it |
| `vary NAME from 8, 24, 48` | solve | Try these numbers, texts or true/false values, in this order |
| `vary NAME from #presets.exp` | solve | Try each different value in a column |
| `vary NAME` | solve | Try the range or choices declared by the `::let` or `::pick` line |
| `maximize EXPR`, `minimize EXPR` | solve | The goal. Later goals only break ties in earlier ones |
| `NAME = EXPR` | scenario | Propose a value. Every line reads the page as it is now, not the lines above it |
| `require EXPR` | both | Must be true, such as `minutes <= 90`. Put each condition on its own line |
| `compare EXPR`, `compare "Label" = EXPR` | both | Show one more value before and after. `\| usd` works here |

Expressions are ordinary Folio expressions, including tables, `if` and `with`. A plan can change only a line that holds a literal value or `?`. It can't change a calculation. New values must also satisfy the range or choices on that line.

A [draggable point](FOLIO-GRAPHICS.md#draggable-points) can change a ranged input that a plan reads. The comparison updates with the input. Applying the plan remains a separate action.

## How a solve chooses

- Combinations are tried in the order written. The first `vary` moves slowest.
- The first of several equally good answers wins, and the summary says how many others tie with it. The same note always gives the same answer.
- A combination is dropped at its first failed requirement. Requirements that need fewer of the varied values are checked first, so `require seconds != 6` can protect a later `1 / (seconds - 6)`.
- The search covers every combination that isn't ruled out. It never samples or returns the best answer so far.
- Before proposing anything, the winner is calculated again with the page's own evaluator. A disagreement is an error.

## Limits

| Item | Limit |
| --- | --- |
| Lines before `::end` | 128 |
| Varied values, goals | 4 each |
| Requirements, comparisons | 16 each |
| Scenario changes | 32 |
| Values for one `vary` | 10,000 |
| Combinations | 250,000 |
| Calculation steps, tables | 4,096 and 16 |
| Work per solve | 8,000,000 units |

Long decimal divisions and table columns cost more work than short numbers. Reaching a limit is an error with no proposal.

A plan also stops, with no changes, for a missing answer, a calculation error in any combination it reaches, a requirement that isn't true or false, a goal that isn't one number, or no combination that meets every requirement. A name that depends on itself is an error in a solve once the search reaches it, even where the page would avoid the loop by taking the other branch of an `if`.

## Interface

```blood
priv fn folio_plan(doc:Document,scope:FolioScope,row:u64)->FolioPlan
priv fn folio_plan_end(lines:Vec<str>,row:u64)->u64
priv fn folio_plan_text(doc:Document,plan:FolioPlan)->Option<str>
```

`row` is the one-based line of the opener. The caller must skip openers inside code fences. `folio_plan` is pure and always returns.

| `FolioPlan` field | Contents |
| --- | --- |
| `kind`, `name`, `title` | `solve` or `scenario`, the name, and the title or name to show |
| `line`, `end` | One-based opener and `::end` lines. `end` is 0 if it is missing |
| `summary` | One plain-text line, empty on error |
| `error`, `error_line` | The problem and its source line, or `""` and 0 |
| `rows` | `kind` (`value`, `check`, `goal`, `compare`), `label`, `before`, `after`. `before` is empty if the page has no value yet |
| `changes` | One `replace` action per changed source line |
| `combinations`, `checked`, `ties`, `work` | Search counts. `checked` excludes combinations ruled out early |

Notes for callers:

- `summary`, `error`, `title` and row text come from the note. Escape them before putting them in Markdown.
- `changes` is empty when `error` is set and when the page already uses the winning values. On error, `rows` may still hold a scenario's comparison. Don't offer to apply it.
- Actions have `row:0`. Set it to the rendered row before showing them.
- Apply all of `changes` or none. `folio_plan_text` returns the whole updated block, or `.None` if any source line no longer matches its `before` text. Save that as one edit so Undo restores everything.
- The work limit is per plan. A page with several plans should add up `work` or cap how many it runs.

## Speed

Measured on this Mac with the Ringwatch model, 57 exposures by 361 frame counts (20,577 combinations):

| Search | Release | Development build |
| --- | --- | --- |
| Time and sensor requirements, maximize `seconds * frames` | 0.8 ms | 11 ms |
| No requirements | 0.5 ms | 8 ms |
| A goal with a long decimal division | 15 ms | 149 ms |

Expressions are parsed once. Each step keeps its value until something it reads changes. Numbers up to 15 digits use exact integer arithmetic, and the rest use the page's 34-digit decimals.
