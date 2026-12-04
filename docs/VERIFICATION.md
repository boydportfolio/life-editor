# Verification

Host: macOS 15.6, Apple M4, 16 GB; Swift 6.2.3 CLT compiler/SDK.
This is not an M1 benchmark. No usability or performance target is claimed met.

## November 29 — compositing and clipboard

The [compositing checkpoint](COMPOSITING-CHECKPOINT.md) integrates static masks,
basic green/blue chroma key, ten track blend modes and protected clipboard data.
The final native/helper suite passes **472 tests across 15 suites in 57.578
seconds** (`/tmp/life-compositing-full.log`) using:

```sh
LIFE_HELPER_DIRECTORY="$PWD/.local-helpers" LIFE_RUN_MEDIA_INTEGRATION=1 scripts/test.sh --no-parallel
```

The optional tests `driftSparseLongHeldBFrameRangeExportDiagnostic` and
`generateRenderedProjectGallery` remain skipped. The earlier mask-only checkpoint
passed 452 tests in 58.384 seconds. Focused checks passed 20 compositing/audio tests,
21 clipboard tests and 12 blend/clipboard tests.

Coverage includes geometry/alpha/feather/inversion, independent blend formulae,
transition-pair ordering, key/mask interaction, legacy migration/future rejection,
undo/locks/stale gestures, clipboard preservation, audio isolation and decoded
native preview/ProRes agreement. Absolute blend checks use actual color-managed
graphic inputs and decoded BGRA interpreted explicitly as Rec.709. Literal sRGB
assumptions and image-generator display-profile conversions are not the oracle.

The optimized `scripts/build-app.sh` passes in **50.98 seconds**, including strict
ad-hoc app/helper signatures and pinned LGPL helper configuration/inventory
verification (`/tmp/life-compositing-build.log`). The generated app is updated in
`dist/Life Editor.app`. No fresh manual pointer, keyboard or VoiceOver acceptance
is claimed; the earlier inspection returned `cgWindowNotFound`. No
public screenshot, hosted CI run, push, tag or release is added. Broad real-footage,
accessibility, performance and distribution gates remain open.

## November 28 — workflow expansion

The [workflow continuation checkpoint](WORKFLOW-EXPANSION-CHECKPOINT.md) records
the integrated scope. The final complete native/helper run passes **440 tests
across 15 suites in 57.839 seconds** using:

```sh
LIFE_HELPER_DIRECTORY="$PWD/.local-helpers" LIFE_RUN_MEDIA_INTEGRATION=1 scripts/test.sh --no-parallel
```

The optional tests `driftSparseLongHeldBFrameRangeExportDiagnostic` and
`generateRenderedProjectGallery` are skipped. Review found and verified fixes for
stale scope results after seeks/rebuilds and immediate panel restart. The final
suite includes the new validity and lifecycle regression check. The preceding run
passed 439 tests in 56.956 seconds.

The final optimized `scripts/build-app.sh` passes in 38.09 seconds, including
strict ad-hoc signature and pinned helper checks, with both reviewed scope fixes.
Native window automation remains
unavailable (`cgWindowNotFound`); there is no fresh manual UI acceptance or product
screenshot. Hosted CI was not rerun, and no push, tag or release was made.

The new scopes sample SDR Rec.709 code values at bounded resolution while visible;
these checks do not establish calibrated or HDR measurement. The suite also does
not close real-footage usability, VoiceOver, M1 performance or broad failure and
format-compatibility gates.

## Previous run: running-app workflow and interface audit, 2026-11-04

Full native/helper verification passes: **316 tests across 15 suites in 59.634
seconds**. The optimized app, strict ad-hoc signature and pinned helper checks pass.
The [manual audit](MANUAL-WORKFLOW-AUDIT.md) completes import/edit/music fades/title,
save/reopen/export and an independent four-camera master-audio delivery. Decoded
exports agree with saved camera decisions and preserve the independent master.
Actual UI interaction reproduces and verifies fixes for stale paused clock updates,
focused cut-field reopening, disabled accessibility controls and saved naming.
Full VoiceOver/keyboard, real-footage usability, M1 and other preview gates remain
open. Hosted CI is tracked separately; no release or tag is implied.

## Previous automated run: native reader cancellation, 2026-11-03

Full native/helper verification passes: **307 tests across 15 suites in 54.666
seconds**. The original crash reproduction passes 20 consecutive runs after the
lifecycle fix, covering 468 readers and 110,025 matched sample calls without
reader-operation/cancellation overlap. A fresh optimized build and helper/signature
checks pass. The [investigation](NATIVE-READER-INVESTIGATION.md) records the
reproduction, fix, regression evidence and separate native-navigation status.

