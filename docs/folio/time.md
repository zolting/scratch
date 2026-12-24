# Folio timelines

A timeline moves one ranged value through its range, so a page can show how something changes over time. Everything that uses the value follows: metrics, progress bars, conditions, plots and prose.

```text
::let phase = 0 from 0..100
::timeline phase duration=12 loop=true

::ui
slider bind=phase | Phase
progress value={{phase / 100}} | Cycle
::end
```

The line appears as **Play phase** · 12 seconds · loops. Nothing starts until you choose **Play**.

## Syntax

`::timeline name duration=seconds loop=true`

| Part | Meaning |
| --- | --- |
| `name` | A `::let` in the same note with a whole-number range, such as `0 from 0..100` |
| `duration` | Seconds for the whole range, from 0.1 to 3600. Required |
| `loop` | `true` or `false`. Without it, playback stops at the end of the range |

A mistake leaves the line visible as written and adds a page diagnostic. If the `::let` has a label in quotes, the button uses it.

## Playing

- **Play** starts from the value in the source. At the end of the range it starts again from the beginning.
- **Pause** holds the value on the page. **Play** continues from there.
- Drag a slider bound to the value to scrub. You can also drag the value where it appears in prose. Dragging ends playback, and releasing saves the new value as one undoable edit. **Play** then starts from it.
- Other controls work while a timeline plays or is paused. Stepping the value or pressing a button that sets it also ends playback and saves.
- One timeline plays at a time.

Playback never changes the note. The source, undo history, autosave, exports and agents keep the saved value throughout. Ending playback shows the saved value again.

Playback ends when you edit the page, change something it reads, select another block, open its source, fold it, switch notes, or scroll far enough for the block to unload. It waits, without losing its place, while the page is out of sight or a dialog is open.

## Limits

- Only the page you are playing follows the value. Other blocks that reference it keep the saved value.
- The value moves in whole steps. Use a wider range for smoother motion: `0..100` over 12 seconds gives about 8 steps a second.

- The renderer caps playback at 30 updates per second and slows down for expensive pages. Paused timelines schedule no frames.

## Sample a measured series

Use `interpolate(#pass.minute, #pass.light, phase)` for a straight line between each pair of readings. Both columns must be numeric and the same length, with strictly increasing input coordinates. Outside the measured interval the result stays at the nearest endpoint. [Orbit](../../Demos/Next/Orbit.folio) uses this to place a dot on the light curve.
