# Media-library, retiming and settings checkpoint

November 27, 2026. Implements substantial parts of the first three workstreams
and selected creator/delivery work in [the completion plan](NEXT-STEPS.md). It
retains every unfinished requirement in [ROADMAP.md](ROADMAP.md).

## Media library and saving

- Import enters a project-owned library by default; Settings can enable immediate
  timeline placement. Existing import APIs remain available.
- Thumbnail/list views, search, type filters, name/duration/kind/import-order sort,
  folders, favorites, editable names and source metadata.
- Native video/audio/image source previews; numeric and transport-position In/Out
  selection, persisted source ranges and explicit compatible-track placement.
- Project-scoped bounded drag payloads; timeline placement previews validate the
  same candidate as commit. Headers, incompatible/locked tracks, collisions,
  foreign projects and multicam-member ambiguity reject placement.
- Unused-item removal never deletes originals and protects source dependencies.
- Save is directly available in the toolbar; Save As, recent projects, portable
  collection and unsaved-change protection remain available. Settings separate
  named-project autosave from recovery checkpoints.
- Switching projects cancels and clears the old import without leaving the new
  project busy or letting late cleanup clear a newer job.

## Music and timeline

Audio looping creates ordinary editable clips on alternating lanes where needed.
Choose 2–128 total passes, zero-to-half-duration crossfade, and linear or
32-segment equal-power fade shape. Source windows/DSP remain explicit, other
material is not overwritten and the operation undoes as one edit. Existing volume
points are preserved with zero crossfade; positive crossfades require removing
those points first. Linked/grouped/multicam clips require explicit preparation.

Reverse and continuous start/end speed ramps support ordinary audio and detached
video-backed audio at 1×. Ramps are varispeed (pitch follows speed), not pitch-locked
or optical-flow video retiming. Rates are 0.25×–4× with a source window up to one
hour. Bounded native PCM reads, a 32-tap antialias resampler, dedicated I/O workers,
progress and cancellation prepare a required WAV outside disposable caches.

Prepare, audition and Apply retain the original window and editable recipe.
Changing parameters cancels stale preparation; Apply validates the captured
project. Links/groups/multicam, source markers and source-clock effects/animation
are rejected instead of silently remapped. Existing timeline envelopes and DSP
remain; full-length prepared clips can regenerate from the original source.
Trimmed/split derivatives must be restored before editing their recipe.

Schema 12 protects these required processed-media semantics. Versions 1–11 migrate;
older readers cannot silently discard the new recipe. Collection shares source
provenance while carrying independent prepared files. Explicit prepared-WAV relink
checks type/duration. Clipboard dependencies and recipe IDs remap safely across
projects. Required files are excluded from cache cleanup.

Ordinary clip move/trim ghosts now validate locks, collisions and source bounds
before release. Invalid candidates show feedback; Escape cancels. Release rejects
stale document baselines and commits one undoable candidate. Existing numeric and
keyboard editing remains available.

## Functional settings and delivery

Searchable categories: General, Projects, Editing, Playback, Audio, Storage, Export.
Controls cover import behavior/still duration, autosave interval, new-project canvas
and exact frame rate, snapping/tolerance/grid, waveform/filmstrip display, workspace
reset, proxies, safe guides, monitor-only volume, metronome, transcription language,
cache budget/cleanup and export defaults.

Project settings support common SD/HD/QHD/DCI/4K/5K/6K/8K, portrait, square, social
and cinema presets plus custom dimensions/rational rates. Explicit canvas and rate
intent survive first-video import. Dimension bounds are 2–16,384 per axis with a
33,554,432-pixel renderer budget; standard 8K fits. Video encoders additionally
require supported even dimensions. Availability still depends on the codec/Mac.

Export supports named local presets, custom sizes and rational rates, whole/clip/
explicit start-end ranges, H.264/HEVC bitrate, AAC bitrate, caption burn-in and an
approximate compressed file-size estimate. Invalid custom ranges are rejected
before conversion rather than silently clamped. Writer media timescales preserve
rational frame clocks; tests compare decoded presentation intervals, not average
nominal frame rates on short clips with partial ending frames.