## Previous run: creative controls checkpoint, 2026-10-28

Full native/helper verification passes: **277 tests across 15 suites in
51.220 seconds**, with sequential outer execution and pinned helpers. The optimized
ad-hoc app build passes (43.72 seconds), including bundled LGPL helper verification.
An additional high-resolution checkpoint run passes in 2.145 seconds.

Five advanced-color checks cover schema 9 persistence/future-format protection,
range/black-white ordering, grouped undo/reset, narrow 248-point controls, neutral
kernel identity, channel selectivity, alpha and native adjustment-layer
preview/ProRes agreement. Curves have five fixed input knots; HSL has six bands.
These static controls do not add general animation or Apple Photos processing.

Seven drawing checks cover stroke style/geometry/opacity, lock rejection, direct
selection and transformed coordinates, narrow inspector layout, highlighter alpha,
package reopen and decoded export. Review identified two eraser defects: normalized
distance over-erased on non-square canvases, and sparse pointer samples skipped
crossed strokes. Pixel-metric swept-segment tests now cover landscape and portrait
cases; pending outlines transform stroke widths/caps and share the eraser radius.
A read-only randomized broad-phase reproduction checked 20,000 segment pairs with
no missed candidate intersections. These fixes were independently re-reviewed.

The exact fresh-project undo test exposed independently initialized document IDs
in the UI and command state. Initializing the UI from the command document fixes
that real identity mismatch; a separate first-title edit/undo/redo regression passes.

Caption checks verify all four actual thumbnails, valid extrema, preserved
animation/effects/envelopes, lock rejection, exact cue timing/text, SRT encoding,
package data and one-action track matching. The connected styled-social fixture
combines advanced color, editable drawing and matched SRT cues, collects its media,
removes only the fixture import copy, reopens and exports. Actual overlay pixels
and representative decoded frames agree with preview.

The published 720 × 1280 portrait PNG is byte-identical to the extracted ProRes
frame at 1.75 seconds. Its generated fictional source, editable collected project
and reproducible command are documented in the [gallery](gallery/README.md).
It is rendered project output, not a running-app screenshot.

Native computer-use startup still fails on this host. Full manual app/VoiceOver,
musician/student usability, M1 measurements and remaining release gates are not
claimed complete. See [the checkpoint](CREATIVE-CHECKPOINT.md) for implemented
scope and [the preview plan](PUBLIC-PREVIEW.md) for outstanding acceptance.

## Previous run: installed fonts and stickers, 2026-10-28

Full local native/helper verification passes: **261 tests across 14 suites in
43.102 seconds**, using `scripts/test.sh --no-parallel` with
`LIFE_RUN_MEDIA_INTEGRATION=1` and the pinned helpers. The optimized ad-hoc app build
and bundled-helper verification pass. Hosted source CI is checked after publishing.

Three focused font tests pass. They check installed family/face metadata, matching
weight/italic/width traits, aliases absent from the family catalog, preserved
missing names, unchanged styling and exact undo. Actual regular/bold selections
save to a package, reopen, produce distinct text and agree between playback preview
and decoded ProRes export. Font choices persist existing PostScript-name fields;
no font files or new schema fields are bundled.

Three focused sticker tests pass. Imported PNGs retain alpha over a lower picture,
enter/exit at their trimmed boundaries, collect portably and reopen after the
fixture's original import copies are removed. Insertion is undoable and cancellable;
a project-generation check prevents a completed probe editing a replacement project.
Emoji remain editable timed titles and render actual installed color glyphs through
the same Core Text path. Tests compare preview and decoded export, color pixels,
serialization and undo. Controls use one compact toolbar icon/popover.

The initial parallel full-native run hit `exportUnavailable` in four existing
media fixtures. All four passed in isolation (3.864 seconds), then the complete
suite passed sequentially as reported above. The failure is associated with the
fully parallel native workload; its exact underlying framework/resource cause is
not established. Production queue/admission limits and encoding tolerances were
unchanged. Dedicated concurrent-export/cancellation and cold-reader stress tests
still run their internal concurrent workloads in the sequential suite.

Independent source review found no actionable regression in font preservation,
import cancellation/project changes, placement/recording guards or shared sticker
rendering. Actual standalone-app keyboard/VoiceOver interaction and human usability
remain public-preview gates. Native computer-use startup still fails on this host;
no reconstructed screenshots were published.

