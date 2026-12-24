# Scratch feature review and benchmarks

Scratch targets Heynote 2.9.1 workflows on Apple Silicon Macs. All application logic, the icon generator, tests and benchmark workloads are Blood. Native integration uses macOS frameworks. The implementation differs from Heynote in several areas, so this review does not claim complete parity.

## Feature coverage

| Area | Working in Scratch | Limits and differences |
| --- | --- | --- |
| Block editing | Split, join, duplicate, drag to reorder, cross-block Shift selections, creation timestamps, fold state and line commands | Ordinary unmodified drag selection stays within one TextKit view. Images support caption editing via inline conversion, cut, delete and undo. |
| Persistence and undo | Atomic saves, external-change checks, recovery copies, metadata and selection interchange, per-tab undo, sparse replacements | Active file checked periodically and before save. Offers merging for changes in independent blocks with matching structure. Local snapshots and persistent undo are opt-in. History capped at 200 entries and 16 MiB per open tab. |
| Syntax highlighting | 40 distinct modes, including embedded JavaScript templates, JSX/TSX, HTML scripts, Vue interpolation and Markdown fences | Lexical scanners, with a 256 KiB limit. Embedded grammars and error recovery differ from parser-based highlighting. |
| Language detection | Reevaluation on pending edit sync, persistent manual overrides and Auto Detect | Heuristics can misidentify short or mixed-language snippets. |
| Tabs | Drag reorder, context actions, reopen, numbered shortcuts, remembered session | Recent closed tabs recover bounded undo if the disk stamp is unchanged. Pinned tabs resist accidental close. |
| Buffers | Favorites, recent buffers, rename, move, archive Scratchpad, delete and recover, create folders and remove empty folders | Scratchpad remains at the root. Up to eight nested folders. No recursive folder destruction. |
| Sidebar | Virtual outline and hierarchical tree, drag moves, expansion state, resize and keyboard navigation | Automatically hides below 850 points. |
| Search and replace | Grouped and paged library previews, metadata filters, optional local index, pending edits, jump to hit, local case, word, regex and scope options, Replace Next and Replace All | Only the current local match is outlined. Library previews scan at most 512 buffers, 4 MiB, 256 KiB per block, 8,000 candidate lines, 100 groups and 400 matching lines. Regex previews are line-based. Limited scans are labeled. |
| Multiple selections | Option-click, rectangles, vertical cursors, multi-block edits, two-stage Select All and Unicode-aware movement | Rectangles use UTF-16 columns on logical lines. Mixed cross-block cursor metadata has limited interchange support. |
| Formatting | JSON, JavaScript, CSS, HTML and Markdown | Conservative layouts differ from Prettier. Markdown chiefly spaces headings. The four non-JSON modes have a 64 KiB limit. |
| Math | Variables, functions, matrices, units, notation, manual rates, optional online refresh, named block links and simple plots | Floating point and a subset of math.js functionality. Refresh is explicit. No arbitrary precision or general complex arithmetic. Numeric links reject values with units. |
| Images | Inline PNG/TIFF paste, standalone files and drops, resize handles, non-destructive drawing, crop, Vision OCR, export and attachment interchange | Drops create separate blocks. Interchange requires the sibling PNG folder. |
| Settings | Searchable settings, separate light and dark presets, all 41 Rex 1.0.1 themes, custom colors, theme import/export, per-language typography, live preview, Liquid Glass, independent editor, sidebar and toolbar transparency, blur, block spacing, inactive contrast, motion, Focus Mode, font, indent, line numbers, whitespace, brackets, spelling, custom shortcuts and hotkey | Standard macOS controls follow the closest system appearance. Syntax colors are contrast-adjusted. |
| Markdown | Clickable tasks, keyboard toggles, continuing lists, Command-click HTTP(S) links, linked values and per-block inline preview | Preview supports a Markdown subset up to 128 KiB, 4,000 lines or 2,000 parsed blocks. Tables and advanced extensions are limited. |
| Desktop | Menu bar item, floating window, global hotkeys, Quick Capture, macOS Service, daily notes, session clipboard, Dock visibility, login item, hidden startup | macOS only. Login and the system hotkey are opt-in and were not enabled for live testing. No automatic updater, Developer ID signature or notarization. |

