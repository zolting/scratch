# C0 · Reading foundations on macOS

[Overview](README.md) · [Acceptance criteria](delivery.md) · [Architecture](engineering.md)

**Decision** — use Blood ZIP with chapter-at-a-time inflation for the internal reader. Keep Blood EPUB as a comparison until the two implementations agree on the supported corpus. Both paths use Blood’s ZIP validation, path checks and CRC verification. Neither is a seekable file reader. The pinned ZIP implementation copies the compressed entries, so peak memory during open still includes the source file and the compressed archive.

The new path checks the package, spine, font obfuscation declarations and chapter budgets before treating chapter bytes as text. During traversal it records image-only pages separately. It preserves repeated references in order. The eager path inflates the linear XHTML before Scratch can preflight and rejects repeated paths. Turning off validation or rewriting flagged archives is outside this experiment.

## Reproduce

Run from the checkout with Blood 0.0.30 on macOS. The two internal commands exit before opening the note library. No file picker, import, persistence or account is involved.

```sh
tools/blood-queue build --release -o scratch
python3 -B tools/test_epub_probe.py
python3 -B tools/test_epub_provider.py
python3 -B tools/epub_probe.py
python3 -B tools/epub_probe.py --eager
python3 -B tools/epub_fixtures.py /tmp/river.epub river3
./scratch --epub-probe /tmp/river.epub
./scratch --epub-page-probe
```

[Fixtures](../../tools/epub_fixtures.py) are original generated inputs. [Integration tests](../../tools/test_epub_probe.py) compare both adapters, test malformed and unsupported files and verify that note and source bytes survive. The JSON report names archive resources and counts text bytes without printing passages. Treat resource names as private. `order` includes inspected linear documents in sequence, `opened` identifies those containing text, and `image_pages` flags image markup without visible text. An image marker does not guarantee the asset exists or decodes. Treat any nonzero exit as a failed inspection, even when earlier chapters are listed. The text counter flattens block boundaries and is unsuitable for selection, search, persisted anchors or model input.

## Measurements

Apple M5 Pro, 48 GiB, macOS 27.3.1 arm64, local temporary files, Blood 0.0.30 release build, Python 3.14.4. Each row is 30 new processes reading an already written fixture with a warm filesystem cache. The [harness](../../tools/epub_probe.py) launches one worker at a time. First extraction measures file read through the first nonempty text in that worker. Wall time includes process startup, inspection of every chapter and reaping. RSS is the worker’s full peak via `wait4`. The empty worker median was 6.70 MiB. These figures exclude drawing, decoded images, the desktop parent and a running reader’s cache. Display scale does not enter this workload.

Each cell gives **median / p95 / maximum**. Times are milliseconds. The reference column gives just p95 on the eager path for the same input.

| Generated input | First extraction | Total wall time | Peak MiB | Eager p95 extraction / wall / MiB |
| --- | --- | --- | --- | --- |
| River EPUB 2 · 4,016 B | 0.49 / 0.57 / 0.58 | 16.53 / 18.87 / 18.93 | 7.75 / 7.75 / 7.75 | 0.23 / 6.79 / 7.84 |
| River EPUB 3 · 4,001 B | 0.23 / 0.52 / 0.53 | 8.69 / 18.83 / 45.84 | 7.80 / 7.84 / 7.84 | 0.25 / 6.87 / 7.89 |
| 120k words · 40 files · 194,622 B | 0.30 / 0.48 / 0.60 | 8.55 / 10.48 / 11.01 | 8.55 / 8.78 / 8.78 | 0.80 / 7.75 / 9.48 |
| 120k words · 1 file · 150,019 B | 1.13 / 1.28 / 1.36 | 7.58 / 8.57 / 8.71 | 12.31 / 12.34 / 12.36 | 1.30 / 8.20 / 12.42 |
| Technical · five stored PNGs · 52,423,892 B | 9.48 / 13.05 / 13.96 | 17.57 / 21.48 / 22.87 | 107.94 / 107.95 / 107.97 | 12.78 / 26.36 / 108.05 |

