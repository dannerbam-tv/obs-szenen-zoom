# OBS Szenen-Zoom

🇬🇧 **English** · 🇩🇪 [Deutsch](README.de.md)

**Zoom, rotate, move, stretch and tilt scenes and sources in OBS Studio in 3D perspective. Everything is animated and works with hotkeys and the Elgato Stream Deck.**

> ℹ️ The script's interface inside OBS is in German. This README gives the English meaning of each German label, for example *Ziel* = target and *Zurücksetzen* = reset.

---

## Features

- **5 targets** (*Ziel*, a scene and a source inside it), each with **8 presets**
- Each preset sets all of these **at once**:
  - Zoom
  - Rotation
  - Position (X/Y)
  - Stretch (width/height in %) and mirroring
  - Perspective: 3D tilt up/down and left/right, perspective strength
  - optionally the mask: size, position, corner radius
- **Smooth animation** with adjustable duration and easing (smooth, ease-out, linear)
- **Capture the current view with one click.** Arrange the source with the mouse in OBS, then click *„📍 Aktuelle Ansicht übernehmen“* (capture current view)
- **Toggle:** Pressing the same preset again returns to normal. This can be turned off.
- **Tidy settings:** Each preset can be expanded and collapsed, one at a time or all together
- **Mask:** rectangle with rounded corners or circle/ellipse, soft edge, border with color. It can replace an "Advanced Mask" filter on a webcam, for example. The mask tilts along with the perspective.
- **Hotkeys for everything:**
  - 40 fixed preset hotkeys (target 1–5 × preset 1–8)
  - reset per target
  - presets for the scene that is currently live
  - single steps: zoom +/-, rotate, move, tilt

## Requirements

- **OBS Studio** 28 or newer (Windows, macOS, Linux)
- For **perspective and mask**: the **[Shader Filter (obs-shaderfilter)](https://github.com/exeldro/obs-shaderfilter)** plugin by Exeldro.
  Zoom, rotation, position and stretch also work without it.

## Installation

1. Download `obs-szenen-zoom.lua`.
2. In OBS, go to **Tools → Scripts → "+"** and select the file.
3. Optional: install the *Shader Filter* plugin and restart OBS.

## Setup

1. **Choose a target:** In the script window, pick a target (1–5) under *„Ziel bearbeiten“* (edit target). Enter the **scene** (*Szene*) and the **source** inside it that should move (*Quelle darin*). This can be a nested scene, a camera or a screen capture.
   *Tip:* To zoom a whole scene, add it as a source to an output scene (*Add source → Scene*).
2. **Set up presets:** Open a preset with *„▸ Preset X aufklappen“* (expand preset X) and type in the values. Or move, scale (hold Shift to stretch freely) and rotate the source with the mouse in the OBS preview, then click **„📍 Aktuelle Ansicht übernehmen“**. Click **„▶ testen“** (test) to try the preset right away.
3. **Mask / perspective:** On the target, click **„Effekt-Filter (Perspektive + Maske) an Quelle anlegen“** (add effect filter to source). Then right-click the source → *Filters* → **„Szenen-Zoom Effekt“** and set the mask, corner radius and border with a live preview. This is the **base mask**.
4. **Mask per preset (optional):** In a preset, tick *„Maske in diesem Preset ändern“* (change mask in this preset) and set width, height, position and corner radius. The mask is then animated along with the preset. Resetting brings the base mask back. *Capture current view* also captures the mask from the filter.

> **Note:** The script sets the source's alignment to center and turns off its bounding box, so zoom and rotation happen around the center of the image. Zoom 1.0 means the source fits the canvas exactly.

## Hotkeys and Stream Deck

In **Settings → Hotkeys**, search for "Szenen-Zoom":

| Hotkey | Effect |
|---|---|
| `Szenen-Zoom: Ziel X – Preset Y` | Preset Y of target X, whichever scene is live |
| `Szenen-Zoom: Ziel X – Zurücksetzen` | Reset target X to normal |
| `Szenen-Zoom: Preset Y (laufende Szene)` | Preset Y for the target of the scene that is currently live |
| `Szenen-Zoom: Zurücksetzen` / `Alle zurücksetzen` | Reset the live scene / reset all targets |
| `Zoom +/-`, `Drehen`, `Verschieben`, `Perspektive kippen` | Single steps (zoom, rotate, move, tilt), step size adjustable |

**Stream Deck:** Give each hotkey a key combination, for example `Ctrl+Shift+F13`. In the Stream Deck software, put the **System → Hotkey** action on a key and enter the same combination. With many presets, **one folder per target** keeps things clear.

## Troubleshooting

- **Source disappeared or can't be grabbed:** Click *„Alle Ziele zurücksetzen“* (reset all targets) in the script window. Or right-click the source → *Transform → Reset Transform*.
- **Perspective/mask has no effect:** Check that the *Shader Filter* plugin is installed. If it is missing, the script window shows a warning at the top.
- **See log messages:** *Tools → Scripts → Script Log*.
- **Updating from an older version:** Close OBS before replacing the file. An old filter named "Perspektive (Szenen-Zoom)" is removed automatically.

## License

[MIT](LICENSE): free to use, modify and share, including commercially. The license notice must be kept.
