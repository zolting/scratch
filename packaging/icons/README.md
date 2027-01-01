# Scratch app icons

Scratch ships with **Slipstream in Junction Day**. Navy lines part around a vermilion square. **Passing Square** bends a checkerboard around the same accent. The icon stays fixed when you change the editor theme.

Choose a preview for the 1024 px PNG, or use the Mac link for a multi-resolution ICNS.

| Palette | Slipstream | Passing Square |
| --- | :---: | :---: |
| Junction Day | [<img src="../../docs/images/icon.png" alt="Slipstream in Junction Day" width="112" height="112">](../../docs/images/icon.png)<br>[Mac](../macos/Scratch.icns) · [PNG](../../docs/images/icon.png) | [<img src="passing-square-junction-day.png" alt="Passing Square in Junction Day" width="112" height="112">](passing-square-junction-day.png)<br>[Mac](passing-square-junction-day.icns) · [PNG](passing-square-junction-day.png) |
| Junction Night | [<img src="slipstream-junction-night.png" alt="Slipstream in Junction Night" width="112" height="112">](slipstream-junction-night.png)<br>[Mac](slipstream-junction-night.icns) · [PNG](slipstream-junction-night.png) | [<img src="passing-square-junction-night.png" alt="Passing Square in Junction Night" width="112" height="112">](passing-square-junction-night.png)<br>[Mac](passing-square-junction-night.icns) · [PNG](passing-square-junction-night.png) |
| Marker | [<img src="slipstream-marker.png" alt="Slipstream in Marker" width="112" height="112">](slipstream-marker.png)<br>[Mac](slipstream-marker.icns) · [PNG](slipstream-marker.png) | [<img src="passing-square-marker.png" alt="Passing Square in Marker" width="112" height="112">](passing-square-marker.png)<br>[Mac](passing-square-marker.icns) · [PNG](passing-square-marker.png) |
| Nocturne | [<img src="slipstream-nocturne.png" alt="Slipstream in Nocturne" width="112" height="112">](slipstream-nocturne.png)<br>[Mac](slipstream-nocturne.icns) · [PNG](slipstream-nocturne.png) | [<img src="passing-square-nocturne.png" alt="Passing Square in Nocturne" width="112" height="112">](passing-square-nocturne.png)<br>[Mac](passing-square-nocturne.icns) · [PNG](passing-square-nocturne.png) |
| Galley | [<img src="slipstream-galley.png" alt="Slipstream in Galley" width="112" height="112">](slipstream-galley.png)<br>[Mac](slipstream-galley.icns) · [PNG](slipstream-galley.png) | [<img src="passing-square-galley.png" alt="Passing Square in Galley" width="112" height="112">](passing-square-galley.png)<br>[Mac](passing-square-galley.icns) · [PNG](passing-square-galley.png) |
| Darkroom | [<img src="slipstream-darkroom.png" alt="Slipstream in Darkroom" width="112" height="112">](slipstream-darkroom.png)<br>[Mac](slipstream-darkroom.icns) · [PNG](slipstream-darkroom.png) | [<img src="passing-square-darkroom.png" alt="Passing Square in Darkroom" width="112" height="112">](passing-square-darkroom.png)<br>[Mac](passing-square-darkroom.icns) · [PNG](passing-square-darkroom.png) |

## Use another icon

- **Mac** · Save the ICNS file. Select Scratch.app in Finder, press **⌘ I**, then drag the ICNS onto the small icon at the top of the Info window. To revert, select that icon and press Delete.
- **Linux** · Save the PNG in a permanent location and point the `Icon=` entry of your local desktop launcher at its absolute path.

## Regenerate

Run from the repository root with the [pinned Blood toolchain](../../tools/icon/package.blood).

```sh
cd tools/icon
blood pkg fetch
../../tools/blood-queue test
../../tools/blood-queue run --release
```

The [generator](../../tools/icon/main.blood) draws both marks at 16, 32, 64, 128, 256, 512 and 1024 px. At small sizes Slipstream uses wider strokes and more space between lines. Passing Square uses larger checks at 16 px. Each PNG matches the largest image embedded in its ICNS.