## Additional tools and limits

| Tool | Behavior |
| --- | --- |
| Inspectors | Searchable JSON tree and editable CSV grid with scrolling, sorting and one undo for Apply. Sorting changes the view only. |
| Developer tools | Clipboard diff, regex playground, transformations and saved recipes, log, color, hex, URL and timestamp tools. Conversions use bounded format subsets. |
| Palette | Suggests actions for the current block and selection. Finds commands, buffers, saved workspaces and blocks by title, language, name or number. Use Find to search body text. |
| Linked data | Named blocks feed Math and Markdown within one document. Query Beside Source supports a read-only subset of SELECT over JSON and CSV with totals and editable snapshots. Sources are limited to 512 KiB, 5,000 rows and 128 columns. Queries close on buffer switch. |
| Workspaces | Named workspaces remember tabs, editable tiles, reading positions and an optional read-only reference. Zoom temporarily isolates a tile. A detached reference is a snapshot. Rex projects open on request using session labels. |
| Recovery | External reload can be undone within the history budget. Automatic versions and local search indexing are opt-in. Portable export copies active notes and referenced assets. Files remain unencrypted. No built-in cloud sync or write-ahead journal. |
| Optional services | Explicit request review for HTTP, optional local Ollama-compatible service, and on-device Vision OCR. No bundled model. |
| Drawing and diagrams | Raster annotation, crop and a limited Mermaid preview. No infinite vector canvas. |

## Agent control and block layouts

The CLI and MCP share an app-owned command catalog. Clients can request restricted access to the active buffer or full library control. The app issues session grants, streams events and applies revision-checked block transactions. The [agent guide](control.md) lists the access boundaries and operating limits.

Tiled layouts use editable blocks from one buffer. A binary split can contain another split. The list view retains the saved arrangement. The limit of 32 tiles bounds simultaneous native editors. Larger buffers use the virtual list. The separate reference pane remains read-only.

## Measurement method

Run `blood run --release -- --benchmark` and `blood run --release -- --stress` for synthetic workloads. The tests use hidden native windows and synthetic notes. Times exclude display presentation, disk saves and system clipboard transfer. They include native editor work. Idle layout is drained without waiting for real input in the benchmark. The initial mount, drag release, largest idle slice and time to exact layout are reported separately.

## Packaged build

[Folio](folio/guide.md) adds reactive documents, native components, plotted measurements, local data sources, reviewable changes, work queues, handouts and three agent tools. Try the [ten-tab gallery](../Demos/Folio/Gallery/README.md). See the [quality review](folio/review.md) for before-and-after release measurements, native captures and remaining limitations.

Blood check passed. All 852 release tests passed with verdict caching disabled. Debug passed 850 of 852 in one run. The two Vision OCR cases passed individually. Lint reported 108 advice items and zero warnings. The ad hoc signed app and an extraction of the ZIP passed strict code signature verification. The extracted build completed both benchmark suites and the MCP handshake returned 92 tools. Offline strict mode passed the original photometry readings and returned exit 1 when the correction invalidated a claim.

## Previous 734-test build

Markdown preview renders pasted images, library references, embedded image data and local pictures copied during Markdown import. Three new tests cover order and fitting, saving and reopening imported pictures, missing and unsafe paths, data URLs and literal examples in code fences. A manual check in an isolated library covered both linked and pasted images during window resizing.

Blood check passed. All 734 release tests passed. Debug runs passed 733 of 734. The failing test varied between two on-device OCR cases. Both passed when rerun in isolation. The ad hoc signed Apple Silicon app and its ZIP extraction passed strict signature checks. The executables matched and benchmark and stress runs completed.

## Previous 731-test build

[Umbra demo](../Demos/README.md) · [Agent control](control.md)

Agent Activity, proposal review, Versions, Compare, Regex Playground and the JSON and CSV inspectors reflow during native resize tracking. A regression test changes a populated Activity window three times inside synchronous AppKit calls and checks the feed frame, heading and scroll position before another event runs. Four Markdown tests cover toggling, selection, tasks, undo, tiles, persistence, agent edits and Find.

All 731 release tests passed with verdict caching disabled. The debug suite passed 729 of 731. The two on-device OCR tests passed when rerun individually. Blood check passed. Lint reported 100 advice items and no warnings.