## Previous run: track solo and personal-project workflow, 2026-10-27

Full native/helper verification passes: **255 tests across 14 suites in
20.162 seconds** on the local M4. A final strengthened personal-project check
passes separately (0.994 seconds). The optimized ad-hoc app build and bundled
LGPL helper verification pass. Solo and associated native hold-boundary checks
pass in a focused seven-test run. These do not establish M1 or usability targets.

Solo checks cover additive audio/video tracks, mute taking precedence, independent
picture visibility, hidden-track audio, schema 8 protection/legacy default-off,
package round-trip and exact undo. A native PCM export measures the expected
summed amplitude. An empty soloed track remains operable through real timeline
pointer and accessibility actions after its final clip is removed.

The connected personal-project fixture probes a photograph and WAV, trims both,
adds a lower-third title, edits audio/opacity fades, undoes/redoes a trim, exports,
collects a portable package, removes only its disposable import copies, reopens
and exports again. It checks black gap pixels, visible photo pixels, actual title
pixel changes, reopened/export frame agreement and decoded audio fade-in/fade-out.
The repository's generated fictional photo supplies redistributable fixture media.

This fixture exposed a real shared native fade regression: a clip beginning after
a leading gap could retain unity gain through its initial ramp. Seeding the
initial input gain at composition zero fixes both prepared playback and decoded
export. Live/export fade peaks now agree within 0.5 dB (approximately −26.4 dBFS
versus −14 dBFS in the middle). The diagnostic unbounded meter scan was reverted;
production meters still read bounded windows. Independent review checked the
routing, schema boundary, empty-track recovery and initial-gain fix.

This is deterministic integration evidence, not a completed musician/student
usability session or manual standalone-app smoke pass. Those public-preview gates
remain open in [the release plan](PUBLIC-PREVIEW.md).

## Previous run: requirements audit and preview tooling, 2026-10-27

Full local native/helper verification passes: **249 tests across 12 suites in
18.331 seconds** on the M4. Focused workspace/clipboard checks pass (13 tests,
4.814 seconds). The optimized app builds successfully as part of preview packaging.

Native 1280 × 800 view tests verify that four camera previews sit beside and do
not intersect the output, and remembered timeline collapse expands the viewer.
Existing workspace/inspector layouts pass. Pitch lock uses a named icon; camera
selection has a checkmark and accessibility state; inspector resizing exposes an
accessibility adjustment. These checks do not establish complete manual VoiceOver
or live-media UI acceptance. Native computer-use startup still fails on this host.

The malformed clip-clipboard regression checks Int64 minimum/maximum starts,
oversized data, unchanged project/selection/pasteboard on rejection, valid placement
and exact undo/redo. Copy/Cut menu actions now allow text forwarding without a clip
selection. Broader interactive text-field routing remains a manual preview check.

The preview packager built a 34 MB arm64 archive from clean commit
`cf064da8c430987adb5d7b119e471509077608e4`, verified pinned LGPL helpers and their
source/notices, extracted the ZIP and verified its app signature. Independent
SHA-256 verification passes; BUILD.json matches the source commit and explicitly
records ad-hoc signing, no notarization and helper inclusion. Invalid versions,
existing outputs, concurrent version locks and dirty source are rejected. The
archive remains a local validation artifact, not a published release candidate.

Independent review identified the clipboard crash and packaging provenance/race
issues; the fixes were re-reviewed. The [requirements audit](AUDIT-2026-10-27.md)
and [first-preview plan](PUBLIC-PREVIEW.md) retain manual and release gates.

## Previous run: typography, layouts and project gallery, 2026-10-27

Full local native/helper verification passes: **246 tests across 12 suites in
18.596 seconds**, with `LIFE_RUN_MEDIA_INTEGRATION=1` and the pinned local helpers.
The optimized ad-hoc app build passes (42.40 seconds).

New checks cover schema 7 migration/protection, optional legacy typography,
actual glyph alignment and letter/line spacing, stable typewriter geometry,
preserved appearance/content/timing, grouped undo, layout recipe thumbnails,
small-canvas sizes, locked-track rejection and package round-trip. Native title
preview agrees with decoded ProRes output at partial and completed reveal times.
Independent review found no additional actionable regression in the scoped changes.

The opt-in gallery generator separately passes (one test, 2.633 seconds). It
collects and reopens two projects, compares preview to decoded export, and writes
the exact published frames. These are rendered output examples using generated
fictional source media, not app screenshots. Native computer-use capture is
unavailable on this host; no reconstructed UI was published.

