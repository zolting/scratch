# Folio windows over large files

A Folio companion holds up to 1,024 rows and 256 KB. `scratch folio window` takes a small part or a summary out of a much larger CSV or TSV file and prints it as a companion. The library does not need to be open.

```sh
scratch folio window trips.csv --info
scratch folio window trips.csv --rows 900000..900049 --columns "day,price=Unit price" > trips-window.csv
scratch folio window trips.csv --bucket 5000 --aggregate mean:fare,max:fare --format json > trips-chart.json
scratch folio render Trips.folio trips=trips-window.csv
```

## Options

| Option | Result |
| --- | --- |
| `--rows A..B` | Rows A to B, both included, counted from 1. `A..` starts at A |
| `--last N` | The last N rows |
| `--every N` | Every Nth row of the range |
| `--limit N` | Stop after N rows, up to 1,024. Without it, a range with no end stops at 100 |
| `--where TEST` | Keep matching rows. Repeat it to combine tests |
| `--columns LIST` | Choose, order and rename columns. `new=old` renames and `#3` is the third column |
| `--row-numbers` | Add a `row` column with the number of each row in the file |
| `--aggregate LIST` | `count`, or `count`, `sum`, `mean`, `min` or `max` with a column: `count,mean:fare,top=max:fare` |
| `--by COLUMN` | One summary for each value, in the order the values first appear |
| `--bucket N` | One summary for each N rows, with `first_row` and `last_row` |
| `--info` | Column names and the number of rows |
| `--index FILE` | Save row positions to FILE and use them for later jumps |
| `--delimiter NAME` | `comma`, `tab`, `semicolon` or `pipe`. Detected from the header if left out |
| `--no-header` | The first line is data. Columns are named `column_1`, `column_2` and so on |
| `--no-quotes` | Treat quotes as ordinary text |
| `--lenient` | Leave out rows with the wrong number of values and values that are not numbers. Replace bytes that are not UTF-8 |
| `--format csv` or `json` | Companion data. JSON is an array of objects |
| `--json` | Rows and details in one result, like `folio render --json`. Errors are JSON too |
| `--benchmark=N` | Generate a file of N rows in the temporary folder, time it, check the answers and delete it |

Tests use `=`, `!=`, `<`, `<=`, `>`, `>=` or `~` for contains. Quote them in a shell: `--where "fare>=20"`. `=` and `!=` compare the exact text, so `5` does not equal `5.0`. The ordering tests compare numbers when the right side is a number, otherwise text, which also orders dates written as `2026-02-01`. Blank values never match an ordering test.

`--json` returns `matched`, `scanned`, `total_rows` when it is known, and `next_row` when more rows match. Pass `next_row` to `--rows` to continue.

## What the data means

- Row numbers never count the header or blank lines. They stay the same whatever the filter.
- Sums are exact decimals with up to 34 significant digits, not floating point. A mean has 16. Blank values are left out of every summary except a plain `count`.
- A JSON column is numbers or true/false only when every value in the window is. This is how Folio reads CSV too, so `007` and `1e-3` stay text. A blank in such a column is `null`.
- Blank header names become `column_4`. A repeated name gets a number, such as `fare_2`.
- Rename columns that contain spaces or punctuation if a Folio formula needs them.
- A window that does not fit is an error, never a silent cut. Only an open range or `--limit` stops early, and a message on standard error gives the row to continue from.

The command fails with exit code 2 when a row it uses has the wrong number of values, or text after a closing quote. Problems in rows or columns it does not use are not reported. It also fails if the file changes during the read. UTF-16, compressed files, old Mac line endings, pipes and standard input are refused. One row can be up to 1 MiB, and a file can have 4,096 columns.

## Jumps and the index

Without an index, a jump scans the file up to the row, which takes about 9 ms for each million short rows. `--index FILE` scans once, then starts within 1,024 rows of the target. The spacing grows after 67 million rows, so the index stays under 1 MiB.

The index is rebuilt when the size, times, separator or quote setting of the data file no longer match. The command replaces its own indexes only and refuses any other existing file.

## Speed

`scratch folio window --benchmark`, release build, Apple M5 Pro, 23 December 2026. The rows have six columns, with quoted commas, escaped quotes and line breaks at regular intervals. The file was already in the system's cache, so a first read from disk takes longer.

| Window | 1 million rows, 52 MB | 10 million rows, 534 MB |
| --- | --- | --- |
| Count rows | 8.8 ms | 107 ms |
| Last 10 rows, no index | 9.4 ms | 119 ms |
| Build and save an index | 24 ms | 114 ms |
| Last 10 rows, saved index | 0.04 ms | 0.06 ms |
| Sum of two columns | 29 ms | 325 ms |
| Filter by city, then sum | 18 ms | 209 ms |
| Group by city | 28 ms | 359 ms |
| 200 chart buckets, mean and maximum | 31 ms | 346 ms |
| Peak memory of the whole benchmark | 4.0 MB | 4.3 MB |

These time the work inside the process and leave out starting it. The index build, group and bucket rows are single runs. The others are the median of five. Memory depends on the longest row and the size of the answer, not on the file.

The command returns 0 on success, 2 on an error and 1 if a benchmark answer is wrong.