The signed Apple Silicon app and a fresh ZIP extraction passed strict signature verification and contained identical executables. The extracted app completed both benchmark and stress runs. macOS logged a sandbox extension warning for the extracted copy. The CLI and Python MCP SDK each listed 89 tools. Interactive testing used an isolated library, temporary approval and the generated stdio configuration. It covered proposal review, access restrictions, stale writes, layout restoration, image export, queries and inline preview. The demo includes no connection permissions.

## Previous 726-test build

[Layout shortcuts](tile-navigation.md) · [Workspaces](workspaces.md) · [Agent control](control.md)

This build adds optional Rex bindings, four-way and automatic splits, directional swaps, cycling and split undo. Six tests cover the new paths, including synthetic AppKit key events, saved settings, custom overrides, menu conflicts and agent placement of existing blocks.

All 726 release tests passed with the verdict cache disabled. Blood check and lint passed with 100 advice items and no warnings. Both full debug runs passed 725 tests. The agent image recognition test failed in both runs and passed on its own.

The ad hoc signed Apple Silicon app and the extracted ZIP passed strict signature verification. Both executables matched byte for byte. The CLI listed 88 methods. Benchmark and stress runs from the extracted app exited successfully. macOS logged a sandbox extension warning for that temporary copy. These runs overlapped other tests and do not establish a speed comparison.

## Previous 720-test build

[Try the new workflows](review.md) · [Workspaces](workspaces.md) · [Find and Replace](find.md) · [Palette and queries](palette.md) · [Agent control](control.md)

All 720 release tests passed together with the verdict cache disabled. In debug, 718 passed together and both on-device OCR tests passed on individual reruns. The same two tests also passed individually in release. A sample during a slow recognition call showed the main thread waiting in macOS Vision. The cause of the intermittent failures remains open. The icon package passed its own test. Blood check and lint passed with 100 advice items and no warnings.

The ad hoc signed Apple Silicon app and a fresh extraction passed strict signature verification. Their executable files matched byte for byte. The CLI and MCP adapter listed the same 88 methods. macOS logged a sandbox extension warning for the temporary app. All six benchmark and stress pairs exited successfully.

The table uses medians of the last three runs of the extracted app on Apple M5 Pro, macOS 27.3. The first three overlapped the test suite. Median peak resident memory in the last three stress runs was 256 MiB. Resize p95 varied from 5.842 to 11.489 ms across those runs. Timing excludes screen presentation.

| Workload | Elapsed time |
| --- | --- |
| Short text insertion and view update | 0.086 ms median, 0.153 ms p95 |
| One-row scroll in 10,000 blocks | 0.168 ms median, 0.223 ms p95 |
| Search miss in 10,000 blocks | 0.623 ms median, 0.750 ms p95 |
| Edit and sync 96 KB of JavaScript | 0.898 ms median |
| Newline near the start of 1,031,250 bytes | 0.744 ms median |
| 500 distant jumps in 100,000 blocks | 0.931 ms median, 1.225 ms p95, 1.423 ms p99, 11 mounted editors at peak |
| 240 window resizes across the sidebar breakpoint | 2.130 ms median, 6.777 ms p95, 11.461 ms p99 |
| Open 1.04 MB of wrapped text | 16.330 ms initial layout, 224.479 ms through exact wrapping |
| Resize that 1.04 MB block | 0.166 ms median per step, 0.898 ms on release, 1.928 ms largest idle slice, 133.755 ms from release to exact height |
| 100 Math lines | 0.254 ms median sync, 3.231 ms median remount |
| 10,000 native selections | 7.460 ms to activate, 53.941 ms to edit, 124.320 ms to reset and undo |
| 234 KB of JSON on one line | 26.117 ms median per key, 2.013 ms median sync |
| Stage 128 new blocks on a 10,000-block document | 21.272 ms median, excluding UI, undo and save |

In a separate release test, grouping activity for 32 agents sharing a 4 MiB active note took 2.313 ms before and 0.002 ms after removing the document copy per agent. Each figure is the median of nine calls to `ag_timeline` with one entry and one block link per agent. The test verified group counts and block labels and excluded rendering and disk reads.