File > Export Current Frame writes a full-quality composited PNG, independently
of viewer guides/audition/monitor volume. Original/prepared files are protected;
sibling staging preserves an existing destination on failure or cancellation.

## Text discovery and reuse

The font picker previews the selected words in installed fonts and provides local
favorites/recents. Missing saved font names remain preserved. Saved title/caption
appearance presets reuse font/size/colors/background/outline/spacing while keeping
target words, position, cue/word timing, animation clocks, transforms and effects.
Preset stores validate bounds, names and schema and retain unreadable/future data.
No fonts or third-party preset assets are bundled.

## Verification and limits

The full native/helper suite passes 406 tests across 15 suites. Final command,
optimized-build and inspection evidence is recorded in [VERIFICATION.md](VERIFICATION.md).
Native checks include real WAV import/collection/range placement, decoded loop
continuity, reverse/ramp sample mapping, sparse-gap cancellation, custom export
presentation clocks, PNG/preview pixel agreement and destination preservation.

The optimized native app builds, ad-hoc signatures verify and pinned helper
inventory/license checks pass. An independently identified inspection copy launches,
but native window automation returns `cgWindowNotFound`; no fresh manual pointer,
keyboard or VoiceOver acceptance is claimed and no product screenshot is published.

Video reverse/speed ramps, pitch-locked variable retiming, crossfades over existing
volume curves, broader animation/preset workflows, richer masks/tracking/
stabilization, master limiting/true peaks, broad format/failure/performance
matrices, real speech and usability remain open. The checkpoint does not establish
1.0 or signed/notarized distribution.

## November 28 continuation

This update extends the November 27 checkpoint. The final full native/helper
integration run passed **440 tests across 15 suites in 57.839 seconds**, including
regression checks for stale scope results and immediate panel restart. The two
optional skips are listed in [VERIFICATION.md](VERIFICATION.md).

### Timeline and visual control

- The numeric property graph displays evaluated linear, eased and hold curves.
  Multi-key edits preview locally and commit as one undoable change, with bounds,
  crossing and stale-document checks. Group interpolation validates and publishes
  one replacement document.
- A single ordinary, unlinked and ungrouped clip can move between unlocked tracks
  of the same kind when the destination is valid. Option-arrow nudges by frames;
  Option-Shift-arrow nudges audio by samples. Source trim-frame preview is bounded
  and coalesces requests while keeping only the newest pending frame.
- Source-only speech isolation prepares from neutral source audio, bypassing project
  master gain, track mute and other project mix processing. Peak normalization keeps
  required source dependencies and removes incompatible visual/property curves.

### Master audio and export queue

- Schema 13 adds saved master attenuation from −60 to 0 dB. The value is applied
  consistently to playback, export and loudness measurement. Loudness review can
  apply attenuation with a sample-peak headroom option; there is no master boost,
  master limiter or true-peak guarantee.
- Batch export snapshots the project and options per item, runs sequentially by
  default, admits at most 32 unfinished jobs and retains at most 128 history items.
  Each render stages to a unique temporary path and moves into place without
  replacing a destination that appeared after enqueue. Cancellation waits for
  renderer cleanup; quit can wait for active exports or cancel and wait before exit.

### Video scopes

The viewer offers histogram, waveform and RGB parade views from the current
composited frame, sampled only while the panel is visible at up to 2 Hz. The bounded
analysis represents sampled SDR Rec.709 code values; it is not calibrated, HDR-aware
or a full-resolution measurement instrument. Scope display does not modify the
project.

The final optimized app build passed in 38.09 seconds with strict signing and helper
verification. No fresh manual UI acceptance, public screenshot, hosted CI run or
release is claimed.
The wider format, failure, accessibility, usability and performance gates remain
open.
