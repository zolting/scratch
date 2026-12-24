# Ringwatch

Plan a 90-minute observing run for a fictional planet. The measurements and camera model are simulated. The illustration is bundled with the library.

## Try it in Scratch

From this folder on macOS, with Scratch installed, start a fresh copy of the library. From a source checkout you can replace `-a Scratch` with `../../Scratch.app`.

```sh
dest=$(mktemp -d "$HOME/Ringwatch.XXXXXX")
ditto Library "$dest"
open -n --env "SCRATCH_FILE=$dest/Folio.json" -a Scratch
```

1. Choose **Long** under Camera. The red bars mark frames that would clip. The run now takes 136 minutes.
2. Choose **Violet**. The sensor can handle the signal, but the run still exceeds your slot.
3. Click **Use 105 frames** under Fit the session. The camera now fits the slot with 45 seconds to spare.
4. In the fieldbook, choose **Egress**, enter your name under Shift handoff and switch on **Capture the last five flat fields**. Watch the handoff change.

Select a tile and press **⇧⌘M** to see the Folio source. Change the brightness at 00:30 in the Sky table from 115 to 80 and switch back. The peak moves to midnight.

Scratch saves interactions in your library copy. Fieldbook.folio and Exposure.folio contain the starting text. Open Scratchpad for ten more examples.
