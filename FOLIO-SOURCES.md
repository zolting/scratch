# Data for Folio pages

A Folio page reads named companions such as `@items`. These commands save companions from files, SQLite, Git, a URL or a pipe, and keep a record of where each came from. The page itself never fetches anything. You run a command, it writes the output you named, and rendering stays offline.

```sh
./scratch folio render --source file ~/Downloads/items.csv data/items.csv --max-age 7d
./scratch folio render brief.folio items=data/items.csv --sources --strict
```

The first command writes two files.

| File | Contents |
| --- | --- |
| `data/items.csv` | The data. JSON and CSV files keep their exact bytes. |
| `data/items.csv.source.json` | Origin, retrieval time, last change, SHA-256, row count, columns and freshness limit |

`./scratch folio render --source --help` lists every option.

Use `scratch folio source` as a shorter spelling of `scratch folio render --source` in every example below.

## Import

| From | Command after `folio render --source` |
| --- | --- |
| A JSON, JSONL, CSV or text file | `file orders.jsonl data/orders.json` |
| A SQLite database | `sqlite shop.db data/orders.json --query "SELECT id, total FROM orders ORDER BY id"` |
| Git history | `git . data/commits.json --view log --limit 50 --path src` |
| Files in a commit | `git . data/files.json --view files --rev v1.2` |
| One committed file | `git . data/baseline.csv --file data/items.csv --rev v1.2` |
| A URL | `http https://example.com/prices.csv data/prices.csv` |
| Another program | `export-orders \| ./scratch folio render --source stdin data/orders.json --as jsonl` |

The output name decides the block type. Use `.json`, `.csv`, or `.md`, `.txt` and `.folio` for text. JSON Lines becomes a JSON array. An existing output is refused unless you add `--replace`. `--dry-run` fetches and checks without writing.

A companion can hold 512 KiB. Calculations also need a table with at most 1,024 rows, 128 columns and 256 KB. The import warns when Folio could not calculate with the result.

### Data exported from an MCP tool

Save or pipe the tool's result and add `--mcp`. It accepts the result alone or inside its JSON-RPC response, uses `structuredContent` when present and refuses a result marked as an error. `--select` keeps the part with the rows.

```sh
./scratch folio render --source stdin data/issues.json --mcp --select items < result.json
```

This unwraps data you already have. It does not connect to an MCP server.

## Refresh

```sh
./scratch folio render --source refresh data/items.csv --allow file
./scratch folio render --source refresh data/orders.json data/commits.json --allow sqlite,git
./scratch folio render --source refresh data/prices.csv --url https://example.com/prices.csv
export-orders | ./scratch folio render --source refresh data/orders.json --stdin
```

A record can arrive in a folder somebody sent you, so it cannot grant access. Refresh rereads a file inside the snapshot's own folder. Everything else has to be on the command line.

| Recorded origin | Needed to refresh |
| --- | --- |
| File outside the snapshot's folder | `--allow file` |
| SQLite database | `--allow sqlite` |
| Git repository | `--allow git` |
| URL | `--url` with the same address |
| Pipe | `--stdin` with new data |

Read the `origin` and `query` in a record you did not create before allowing it.

If the origin is missing, invalid or too large, the previous data stays. If you edited the saved file, refresh stops. `--replace` discards the edits. Several sources refresh independently, and any failure makes the exit status 2.

## Check offline

`status` never contacts an origin.

```sh
./scratch folio render --source status data/*.csv --max-age 12h
```

| State | Meaning | Exit status |
| --- | --- | --- |
| `fresh` | Matches its record and is within the age limit | 0 |
| `recorded` | Matches its record, which has no age limit | 0 |
| `stale` | Older than the limit | 1 |
| `modified` | The data differs from its record | 1 |
| `untracked`, `missing`, `invalid` | No record, no file, or an unusable one | 1 |

Add `--sources` to a render to make the same check on the exact bytes it used. With `--strict`, stale, modified or invalid data exits 1. An untracked companion is reported but allowed, since you may have written it by hand. With `--json`, each record appears under `sources`.

To repeat an evaluation later, fix the time used to judge age.

```sh
./scratch folio render brief.folio items=data/items.csv --sources --as-of 2026-01-31T09:00:00Z --strict --json
```

A page can cite its data by binding the record as another companion.

```sh
./scratch folio render brief.folio items=data/items.csv items_source=data/items.csv.source.json
```

```text
Order total {{sum(@items.cost)}}, retrieved {{first(@items_source.retrieved_at)}}.
```

The record shows what was read and when. It is not signed. Anyone who can edit both files can make them match.

## What each reader can do

- **SQLite** opens an existing database read-only for one `SELECT`. SQLite's safe mode blocks `ATTACH`, file functions and extensions. A result over `--limit` is refused, not cut short. Select `hex(column)` for binary data. Text that is not valid UTF-8 is refused, from Git and URLs too.
- **Git** reads committed objects only. It ignores uncommitted changes, hooks and global configuration, and does not contact a remote. Author names are saved. Email addresses are not.
- **URL** makes one GET, using HTTPS unless the host is this computer. It sends no cookies or credentials and does not follow redirects. The query string is not recorded, because it often holds a token. It is visible to other processes on this computer while the request runs.
- SQLite, Git and URLs use macOS's own `/usr/bin/sqlite3`, `/usr/bin/git` and `/usr/bin/curl`, started directly with an empty environment and a 20-second limit. No shell is involved. Git needs Apple's command line tools.

Records can contain local paths and SQL. Check them before sharing the folder.