An earlier full run under concurrent build/export load timed out in the existing
15-second still-image/audio export fixture. It passed in isolation (1.124 seconds),
and the subsequent full run above passed. The deadline was not weakened. The local
CLT provides Testing but lacks its Foundation attachment module; the test script
uses the installed framework without auto-importing that absent attachment overlay.
Production app compilation is unchanged. Hosted CI is checked after publication.

Typography weight, word highlighting, the remaining Phase 2 features and the
full release/usability/performance gates remain open.

## Previous run: Phase 3 text styling, 2026-10-27

Full local native/helper verification passes: **240 tests across 11 suites in
28.645 seconds**, with `LIFE_RUN_MEDIA_INTEGRATION=1` and the pinned local helpers.
The optimized ad-hoc app build passes.

New checks cover title-background validation, schema 1–5 migration to schema 6,
future-version protection, exact legacy bitmap rendering when the new optional
style is absent, preserved font names, independent typography/background choices,
grouped undo and package round-trip. Pixel checks distinguish real fill, border,
shadow and stable glyph/body geometry through typewriter reveals.

Native rounded, pill and speech-bubble projects save/reopen and match decoded
ProRes frames at multiple animation times. Expanded background/shadow controls fit
an approximately 248-point inspector with editable numeric values. Native view
renders are validation artifacts, not public product screenshots.

The Phase 3 plan retains typography, overlays/animation, advanced color, captions
and the combined creative workflow. This slice does not close the phase gate or
establish the M1 performance/usability targets.

## Previous run: Phase 2 refinement, 2026-10-27

Full local native/helper verification passes: **233 tests across 10 suites in
17.510 seconds** on this M4, with the pinned helpers and
`LIFE_RUN_MEDIA_INTEGRATION=1`. The optimized ad-hoc app build passes.

Eight focused cut-refinement tests cover video/audio pointer gestures, immutable
ghosts, snapping/Option, Escape, selected-cut Delete safety, exact undo/redo,
chronological refinement of valid unsorted persisted arrays, affected locks,
missing source intervals, unchanged missing tails, stale proposals and pending
placement. Named accessibility targets and a native decision-lane bitmap are
checked; this does not replace the full VoiceOver/usability audit.

A connected fixture generates four 20-second cameras with distinct audio and known
0/0.2/0.4/0.6-second starts plus a separate master. Three matches exceed 60%
confidence; one approximately 52% match remains visibly flagged and receives an
explicit manual offset review. No confidence threshold is weakened. The test
records camera hotkeys as one undoable pass, drags a cut through real AppKit event
handlers, saves/reopens, and compares preview against decoded ProRes frames. Its
four-second master windows retain all 384,000 interleaved stereo samples unchanged;
WAV output agrees within 16-bit quantization tolerance. The focused workflow also
passed three separate process runs before the full suite.

Fixture setup uses the established callback export bridge because the SDK async
AVAssetExportSession bridge crashed on this toolchain/runtime. A subsequent native
reader-startup crash was not reproduced after initializing AppKit before creating
the fixture window. No production export change was made without an established
cause. The repeated focused runs and full native run pass; broader long-running
stress coverage remains a release requirement.

## Previous run: 2026-10-25

The full local native/helper suite passes: **224 tests across 10 suites in
31.629 seconds**, with `LIFE_RUN_MEDIA_INTEGRATION=1` and the pinned local helpers.
The optimized app build and ad-hoc signing verification pass.

The clock-correction fixture uses four-minute camera recordings and a separate
master. It measures actual waveform anchors, compares early/late visual markers,
proves an offset-only control remains wrong late in the recording, and verifies
Preview/Cancel, save/reopen, ProRes/WAV range output and unchanged source hashes.
The compared two-second master windows contain exactly 192,000 interleaved stereo
samples before and after correction, with maximum difference zero. Exported PCM
is checked within 16-bit quantization tolerance. Additional native cases cover
adjacent and gapped fragments at 1.0001× and 1.000237×.

These fixtures reproduced an AVFoundation range-read stall with a valid rational
camera start. Canonical native endpoint mapping fixes that case while preserving
the exact document. Tests also check shared boundaries, sample precision and
long-timeline half-tick rounding. This does not establish the complete VFR/codec
matrix or the full Phase 2 workflow gate.

Grouped volume/opacity point edits retain exact undo, spacing and persistence and
match decoded preview/export output. Native UI render checks remain validation
evidence; public product screenshots require genuine running-app capture.