## Previous 587-test build

All 587 release tests passed, with no cached results. The debug run passed 585 tests together and the two macOS Vision OCR tests passed individually. Those two tests intermittently failed when run alongside the rest of the debug suite. A sample from one slow run showed the main thread waiting inside Vision for model compilation. That observation does not establish the cause of the failures. The icon package passed its own test. Blood check and lint passed with lint advice.

The ad hoc signed arm64 bundle and a fresh ZIP extraction passed strict signature verification. The executables matched byte for byte. macOS emitted a sandbox extension warning for the temporary bundle. All six benchmark processes returned success.

Medians of three runs of the extracted build on Apple M5 Pro, macOS 27.3. Median peak resident size during stress testing was 244 MiB.

| Workload | Elapsed time |
| --- | --- |
| Short text insertion and view update | 0.090 ms median, 0.226 ms p95 |
| One-row scroll in 10,000 blocks | 0.180 ms median, 0.356 ms p95 |
| Search miss in 10,000 blocks | 0.632 ms median, 0.835 ms p95 |
| Edit and sync 96 KB of JavaScript | 0.928 ms median |
| Newline near start of 1,031,250 bytes immediately after opening | 0.821 ms median |
| 100,000 blocks, 500 distant jumps | 1.089 ms median, 1.769 ms p95, 2.080 ms p99, 11 mounted editors at peak |
| 240 resizes across the sidebar breakpoint | 3.665 ms median, 11.185 ms p95, 12.364 ms p99 |
| Open 1.04 MB of wrapped text | 18.482 ms initial layout, 253.892 ms including exact wrapping |
| Resize that 1.04 MB block | 0.199 ms median per step, 1.025 ms on release, 2.338 ms largest idle slice, 151.984 ms from release to exact height |
| 100 Math lines | 0.254 ms median sync, 3.872 ms median remount |
| 10,000 native selections | 7.335 ms to activate, 63.517 ms to edit, 139.547 ms to reset and undo |
| 234 KB of JSON on one line | 27.921 ms median per key, 2.179 ms median sync |
| Stage 128 new blocks on a 10,000-block document | 24.013 ms median, excluding UI, undo and save |

A separate comparison alternated the previous bundle and this one three times each. For 100,000 blocks, the median of the three median jump times went from 1.514 to 1.026 ms. Window resize times went from 3.980 to 4.248 ms at the median and from 11.584 to 11.861 ms at p95. Median resize times varied from 2.633 to 9.929 ms on the old build and 3.099 to 6.192 ms on the new build. These samples do not establish a general resize improvement. This workload covers the list view, separate from divider dragging in a tiled buffer.

### Agent and tile review

In a controlled pair of release harnesses, the same 128-step workload took 76.244 ms before and 23.043 ms after batching identity assignment and size checks. The test starts with assigned IDs, a parsed request and 10,000 source blocks. It verifies that all 128 new blocks have valid IDs. The packaged stress suite now includes the workload.

A second comparison used six consecutive 187,000-byte replacements containing emoji in each hidden-window socket harness. Each write was followed by two reads with exact text checks. Median write latency fell from 74.62 to 25.42 ms. The immediate first read increased from 4.83 to 9.25 ms and the second measured 1.62 and 1.58 ms respectively. The write speedup leaves more work for the next event turn.

The packaged CLI and MCP clients agreed on all 88 methods in a temporary library. Only one of eight clients writing against the same revision succeeded. A 50-step batch undid and redid as one edit, UTF-8 streaming round-tripped, and change notifications excluded note text. The test harness used a preauthorized grant and bypassed the interactive approval dialog. The 32-tile test ran 120 operations, checked saved structure, forced list mode at 33 blocks and recovered the arrangement on undo.

## Previous 576-test build

All 576 application tests passed in debug and release, including the native pointer, resize and nested layout tests. Blood reused 213 cached debug results and executed all 576 release tests. The separate icon test passed. The arm64 bundle is ad hoc signed. Both the working bundle and a fresh extraction passed strict signature verification, and the executables matched byte for byte. macOS logged a sandbox extension warning for the temporary extracted app during benchmarking. All six benchmark processes exited successfully.

