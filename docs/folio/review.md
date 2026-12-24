# Folio quality and performance review

The review covered the native reader, language implementation, agent workflow and release package. Gemini Neon High reviewed interaction and presentation. Claude Opus 5.6 High reviewed correctness and performance. I reproduced issues in native readers and release workloads, made the changes below, and checked the resulting build.

## What changed

| Finding | Change | Verification |
| --- | --- | --- |
| A missing `::end` could swallow a following claim and its failed check. A bad ledger could hide valid assignments. | Recover at the next directive and retain the underlying table on queue errors. | Malformed component followed by a failing claim and a valid component. A separate test keeps a valid assignment visible beside a malformed row. |
| Clicking a stepper twice could open source. Rerendering lost keyboard focus. | Resolve controls before double-click navigation and restore the matching action by origin and label. | Tests cover activation, Tab order, selected range, reversal and Undo. |
| Slider movement needed continuous feedback and a single Undo. | Track the original range and pointer position until release. Escape restores the current saved projection. | Tested provisional drag values, an agent read during the drag, cancellation, commit and Undo. |
| Actions on quoted lines overlapped. Some attributes leaked onto all following paragraphs. | Map each quoted row separately and clear inherited attributes with every new run. | Checked Unicode quote targets, specific actions over broad jumps, code shading and native captures. |
| Custom UI had duplicate controls, meaningless percentages and raw backing tables. | Added `::data`, reserved percentages for progress bars, improved narrow layout and added a visible clipping warning. | [Studio reader](../images/folio-studio.png) and [Evidence Review reader](../images/folio-evidence.png). |
| A failed expression and repeated scenarios decoded the same input hundreds of times. | Keep decoded tables across errors and sections. Invalidate named results when switching rows. Cache linked headings and the source names behind each mounted document. | Equivalent release workloads and source-change tests. |
| The agent received a whole page to inspect a one-line edit and could miss populated controls. | `folio.try` returns changes and checks by default. `folio.read` omits navigation actions by default. Both accept `detail=full`. `folio.brief` includes populated fields with guarded literal spans. | Tested read, simulated edits, stale revisions, proposal creation and tool discovery. |

## Measured costs

The same stress harness ran on the pre-optimization snapshot and the updated release extracted from the ZIP. Times below are milliseconds, in **median / p95** order. The first iteration warms up the test. Values describe individual local runs. They exclude screen presentation, disk saves and external model calls.

| Workload | Before | Updated release |
| --- | ---: | ---: |
| 500 input rows, 128 repeated sections with three calculations each | 29.481 / 30.532 | 0.898 / 1.023 |
| 500 input rows, 40 expressions waiting for a missing answer | 3.918 / 4.177 | 1.271 / 1.683 |
| 100 input rows, 20 calculations, projection only | 0.036 / 0.056 | 0.043 / 0.081 |
| Same 20 calculations, mounted reader | 0.482 / 0.740 | 0.644 / 0.874 |
| 2,000-line projection | 0.698 / 0.776 | 0.681 / 0.753 |
| Interactive print example, redraw at another width | 1.526 / 1.872 | 1.555 / 1.917 |
| Interactive print example, mounted update | 1.786 / 2.267 | 2.002 / 2.464 |

The repeated-section median improved about 33×. Some smaller workloads measured slightly slower in the packaged run. The main performance gain is avoiding repeated table decoding. These results do not support a general 33× speedup. Run `./scratch --stress` to repeat the measurements.

## Remaining concerns

- A component is painted as an attachment. Tab and Return work, but individual controls lack native accessibility elements, a dedicated focus ring and per-control pointer feedback. Direct entry still uses a value prompt.
- Some text actions are resolved by matching rendered labels. When literal prose duplicates a short calculated value, the wrong occurrence can be highlighted. The next change should carry exact rendered ranges through parsing.
- The reader rebuilds a component on value changes. Very tall compositions clip, and each page mounts up to four custom UI sections. A virtualized renderer would let large dashboards draw only visible rows.
- Plots need more legible axes and adaptive labels in narrow tiles. The app-wide 100,000-block resize stress run also had a 21.4 ms p99. Further work should target slow frames during resizing.
- Work queues record document state. Automatic worker scheduling, authenticated reservations, blind review and executing a model from the document remain outside this build.