## Earlier foundation evidence

After filesystem/host access was expanded, native media services worked. Earlier
sandbox VideoToolbox failures are historical and are no longer the current test
boundary. Real native integration now verifies:

- Two composited layers: decoded preview/export pixel agreement.
- One-second pitch-preserving half-speed audio: 48,000 decoded samples, pitch near
 440 Hz, onset within 10 ms, fade progression.
- Title-only, still-image, audio-only and multicam camera-cut output.
- All 16 look and 16 adjustment graphs produce actual thumbnails; deterministic VHS
 seed/frame; filtered export matches thumbnail; transforms and styled text render.
- H.264, HEVC, ProRes, WAV, AIFF and M4A actual stream codecs; 48 kHz stereo; resized and
 selected-range output; monotonic progress; cancelled export preserves destination.
- Rational timing, grouped undo, malformed data safety, collected transfer,
 checkpoint rotation, SRT and effect/style/transform persistence.
- Tempo/sync synthetic arrays: known tempo/offset and silence handling.

Latest combined native/helper run: **118 tests pass**, including 1280 × 800 native
hosting render, all 14 transitions with unchanged project timing and decoded
preview/export agreement, drawing/shape rendering, grouped selection commands,
source markers/tempo anchors, conversion cancellation and source protection.
Audio DSP tests verify gain/pan/channel mapping/three EQ bands, explicit limiter
ceiling/no latency/sample count, positive automation headroom and preview/export
samples within 0.0001. Stereo integrated loudness agrees with pinned FFmpeg ebur128
within 0.15 LU on a gated fixture. Sample peaks are not true-peak measurements.

Four 1280 × 720 muted proxy AVPlayers decoded 25 frames each in 1.114 s including startup,
with 7.25 µs position spread on this M4 run. This synthetic foundation test does not
establish full main-viewer 30 fps, M1 or long-timeline targets. CPU/RSS vary with
parallel tests and media services run outside the app process.

Native interactive automation remains unavailable (its Node runtime fails to
initialize); pointer/VoiceOver/manual usability scenarios remain open. A screenshot
alone does not close a phase gate.

FFmpeg/ffprobe 9.0.2 built from official signed source, with GPL/nonfree/autodetect/
network disabled and only file/pipe protocols. Build verification checks dynamic
linkage, licenses/config and compiled inventory. WAV→AAC and PPM→ProRes fixtures
pass; HTTPS is rejected. This is not full format-matrix coverage.

Reader/writer processing replaced AVAssetExportSession after native tests exposed
retimed audio truncation and an SDK async export callback crash. Pitch processing
now uses a replaceable offline intermediate shared with playback/export.

Packaging now verifies both helpers, pinned source hash/signature record and required
license/source materials before bundling. A missing NOTICE fixture correctly
blocks verification; post-signing inventory hashes are regenerated.

The clean optimized app build and ad-hoc signature verification pass. App builds
use a separate scratch directory to avoid mixed compiler artifacts. Armed range
replacement is tested through app commands, persistence and exact grouped undo/redo;
synchronized playback checks player readiness before using host-clock scheduling.


Additional verified slices: real AppKit point/line/fade mouse interactions and exact
one-gesture undo; source marker arithmetic overflow rejection; checked marker
anchor mapping; independent time/frame/beat grids; shared color conversion,
swatches, compact layout and viewer pixel orientation; six entrance animations,
deterministic seeks and animation clock preservation. One combined native project
contains two video layers, an animated title, volume fade and pitch-preserving
retime, then real editing/undo, atomic save/reopen and decoded export comparison.

Debounced autosave writes the latest edit and refuses a newer unsupported format.
An injected slow checkpoint proves serialization and cancellation of stale queued
work. The first hosted CI run exposed older-SDK Core Image Sendable annotations;
an immutable kernel wrapper addresses that compiler compatibility issue. Hosted
CI completion is tracked separately from local checks.


Hosted macOS VM native-media runs compiled and began tests but stalled in media
work (including a missing AppleM2ScalerParavirtDriver diagnostic). No hosted native
pass is claimed. Default CI runs portable/source/UI checks and builds the app;
workflow dispatch can explicitly enable hardware media integration. Full native
integration, including helpers, remains required locally on supported hardware
before release. CI uploads logs and UI render artifacts even on failure.


