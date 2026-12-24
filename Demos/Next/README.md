# Nine live documents for Scratch

The library opens on **Signal Lab**. Adjust Gain inside the flowchart or toggle the limiter. Scrub the waveform and play the channel mix transition. Pinch to zoom and scroll to pan. **⌥-double-click** restores the view. On the right, inspect the simulated processing trace. Click the pie in Export path to open the linked diagram.

Open **Flight Deck**. Click North or South, play the signal and drag Detail past 125%. ⌘-drag a node to move it or drop it on another node to connect them. Undo works for both gestures. Flight and Dispatch share a buffer, so open the library to try the link between them.

Open **Diagrams**. Drag **Cloud cover** on the left. Both the routing diagram and the allocation chart update. The right pane shows the relay protocol and the receiver’s state transitions. Press **⇧⌘M** to see the [Mermaid source](../../docs/folio/mermaid.md).

Open **Ringwatch II**. Click **Play orbit** in the left pane. As the moon moves, watch the light curve below it. Drag the plot to stop at a particular minute. In the right pane, try a new filter or choose **Apply** under *Longest usable exposure*. Undo restores both settings together.

All observations, prices, places and release reports are fictional. Nothing here needs a network, an agent or a live account.

## Open a fresh copy

From the repository root on macOS, run this once per copy. Scratch saves your changes in the copied folder.

```sh
dest=$(mktemp -d "${TMPDIR:-/tmp}/folio-XXXXXX")
ditto Demos/Next/Library "$dest"
open -n --env "SCRATCH_FILE=$dest/Folio.json" "$PWD/Scratch.app"
```

Press **⇧⌘M** to see how a page works. Use **⌘P** to reach any buffer, even if its tab has scrolled out of sight.

| Buffer | Try this | Source |
| --- | --- | --- |
| Signal Lab | Change the gain, compare mixes and inspect a sample run | [Signal](Signal.folio), [Run](Run.folio), [trace](trace.json), [before](oldmix.mmd), [after](mix.mmd) |
| Flight Deck | Switch routes, zoom and replay a signal | [Flight](Flight.folio) and [Dispatch](Dispatch.folio) |
| Diagrams | Route a downlink and inspect its protocol | [Downlink](Downlink.folio) and [Protocol](Protocol.folio) |
| Ringwatch II | Scrub the transit, then compare three camera plans | [Orbit](Orbit.folio) and [Camera](Camera.folio) |
| Tape | Drag the two comparison markers, switch companies and replay a trading day | [Tape](Tape.folio) |
| Mission Control | Drag the outlined dot to change the latency budget, inspect run 7 and follow two parallel reviews into a release decision | [Relay](Relay.folio), [samples](samples.csv), [analysis](analysis.md), [audit](audit.md), [decision](decision.md) |
| Research Lab | Change the number of eggs with gnaw marks and check which conclusions need another review | [Research](Research.folio) |
| Field Notes | Toggle dusk and play the tide to see the causeway disappear | [Field](Field.folio) |
| Scratchpad | Drag a quantity in prose and compare two print runs. This page uses the default component styling | [Press](Press.folio) |

## Reproduce a render offline

```sh
./scratch folio render Demos/Next/Camera.folio --strict
cd Demos/Next
../../scratch folio render Signal.folio oldmix=oldmix.mmd mix=mix.mmd --strict
../../scratch folio render Run.folio trace=trace.json mix=mix.mmd --strict
../../scratch folio render Relay.folio samples=samples.csv analysis=analysis.md audit=audit.md decision=decision.md --strict
```

The library is a snapshot of the sources here. Editing a standalone file does not overwrite an open buffer.