The table reports medians of the corresponding statistics from three runs of the extracted app on an Apple M5 Pro running macOS 27.3. The stress process used a median peak resident size of 240 MiB.

| Workload | Elapsed time |
| --- | --- |
| Short text insertion and view update | 0.084 ms median, 0.125 ms p95 |
| One-row scroll in 10,000 blocks | 0.168 ms median, 0.239 ms p95 |
| Search miss in 10,000 blocks | 0.619 ms median, 0.785 ms p95 |
| Edit and sync 96 KB of JavaScript | 0.891 ms median |
| Newline near start of 1,031,250 bytes immediately after opening | 0.785 ms median |
| 100,000 blocks, 500 distant jumps | 0.903 ms median, 1.108 ms p95, 1.261 ms p99, 11 mounted editors at peak |
| 240 resizes across the sidebar breakpoint | 1.978 ms median, 9.765 ms p95, 14.013 ms p99 |
| Open 1.04 MB of wrapped text | 15.283 ms initial layout, 221.392 ms including exact wrapping |
| Resize that 1.04 MB block | 0.212 ms median per step, 0.925 ms on release, 2.104 ms largest idle slice, 135.582 ms from release to exact height |
| 100 Math lines | 0.249 ms median sync, 3.802 ms median remount |
| 10,000 native selections | 6.962 ms to activate, 53.682 ms to edit, 127.357 ms to reset and undo |
| 234 KB of JSON on one line | 26.193 ms median per key, 1.916 ms median sync |
| 41 native theme previews | 4.210 ms median, 12.974 ms p95 |

### Agent and tile integration

A separate release harness used a temporary library, a hidden native window and a preauthorized local connection. The packaged CLI and MCP adapter agreed on all 88 methods. In a race between eight clients editing one revision, exactly one write committed. A 50-step transaction was undone and redone as one change. The stream round-tripped a UTF-8 payload, and an event subscriber received the changed block ID without the note body. These checks bypassed the interactive grant dialog.

Three fresh runs replaced and read back 187,000 UTF-8 bytes over the local socket, with median round trips of 71.04 ms to replace and 5.23 ms to read. Each run then made 120 changes to a 32-tile layout, alternating nesting, swapping, resizing and rotating. Median round trip was 4.36 ms and median p95 was 7.10 ms. The test checked tree validity after every command, verified the underlying block order, added a 33rd block to trigger list mode and verified that undo restored the arrangement. These times include local request handling and exclude screen presentation.

## Earlier 499-test build

All 499 application tests passed in debug and release. The icon package passed its separate test. The arm64 app was ad-hoc signed, archived, extracted and verified with `codesign --verify --strict`. The extracted executable matched the working app byte for byte.

Each figure is the median of the corresponding statistic from three runs of the extracted app on an Apple M5 Pro running macOS 27.3. These are elapsed times inside the benchmark. Input measurements exclude subsequent idle layout. Median peak resident memory for the stress process was 222 MiB.

| Workload | Elapsed time |
| --- | --- |
| Short text insertion and view update | 0.088 ms median, 0.175 ms p95 |
| One-row scroll in 10,000 blocks | 0.176 ms median, 0.312 ms p95 |
| Search miss in 10,000 blocks | 0.700 ms median, 0.797 ms p95 |
| Edit and sync 96 KB of JavaScript | 1.147 ms median |
| Newline near start of 1,031,250 bytes immediately after opening | 0.966 ms median |
| 100,000 blocks, 500 distant jumps | 1.058 ms median, 1.516 ms p95, 1.823 ms p99, 11 mounted editors at peak |
| 240 resizes across the sidebar breakpoint | 2.625 ms median, 9.854 ms p95, 12.972 ms p99 |
| Open 1.04 MB of wrapped text | 16.907 ms initial layout, 239.127 ms including exact wrapping |
| Resize that 1.04 MB block | 0.247 ms median per step, 0.996 ms on release, 2.248 ms largest idle slice, 145.288 ms total from release to exact height |
| 100 Math lines | 0.285 ms median sync, 3.737 ms median remount |
| 10,000 native selections | 6.815 ms to activate, 54.589 ms to edit, 134.453 ms to reset and undo |
| 234 KB of JSON on one line | 27.860 ms median per key, 2.147 ms median sync |
| 41 native theme previews | 5.459 ms median, 17.989 ms p95 |