Native waveform fixtures now verify per-channel polarity, 44.1/48 kHz source-rate
retention, exact sample windows, pyramid aggregation/checksums, corruption rebuild,
file-change invalidation, cancellation and symlink-safe cache cleanup. Limits are
eight channels and 262,144 frames per detail window; timeline reads 65,536-frame
chunks with at most two overview and two detail jobs.

Independent multicam audio/video/both decisions and stable legacy cut IDs pass
persistence/undo tests. Known-tone native fixtures prove default continuous master,
separate video/audio decisions, unchanged unrelated music, exact physical audio
switch boundaries, live audition/restore and selected-range end restoration.
Preview/export PCM agrees within one 16-bit LSB. App command tests cover mode masks,
unavailable audio and one-action range undo. NTSC transport retains a rational
clock; 3,000 forward/backward steps are exact, and full-width quantization handles
valid long prime-denominator times without intermediate overflow.


## November 1 social delivery

The [social delivery checkpoint](SOCIAL-DELIVERY.md) passes 286 local tests across
15 suites with native integration and pinned helpers enabled. The connected
portrait fixture checks a manually inserted styled gap cue after collection and
reopen, with decoded preview/export comparisons during all three cues. Clean
optimized build, strict ad-hoc signature and helper inventory/license checks pass.
The camera synchronization UI test now creates its own artifact directory and
honors LIFE_UI_ARTIFACTS, removing its test-order dependency.

Native app interaction confirms caption entry/text editing, consecutive cues,
navigation and safe-guide choices; a genuine running-app capture was inspected.
The subsequent file-picker/inspection failure leaves manual real-media import
and the full release smoke gate open. This is partial native UI verification,
not full accessibility, usability, M1 or release acceptance. Hosted CI was not run
for these local changes.


## November 2 social framing

The [social framing checkpoint](REFRAMING-CHECKPOINT.md) passes **303 tests across
15 suites** in a stable-source clean directory with native media/helpers enabled.
The run includes collected/reopened image/title/shape motion, decoded ProRes
comparison, exact edit clocks/undo, legacy migration, malformed keys, left
extensions, exclusive/non-grid freeze ends, compact controls, portrait 1080 × 1920
preview/export and clean/captioned range exports. The existing four-camera and
12-export concurrency fixtures pass in the same run.

Two earlier combined processes crashed inside AVFoundation reader startup/sample
copying. The four-camera and concurrency fixtures also pass in isolation. No
ownership/media-engine change is claimed to resolve these crashes; the clean pass
establishes the current validation result while their cause remains unconfirmed.
Use a clean scratch directory after core model layout changes. Full manual
keyboard/VoiceOver, installation/media workflow and M1/usability gates stay open.

A separate clean optimized app build passes, including strict ad-hoc signature
verification and bundled LGPL helper/license/inventory checks. No release or tag
is produced by this validation.


## November 3 reader lifecycle

The [reader investigation](NATIVE-READER-INVESTIGATION.md) reproduced the native
crashes during overlapping cancellation and startup/sample work, including with
only one admitted export. Serializing sample pulls alone still crashed. The shared
reader lifecycle now serializes startup, pulls and native cancellation, rejects
cancelled work immediately and awaits an unconditional asynchronous cleanup fence.
Both export and standalone reader wrappers use it.

The original reproduction passes 20 consecutive runs after the fix: 468 readers,
110,025 matched sample calls and no lifecycle overlaps. Full local native/helper
validation passes 307 tests across 15 suites in 54.666 seconds. The reusable
stress harness passes an additional native round. Actual running-app navigation
remains separately tracked in the investigation; the full manual release gate
has not been closed by these automated results.


## November 10 editing workflows

The [editing checkpoint](EDITING-WORKFLOWS-CHECKPOINT.md) passes **366 tests across
15 suites in 59.073 seconds** with native media and pinned helpers enabled. The
optimized app build and strict ad-hoc/helper checks pass. New checks cover
retimed/trimmed property-key clipboard clocks, hidden-key preservation, incompatible
and malformed payload rejection, filter drop targets and legacy effect IDs, and
independent duplicated track graphs with persistence and undo. Two native fixtures
compare saved/reopened animated effects with decoded preview and ProRes exports.

Running-app inspection verifies direct favorites/filter controls, fresh-property
paste access, multi-key copy/delete/paste and track duplicate/undo. Pointer-drag
automation failed intermittently; manual drag acceptance is not claimed. These
are development checks on the available M4 Mac, not M1 or full usability acceptance.

## November 27 — source library, retiming and settings

The [workflow expansion checkpoint](WORKFLOW-EXPANSION-CHECKPOINT.md) records the
supported scope and remaining product gates. Final native/helper command:

