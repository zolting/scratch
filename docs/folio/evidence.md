# Folio evidence

A Folio page can hold its sources, exact quotes and claims, and tell you which claims need another look when something underneath them changes. Everything is text in the page. Open [Research](../../Demos/Next/Research.folio) and move a slider to see it work.

## Write the records

Three tables, usually inside a `::data` region so they stay out of the way. Columns can be in any order, and extra columns are kept. Write a literal pipe as `\|`.

```text
::data
## Source records
| id | title | author | date | at | origin | status |
| --- | --- | --- | --- | --- | --- | --- |
| log | Observing log | Ada | June 2026 | @report#method | | |
| data | Photometry | Ada | June 2026 | @frames | log | |

## Evidence records
| id | source | kind | excerpt | error | note |
| --- | --- | --- | --- | --- | --- |
| seen | log | quote | dimmed for three frames in a row | | |
| depth | data | measurement | min(@frames[frame=26..28].flux) | 4 | per mille |

## Claim records
| id | claim | for | against | check | refute |
| --- | --- | --- | --- | --- | --- |
| dip | The star dimmed to 92%. | seen, depth | | min(@frames.flux) < 930 | A second telescope saw nothing. |
| ring | A ring crossed the star. | dip | | | |
::end
```

| Table | Required | Optional |
| --- | --- | --- |
| `#source-records` | `id` `title` `at` | `author` `date` `retrieved` `url` `origin` `status` |
| `#evidence-records` | `id` `source` `kind` `excerpt` | `error` `note` |
| `#claim-records` | `id` `claim` `for` | `against` `check` `refute` |

- **`at`** points to the local copy of a source: `@report`, `@report#method`, or a section of this page such as `#field-notebook`. A section on this page ends at its first `::` line. Folio never opens a URL.
- **`origin`** names the source, or the dataset, that this one repeats. An article quoting a study is not a second observation.
- **`status`** of `withdrawn` or `retracted` breaks every claim that cites the source.
- **`kind`** is `quote`, `paraphrase` or `measurement`. A measurement's excerpt and `error` are Folio expressions. `error` is one standard error.
- **`for`** and **`against`** list evidence or other claims. IDs are unique across all three tables, with at most 128 rows in each.
- **`claim`** and **`refute`** can contain `{{values}}` and links.

## Show it

| Line | What it shows |
| --- | --- |
| `::evidence claims` | Each claim, its standing, its evidence and what changed since review |
| `::evidence map` or `map dip` | A clickable figure from source to evidence to claim |
| `::evidence cite seen` | One quote with its author and exact lines |
| `::evidence trace log` | What an item rests on, and everything that uses it |
| `::evidence sources` | Sources, how many quotes match, and which ones repeat another |
| `::evidence combine a, b` | Independent measurements pooled, with a 95% interval |
| `::evidence vary dip` | Settings at which a claim's check holds or fails |
| `::evidence record` | Every input behind the claims and one fingerprint for all of them |

## Quotes

A quote must appear in its local copy word for word. Line wraps, repeated spaces and `>` markers are ignored. Capitals, punctuation and quotation marks are not. If the wording differs, the page says where it first departs. If it appears twice, quote a longer passage.

A paraphrase cannot be checked against wording, so it is labeled and tracks its source's whole copy.

## Review and change

Choose **Start reviewing** once. It adds an `Evidence ledger` table under the `::evidence claims` line. Then choose **Mark reviewed** on each claim. That stores a fingerprint of everything the claim uses at that moment.

| Change | Effect |
| --- | --- |
| A row and column the calculation reads, including rows that don't currently win a `min` or `max` | Reopens the claim |
| A formula or a setting it uses | Reopens the claim |
| The paragraph around a quote | Reopens the claim |
| A source's title, author, date, origin or status | Reopens the claim |
| Another row, an unused column or a paragraph elsewhere | Nothing |
| A claim it rests on | Waits until that claim is settled, then asks for review |

**Still holds** records the new state after you have checked it. Undoing the change restores the old review. The page never offers to accept a claim whose check fails or whose evidence is missing.

| Standing | Check result |
| --- | --- |
| Supported, or Contested when evidence is listed against it | `passed` |
| Needs review, Check failed, Evidence missing, Needs correction | `failed` |
| Not reviewed, No evidence, Needs an answer, Waiting on another claim | `unavailable` |

## Uncertainty

`combine` weights each measurement by the inverse square of its error. When the measurements disagree more than their errors allow, it switches to a DerSimonian–Laird estimate, which widens the interval, and says how much of the spread is unexplained. It refuses two measurements that share an origin. The interval assumes roughly normal errors, and with only a few measurements it can be too narrow.

`vary` replays a claim's check for each choice, list or range it depends on, changing one at a time. A range with more than 61 values is sampled, and the page says so. Plain numbers are listed as not varied. Give one a range to test it.

## Reproduce it

**Pin this record** stores the fingerprint in the directive. From then on it passes only while the same inputs, formulas and claims give the same results. Moving text around the page does not affect it.

```sh
./scratch folio render paper.folio frames=frames.json --strict
```

Strict mode exits 1 when a quote no longer matches, a claim needs review or the record differs. Agents get the same outcomes from `folio.read` as checks. Every button is a guarded `block.patch` step that works with `folio.try` and `proposal.new`.

## What it does not do

- A passing standing means the evidence is present, the check passes and nothing changed since review. It does not mean the claim is true.
- The ledger does not identify a reviewer. `reviewer` and `note` are yours to fill in, and any editor can change them.
- Fingerprints detect ordinary changes. They are not signatures.
- It does not fetch sources or notice changes outside this buffer. Update the local copy yourself.
- An image can be a source for a measurement, but not for a quote.

## For the app

`folio_emit_evidence(doc, scope, row, mut d)` in [folio_research_view.blood](../../src/folio/research/folio_research_view.blood) is the only entry point. The model is in [folio_research.blood](../../src/folio/research/folio_research.blood), and the statistics are in [folio_research_stats.blood](../../src/folio/research/folio_research_stats.blood).