All measured opens succeeded. The new path gets to the first chapter sooner on the 40-file book, with a small increase in total inspection time. The illustrated book shows why retaining an extra raw archive is expensive. Prototype image decoding under the pixel and cache budgets before claiming end-to-end reader performance.

Cancellation used SIGTERM immediately, 0.25 ms or 0.50 ms after the input-loaded marker. Single-file worker release took 0.41 / 0.56 / 0.61 ms in 30 cancellations. Technical worker release took 1.06 / 1.20 / 1.22 ms in 30 cancellations. The test counts a cancellation only after reaping the signalled PID. A C1 coordinator must still prove UI response time and rejection of stale completions.

### Compatibility finding

Some producers mark both stored and ordinary deflate entries with general-purpose flags `0x0816`. Blood 0.0.30 rejects the enhanced-deflate bit. A read-only cross-check with Python’s ZIP library successfully inflated and verified the CRCs of every entry in two affected local files. This suggests a producer flag compatibility issue. The implementation reports `enhanced-deflate` and leaves those books untouched. Keep the synthetic flag regression case. Evaluate a narrowly scoped upstream compatibility option before enabling support. Never clear flags in a user file.

## Reading and accessibility

The [page probe](../../src/ui/books/epub_page.blood) uses a hidden Blood UI host and the editor’s shaped cluster tables. At 192 → 520 → 192 pt the paragraph occupies 5 → 2 → 5 visual lines. “You can read it in the trees.” spans 2 → 1 → 2 rows. Hit testing uses presented rectangles, preserves byte positions, checks both caret affinities at every soft wrap and compares painted highlight bounds to the selected span. A separate [layout test](../../src/ui/books/epub_page_tests.blood) checks grapheme conservation across hard breaks, combining marks, emoji, CJK, mixed Arabic and digits, and an unbroken word.

The Blood host exposes static text without a native selected range. The macOS experiment installs a heading and a read-only text view on the probe window, checking reading order, nonempty accessibility frames, paragraph value and exact UTF-16 selection in process. This is an API feasibility check. A production bridge needs to follow the visible page, support navigation and keyboard selection, and pass an external VoiceOver trial. Linux native accessibility remains a separate gate. No Linux results are used here.

## Initial Ask eligibility assessment

The [offline contract probe](../../tools/test_epub_provider.py) sends only a question and preselected synthetic excerpts to a fresh, fixed stdin peer in an empty working directory. Narrow → broad → narrow must lose the later evidence again. Unknown evidence, invented quotations, extra tool fields and oversized payloads fail. This tests the wire boundary with synthetic data. It does not implement retrieval or establish isolation of any installed agent.

| Candidate | Evidence in [the desktop bridge](../../tools/agent_drafts.py) | Decision for book questions |
| --- | --- | --- |
| Fixed test peer | One process per message, opaque excerpt IDs, no session, tool interface or credentials | Offline tests only |
| Claude | Safe mode, empty tools, strict MCP config, attachments and auto-memory disabled. Ordinary Chat can resume sessions. | First candidate for separate fresh-session qualification |
| Codex | Ephemeral thread option, configured MCP servers disabled and checked. Read-only sandbox still allows capabilities outside the excerpts. | Block pending proof of no built-in tools and no ambient context |
| OpenCode | Separate config, deny permissions, ACP can load prior sessions | Block pending fresh-session and tool-inventory tests |
| Gemini | Strict profile and deny rules, ACP supports history | Block pending fresh-session and tool-inventory tests |

The initial experiment used no real provider. The [macOS pilot](pilot.md#ask-pilot) now offers these four adapters behind the reader flag. The Books bridge opens each question in an empty working directory with a fresh session, rejects tool events and limits the prompt to the reviewed fields. Mock CLI tests cover all four protocols. Catalog discovery has also been exercised against installed CLIs. These checks do not establish provider-side isolation or retention. Live qualification under the [request contract](questions.md#request-contract) remains a release gate.