```sh
LIFE_HELPER_DIRECTORY="$PWD/.local-helpers" LIFE_RUN_MEDIA_INTEGRATION=1 scripts/test.sh --no-parallel
```

**406 tests across 15 suites pass in 57.230 seconds.** This run includes the final
renderer pixel-budget guard and the independent-review regressions. An earlier
complete run also passed 406 tests in 59.645 seconds before that guard.

New evidence includes real WAV library import/save/collection/reopen/range
placement, incompatible/locked/colliding/foreign drag rejection, stale clip-drag
candidates and Escape, import-generation cleanup, source dependency clipboard
remapping, audio loop sample continuity, exact reverse samples and continuous
varispeed mapping, required-file collection/relink, sparse timestamp-gap
cancellation, custom delivery dimensions/bitrates/frame clocks, and still-frame
PNG agreement with composited preview pixels and destination preservation.
Saved text-style tests preserve words/position/word timing/animation clocks and
verify bounded persistent stores. Settings tests cover custom rates, presets,
invalid dimensions, undo and project round-trip.

The short half-second export fixture initially compared nominalFrameRate to
23.976; twelve frames over a partial ending frame can report an average of 24.
Compressed-reader output also includes codec/preroll markers that are unsuitable
for a naive frame-interval assertion. The final test decodes frames, excludes
empty sample markers and compares every adjacent presentation timestamp exactly
to 1001/24000. The writer now explicitly uses the requested video media timescale.
No tolerance was loosened to hide drift.

Source builds use the installed supported macOS 15.5 SDK when available, honoring
explicit SDKROOT and DEVELOPER_DIR overrides and Xcode-only installations. The
current CLT 6.2.3/default SDK 26.2 combination failed existing Foundation APIs;
no renderer API was weakened to accommodate that environment. A cancellation
test now discards its CIImage within the Task so no non-Sendable image crosses the
Task result boundary.

An isolated ad-hoc inspection copy of the optimized app launches with bundle ID
`org.lifeeditor.InspectionNov27`, leaving the existing running editor alone.
Native window automation failed twice with `cgWindowNotFound`, including direct
path selection. No fresh manual pointer, keyboard or VoiceOver acceptance is
claimed. No screenshot was reconstructed or published. Automated AppKit/SwiftUI
control renders remain component checks, not public product screenshots.

Real speech, broad media/failure matrices, M1 16GB performance, complete
accessibility and musician/student usability remain open. Current development is
not a signed/notarized consumer release.

Final optimized `scripts/build-app.sh` passes after the pixel-budget guard.
`codesign --verify --strict 'dist/Life Editor.app'` passes; the bundled pinned-helper
LGPL/configuration/system-linkage/inventory checks pass during the build.
The two optional skipped tests are `driftSparseLongHeldBFrameRangeExportDiagnostic`
and `generateRenderedProjectGallery`; they are not represented as executed.
Hosted CI was not rerun: these commits are local and no push/tag/release was made.

## December 3 — finishing slices

The [finishing checkpoint](FINISHING-CHECKPOINT.md) records bounded font repair,
explicit source Stretch and custom chroma-key colors. The first combined check:

```sh
LIFE_HELPER_DIRECTORY="$PWD/.local-helpers" LIFE_RUN_MEDIA_INTEGRATION=1 scripts/test.sh --no-parallel
```

**482 tests across 15 suites passed in 73.893 seconds.** This includes decoded
preview/export checks for repaired title/caption fonts and custom key colors,
Stretch package/source-window/automation/undo/collision tests and native stretched
audio export. The optional long held-B-frame diagnostic and rendered gallery
generator remain skipped. The final subsequent checks are recorded below.

Independent review found no actionable correctness defect in these slices and
identified avoidable full-document proposal work in the collapsed Stretch
inspector; proposal evaluation is now guarded by expansion. A subsequent editor
regression test exposed a missing conservative armed-playback guard in the new
Stretch entry point; the entry point now rejects that state explicitly.

Public screenshots, fresh manual pointer/keyboard/VoiceOver acceptance, broad
real-footage key quality, M1 performance and signed consumer distribution are not
claimed. Font repair and custom-key feature commits have been pushed to GitHub;
there is no tag or release.