In a single pre-review run, the 1.04 MB block took 41.583 ms to mount and 169.325 ms of uninterrupted work when the drag ended. Scratch now estimates the height and lets input take priority between layout slices. Total time to exact wrapping in an interactive session depends on input and scheduling. TextKit can still lay out an entire paragraph in a single slice, which explains the much larger cost of unbroken JSON.

The sidebar breakpoint and immediate newline tests were slower than the older 340-test checkpoint below. The immediate newline test now begins while wrapping is pending. Host load also varied across runs, with the resize p95 ranging from 7.685 to 11.674 ms.

## Previous performance checkpoints

The figures below belong to the earlier 340-test build. They are included for context. The current workload measures initial display preparation separately from full wrapping.

### Common actions

Median of three release runs on the same Mac, in microseconds. The first two columns are the original paired performance checkpoint. The next pair covers the second performance review. The final column covers the earlier Settings and typography changes with the default Comfortable layout and native materials. The synthetic text workload is the same, though the JSON representation evolved between checkpoints.

| Operation | Original | First optimization | Before second review | After second review | Previous build |
| --- | ---: | ---: | ---: | ---: | ---: |
| Newline near start of 1,031,250-byte block | 147554 | 113 | 162 | 131 | 134 |
| Edit and sync 96 KB JavaScript | 10244 | 862 | 1035 | 882 | 837 |
| Open 96 KB JavaScript | 19768 | 13655 | 15760 | 14667 | 14056 |
| Search miss across 10,000 blocks | 7405 | 618 | 974 | 622 | 963 |
| Text undo or redo | 1595 | 273 | 555 | 382 | 335 |
| One-row scroll | 238 | 141 | 155 | 149 | 156 |
| Distant viewport jump | 1095 | 1066 | 1335 | 1197 | 1106 |
| Short TextKit insert and update | 77 | 78 | 84 | 85 | 83 |

The packaged app's 95th percentile was 113 µs for short insertions and 1.372 ms for distant jumps. Compared with the previous visual pass, median resize cost rose from 1.543 to 1.624 ms and the 95th percentile fell from 4.273 to 2.598 ms. The 10,000-block search miss rose from 600 to 963 µs. These are separate runs, so the measurements alone cannot identify the cause. Those benchmarks use the default glass sidebar where supported, with background transparency and blur off. They exclude the window server's compositing work.

### Heavy workloads

The following figures use the median of three runs of the packaged app. The 10,000-line copy baseline was one run before the second review.

| Workload | Result |
| --- | --- |
| 100,000 blocks, 500 distant jumps | 0.829 ms median, 0.924 ms p95, 1.056 ms p99, 11 mounted editors at peak |
| 240 window resizes across the sidebar breakpoint | 1.624 ms median, 2.598 ms p95, 6.974 ms p99 |
| 1.04 MB wrapped text during live resize | 0.170 ms median per layout step, then 122.971 ms to settle the exact height |
| Return to a retained 1.04 MB block | 0.034 ms median, compared with 238 ms for a cold mount |
| Copy a 10,000-line emoji rectangle | 0.149 ms, previously 1,264 ms |
| Copy lines from 10,000 cursors | 0.147 ms, previously 2,379 ms |
| Move 10,000 cursors right or down | 1.129 ms or 1.068 ms in the selection model |
| 10,000 native selections in one editor | 6.495 ms to activate, 50.028 ms to replace, 116.319 ms to clear and undo |
| Search and preview with 3,000 adjacent tags | 0.408 ms |
| 40 single replacements on 252 KB | 4.240 ms total, 2,960 bytes of recorded history |
| 20 backward whole-word searches among 20,000 hits | 1.580 ms total |
| 41 live theme previews on three sample blocks | 3.221 ms median, 3.795 ms p95 |

The main remaining costs are cold layout of large blocks, exact layout after resize, massive native selections and a single very long paragraph. A 234 KB unbroken JSON line took 24.545 ms per key plus 1.909 ms to sync. In the previous visual pass the 100,000-block and large-editor suite peaked at about 219 MiB resident memory. The large-editor cache retains up to two extra offscreen text editors, each limited to 2 MiB of source, to reduce repeat layout.
