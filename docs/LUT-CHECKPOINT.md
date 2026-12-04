# Local color-look import — December 4

## Completed slice

- [x] Named **Color looks** tool above the timeline, searchable by LUT, cube,
  import, color lookup table and grade.
- [x] Local read-only `.cube` import; background parsing, cancellation and
  selection/document revalidation before applying. No account or upload.
- [x] Custom strength slider/exact value/fine nudges, bypass, replace and remove.
  Multiple imported looks compose in their displayed order. Strength is available
  through the existing Keyframes tool.
- [x] Immutable embedded color data survives save/reopen, clip duplication/split,
  undo and both clip/effect clipboard pathways without the original LUT file.
- [x] Shared native renderer for timeline preview, look previews, adjustment
  layers and export; real decoded ProRes preview/export comparison.
- [x] Schema 21 and versioned effect clipboard prevent older builds from silently
  dropping the new color processing. Legacy projects and non-LUT effect
  clipboards remain readable; invalid modern data never falls back to legacy.

## Supported format and limits

This slice supports **display-referred SDR sRGB 3D `.cube`** tables, 2–65 points
per side. UTF-8 source text is bounded to 16 MiB. `TITLE`, `LUT_3D_SIZE`, comments,
`DOMAIN_MIN 0 0 0` / `DOMAIN_MAX 1 1 1`, and `LUT_3D_INPUT_RANGE 0 1` are handled.
Repeated/conflicting headers, wrong sample counts, nonfinite/out-of-range values,
1D/shaper tables, nondefault domains and additional directives are rejected.

Inputs and outputs must lie in 0–1. A `.cube` extension does not identify a camera
log transform or working gamut; the importer does not guess those meanings.
Camera-log/shaper, wide-gamut/HDR and nondefault-domain LUT workflows remain open.

Embedded LUT data has a 64 MiB document budget. The effect clipboard supports
8 MiB encoded payloads, sufficient for one 65-point cube. An oversized copy
reports the limit without clearing the existing clipboard. Payloads validate
once on parse/decode; normal slider edits do not rescan every table sample.

## Evidence

- Full working-tree suite: **538 tests in 15 suites passed** with
  `scripts/test.sh --no-parallel`.
- Final UI/clipboard checks: **5 passed**, including an additional clip-copy and
  strength-animation-availability regression added after the full run.
- Seven parser/persistence/native-render checks passed, including malformed
  payloads, 65-point tables, aggregate budget, legacy decoding, split/undo,
  identity/channel mapping, strength, bypass and alpha preservation.
- A midpoint table verifies encoded-sRGB 0.5 maps near linear 0.214, rather than
  0.5. Lifted blacks do not create opaque pixels from transparent inputs.
- An actual source `.cube` is parsed, saved in a project, deleted, then the
  reopened adjustment-layer preview and decoded ProRes export agree.
- `scripts/build-app.sh` passed optimized compilation, helper checks and ad-hoc
  signature verification. Existing deprecation/concurrency warnings remain.
- Independent read-only review found no actionable defect and identified the
  color-space/transparent-black test gap; both checks were added and passed.

These checks describe the complete working checkout, including separately ongoing
retiming/master-audio work. No new running-app screenshot or usability-study
claim is made. Stabilization, tracking, voiceover/ducking and broader release
acceptance remain on ROADMAP.md.

## Implementation references

Apple documents the [Core Image color-cube layout](https://developer.apple.com/documentation/coreimage/cicolorcubewithcolorspace/cubedata)
as Float32 RGBA with red varying fastest; the native
[color-space-aware filter](https://developer.apple.com/documentation/coreimage/cifilter-swift.class/colorcubewithcolorspace())
provides the shared renderer. Imported color data is embedded in `EffectInstance`
inside project JSON, rather than stored as a fragile external LUT URL.