After saved transform-motion presets and the final Stretch guards, the combined
native/helper run passes **487 tests across 15 suites in 85.366 seconds**. The same
two optional diagnostics remain skipped. The optimized app builds in 74.23 seconds;
strict ad-hoc signature verification and pinned-helper configuration/license/
inventory checks pass. A separate combined native motion/Stretch check passes
all 9 targeted tests, including both decoded export fixtures. Independent motion
review found no actionable correctness issue.

Text-style and export-preset stores now recheck existing preferences before every
write. Two targeted validation tests cover future-version, malformed, oversized
and non-data stores without replacing originals, plus successful valid updates.

The automation-safe loop sample fixture exposed an early AVAudioMix hold step:
at output frame 101914, authored clock 0.7482083 seconds still requires level 0.3,
but the native route already used the following 0.7 level at the 0.75-second key.
Preview and export agreed with each other but differed from the curve reference
by 0.062149. Companion-faded clips now evaluate both authored volume and loop fade
per sample, then return a unity route envelope. Clip limiting follows the combined
gain. The companion preparation cache receives a version tag; legacy no-loop
routing/cache behavior and master attenuation remain unchanged. The reference
tolerance remains 0.002; it was not widened to hide the discrepancy.

Final schema-18 combined native/helper validation passes **494 tests across 15
suites in 64.119 seconds** using the command above, after the loop processing fix
and preset-store protections. The same two optional diagnostics remain skipped.
The loop-targeted native run passes all **11 tests in 1.160 seconds**, covering
both crossfade curves, authored linear/eased/hold volume, package/clipboard
round-trip, edit clocks, sample reference, preview/export, meter peaks, limiter
ordering and undoable removal. Independent review of the final gain/limiter/cache
path found no actionable issue.

Final optimized `scripts/build-app.sh` passes in **57.85 seconds**; strict ad-hoc
signature verification and bundled pinned-helper configuration/license/inventory
checks pass. All six finishing/reliability slices are committed to GitHub. No tag,
release, notarization or new manual UI acceptance is claimed.

## December 4 named tools and wider constant speed

` scripts/test.sh --no-parallel ` passed 527 tests in 15 suites in the working
checkout. Gated media cases retain their opt-in behavior. Separately,
`LIFE_RUN_MEDIA_INTEGRATION=1 scripts/test.sh --filter extendedVideoSpeed` passed
native 0.1x/16x moving-video preview/decoded-export agreement and duration checks.
The corresponding extended constant-speed audio check passed all four
rate/pitch combinations, checking decoded WAV sample duration and frequency;
the existing stretch preview/export test passed alongside it.

31 focused tool-catalog/automation/motion/property tests passed. The new labeled
controls replace former one-row/collapsed layout assumptions; narrow-panel tests
continue to check actual fitting widths. An overflow guard test now rejects
16.1x rather than the newly supported 4.1x. The master-limiter invalid-input test
binds the side-effecting call before the negated expectation so the assertion
checks the actual returned Boolean.

Independent review corrections: signed source slips, preserving untouched
numeric precision, explicit title-panel intent, source-bound trim quantization
and draft source-frame preview. The release app build and helper/signature checks
passed; compiler output retains existing deprecation/concurrency warnings.

A fresh native manual inspection was attempted but the computer-use native pipe
failed to start. No screenshot was substituted or published. Existing owner
sessions were not force-quit. Running-app interaction/VoiceOver and new-user
usability acceptance remain open. The checkout also contains separate ongoing
master-audio/retiming changes; these checks describe the complete working tree,
not a claim that all of those changes were included in the interface commits.
See [the feature checklist](ACCESSIBLE-TOOLS-CHECKPOINT.md).

## December 4 portable SDR LUT import

The working-tree full suite passed 538 tests in 15 suites. Five final targeted
UI/clipboard checks passed after the additional clip-copy/strength-animation
regression was added. Seven core/native LUT checks passed: strict parsing and
malformed data, 65-point/64 MiB bounds, legacy decode and package/split/undo,
identity/channel swap/strength/bypass/alpha, nonlinear display-sRGB midpoint and
transparent lifted blacks, and real source `.cube` deletion followed by saved,
reopened adjustment-layer preview/decoded ProRes export agreement.

The optimized app build, bundled-helper checks and signature verification passed.
Independent review's color-space/alpha validation gap was addressed. Supported
scope is SDR sRGB 3D `.cube`, 2–65 points, default 0–1 domains/output; camera-log,
1D/shaper and HDR workflows remain open. See [LUT checkpoint](LUT-CHECKPOINT.md).
These are working-tree checks; separate ongoing master-audio/retiming changes
remain outside the LUT commits. No new manual-interaction or screenshot claim.
