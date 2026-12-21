# Current status

Pre-1.0 native Mac editor. The source preview `0.1.0-alpha.1` remains separate from
current development and does not establish a signed consumer release.

The [December 3 finishing checkpoint](FINISHING-CHECKPOINT.md) is the latest
feature summary. [Verification](VERIFICATION.md) records actual checks and limits;
[the requirement register](ROADMAP.md) retains unfinished scope.

## Integrated

- Native large viewer, layered timeline, contextual inspectors, remembered layout,
  undoable edits, markers, snapping, waveforms and filmstrips.
- Persistent searchable media library with folders/favorites/source previews and
  In/Out placement; import-only organization and compatible-track dragging.
- Move/trim/split/slip/roll/ripple/insert/overwrite, link/group/detach, ordinary track
  duplication and validated candidate feedback with cancellation/stale protection.
- Multicam sync/correction/switching/refinement with separate persistent master audio;
  saved master attenuation is shared by monitoring, export and loudness measurement.
- Beat analysis, musical grids/metronome, audio loops/crossfades, constant retiming,
  freeze extension, prepared audio/video reverse and speed ramps, and pitch-locked variable audio retiming.
- Fades/automation, gain/pan/channels/EQ/clip limiter, mix sample peaks and integrated
  loudness, oversampled true peaks and optional post-mix limiting.
- Shared color/effects/transitions/adjustment layers; RGB curves/levels/HSL/white
  balance; transforms/crop; titles/captions/word timing, stickers/shapes/drawing.
- Static rectangle/ellipse clip masks with inversion, feathering, inspector values
  and direct viewer move/resize controls.
- Motion/property keys, editable numeric property graphs, grouped atomic interpolation,
  and bounded compatible key copy/paste; font previews, favorites/recents and saved
  title/caption appearance styles.
- Project-wide missing-font review and explicit replacement across unlocked titles
  and captions, preserving locked references and individual timing/style fields.
- Named local transform-motion presets with visible-key capture and playhead
  application, preserving individual clip content and the target animation clock.
- Explicit duration-driven Stretch with represented rate/duration review for ordinary
  audio/video clips; source windows and the existing constant-rate automation mapping persist.
- Audio crossfades over authored volume automation, with a separate visible loop
  fade, editable volume points and preservation through ordinary trim/split/retime.
- Schema-22 projects with legacy migration/future-version protection, autosave and
  recovery, references/relink/portable collection and protected derived sources.
- Searchable functional settings, custom project/export resolutions and rational
  rates, named export presets/bitrates/ranges/captions and composited PNG frames.
- Sequential batch export from immutable project snapshots, with bounded queue/history,
  no-overwrite staged delivery and deferred quit handling.
- SDR histogram, waveform and RGB parade scopes sampled from the current viewer frame
  at up to 2 Hz while visible.
- Green/blue/custom chroma key with tolerance, softness, spill reduction and bypass;
  ten track blend modes shared by preview/export, transitions, duplication and
  versioned clip clipboard round-trips.

## Remaining work

The [completion plan](NEXT-STEPS.md) retains the ten workstreams. In particular:

- Broader prepared retiming for grouped and multicam edits, animated properties and
  source-clock effects.
- Complete real-footage timeline pointer/keyboard acceptance and broader preview
  performance checks.
- Broader animation/preset workflows and real speech QA.
- Track processing, voiceover/cleanup/ducking, animated/custom masks, chroma-key edge quality,
  tracking/stabilization, camera-log/HDR LUT workflows and calibrated/HDR scopes.
- Broad mixed/VFR/HDR/codec/long-project and corrupt/full-disk/disconnected-drive matrix.
- Full keyboard/VoiceOver/Reduce Motion, musician/student usability, M1 16GB and
  adaptive-quality measurements, and all three demonstrated owner workflows.
- Signed/notarized consumer installation when distribution credentials are available.

Implemented controls and synthetic fixtures do not close these broad gates. The
older planning percentage is historical and has not been reassessed. Historical
implementation/validation records remain in PROGRESS.md and VERIFICATION.md.

Latest completed slice: [local SDR color-look import](LUT-CHECKPOINT.md), with
portable embedded `.cube` data, direct controls and decoded preview/export tests.
