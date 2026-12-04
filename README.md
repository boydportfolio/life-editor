# Life Editor

[![Source checks](https://github.com/3nboyd/life-editor/actions/workflows/ci.yml/badge.svg)](https://github.com/3nboyd/life-editor/actions/workflows/ci.yml)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-33383d)
![Swift 6](https://img.shields.io/badge/Swift-6-e57546)
[![MIT](https://img.shields.io/badge/license-MIT-8bb8b0)](LICENSE)

An open-source Mac video editor for music performances, class projects and everyday
videos. A large viewer, layered timeline and direct editing keep the work in view.

**Local editing and rendering. No account, subscription, upload or watermark.**

[Build and try it](#build-and-try-it) · [What's working](#whats-working) · [Progress](docs/PROGRESS.md) · [Roadmap](docs/ROADMAP.md) · [Contribute](CONTRIBUTING.md)

## Rendered project examples

<img src="docs/images/performance.png" width="640" alt="Rendered 16:9 music project with a warm look and styled title"> <img src="docs/images/creative.png" width="202" alt="Rendered portrait project with color adjustments, an editable drawing and styled captions">

Frames from Life Editor exports: a performance title and a styled portrait edit.
[Open and reproduce these examples](docs/gallery/README.md).

## What's working

| Edit | Make it yours | Work with music |
|---|---|---|
| Layer video, audio, images and titles | Original filters and transitions | Waveforms, beat grids and markers |
| Trim, split, move and arrange clips | Styled text, backgrounds, emoji and image stickers | Volume fades, track solo and audio tools |
| Scrub and step through frames | Crop, transform and use safe guides | Synchronize and switch camera angles |
| Undo edits and recover projects | Import/export SRT captions | Keep a continuous master audio track |

Browse imported media as thumbnails or a list, search and sort it, organize folders
and favorites, and preview source In/Out selections before adding them to a track.
Imports enter the library by default; Settings can restore immediate placement.

Multicam editing includes four camera previews, reviewed waveform/timecode
alignment, optional clock-drift correction, and video/audio switching decisions.
Drag cut boundaries in the timeline or refine them numerically.
Duplicate an ordinary track to try an independent version of its edit.

Adjust RGB curves, levels and selective HSL, edit drawing strokes directly, and
apply editable rectangle or ellipse masks to clips. Key green or blue screens,
or blend visual tracks with Multiply, Screen and other modes. Match caption styles across a
track. Choose installed font families and weights, or add timed emoji and transparent
image stickers from the toolbar. Animate framing, crop and rotation with motion keys,
and choose a portrait, square, landscape or 4:5 project canvas. Social safe guides
stay out of exports. Star favorite filters or drag a filter onto a timeline clip.
Use Animate to select, copy and paste property keys between compatible clips,
or shape their timing and values in the property graph. Inspect the composited
viewer with sampled SDR histograms, waveforms and an RGB parade.

Audio clips can repeat with adjustable linear or equal-power crossfades. Prepare
reverse audio or a continuous varispeed ramp, audition it, then apply it as an
editable recipe; detached camera audio is supported. Video reverse and speed
ramps remain on the roadmap. Measure integrated loudness and apply reviewed
master attenuation to lower the whole mix.

Projects save as `.lifeedit` packages. Reference your originals or collect media
into a portable project. Preview and export use the same compositor; exports use
full-quality media and a fixed snapshot of your edit.

Settings cover project defaults, timeline display and snapping, proxies, monitoring,
transcription language, autosave and cache storage. Project and export settings
support resolution presets, custom dimensions and exact rational frame rates;
encoder availability depends on the format and Mac. Save named export presets
and reusable text styles, or favorite fonts and preview them with your own words.

Export video as H.264, HEVC or ProRes, or audio as WAV, AIFF or M4A. Choose the whole
sequence or a range, with captions burned in or a clean picture plus separately
exported SRT. Queue several saved delivery presets from File > Batch Export;
each job retains its own edit snapshot and writes a new file. Export a composited
frame as PNG from the File menu. See the [tested formats](docs/FORMATS.md) for import coverage.

## Build and try it

[0.1.0-alpha.1 source preview](https://github.com/boydportfolio/life-editor/releases/tag/0.1.0-alpha.1)
includes frozen-source instructions, checksums and known issues. A signed,
notarized app download is not available yet.

Requires **macOS 15+, Apple Silicon, and a Swift 6 toolchain with a macOS SDK**.

```sh
git clone https://github.com/3nboyd/life-editor.git
cd life-editor
scripts/build-app.sh
open 'dist/Life Editor.app'
```

Source builds do not require distribution signing credentials. For additional
format support, see the [pinned media-helper build](docs/FFMPEG.md).

### Make a first edit

1. Import footage or music with the import button or **⌘I**.
2. Select an item in Media, choose In/Out, and use **Add** or drag it to a matching timeline track.
3. Select a timeline clip to reveal the labeled editing tools above it. Choose **Trim**, drag the range handles, then **Apply trim**; use **Split** or **⌘B** to cut at the playhead.
4. Choose **Adjust** for brightness and contrast, **Filters** for a look, or **Audio** for volume and fades. Scroll or search the tool bar for Crop, Mask, Motion, Text, Track and the other editing tools.
5. Save with the toolbar button or **⌘S**, then use Export (**⌘E**) to render your video.

Normal edits preserve gaps. Same-track collisions do not silently overwrite
material, and committed edits support undo.

## Development

**Pre-1.0, in active development.** Everyday editing, multicam and creator tools
are already implemented, with broader workflow and usability validation underway.
Video reverse/speed ramps, broader loop/automation integration and parts of the
creative toolkit remain on the roadmap.

[Current progress](docs/PROGRESS.md) separates working features from remaining
work. [Verification](docs/VERIFICATION.md) records actual test results and their
limits. The [compositing checkpoint](docs/COMPOSITING-CHECKPOINT.md) describes
clip masks and current validation. [Phase 3](docs/PHASE3.md) lays out the
creator-toolkit delivery plan.
The [first public preview](docs/PUBLIC-PREVIEW.md) tracks
release checks and signing status tracked separately from the full 1.0 roadmap.

To build, test or contribute, start with [Contributing](CONTRIBUTING.md).
Original project code is MIT licensed; dependencies have
[separate notices](docs/DEPENDENCIES.md).

## Useful shortcuts

| Action | Shortcut |
|---|---|
| Import / Open / Save | ⌘I / ⌘O / ⌘S |
| Export / Project Settings | ⌘E / ⇧⌘, |
| Play/pause / frame step | Space / ← → |
| Split / delete | ⌘B / Delete |
| Duplicate / ripple delete | ⌘D / ⇧Delete |
| Marker / snapping | M / N |
| Bypass snap during drag | Option |
| Cancel a cut drag | Escape |
| Viewer focus | ⇧⌘F |
| Undo / redo | ⌘Z / ⇧⌘Z |
| Visible multicam angles | 1–4 |

[Architecture](docs/ARCHITECTURE.md) · [Project status](docs/STATUS.md) · [Full roadmap](docs/ROADMAP.md)

