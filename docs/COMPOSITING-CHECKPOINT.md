# Compositing checkpoint

November 29, 2026. Static masks, basic chroma key and track blend modes extend the
[workflow expansion checkpoint](WORKFLOW-EXPANSION-CHECKPOINT.md). Broad release
and usability gates remain in the [roadmap](ROADMAP.md).

## Static clip masks

Rectangle and ellipse masks attach to a clip in normalized top-left canvas
coordinates. Inversion and feathering are editable; feather width is 0–50% of the
shorter canvas dimension, with at least one pixel of edge antialiasing. Ellipse
feathering uses a near-boundary distance approximation.

The inspector offers numeric position/size and feather controls. Viewer ghost
handles preview movement and four-corner resizing through the clip's transform,
including flips and rotation; the rendered change applies on release. Locked
tracks, stale project/selection/clock and cancelled gestures do not commit. A
valid release makes one undo step. Masks survive split, trim, retime and copies.
Detaching audio preserves the picture mask and clears it from the new audio clip.

## Basic chroma key

Green- and blue-screen keys provide tolerance, color-distance softness and spill
reduction from 0 to 1, bypass, reset and removal. The key runs before effects,
shape masks and transforms. It preserves original transparency, protects neutral
and non-key-dominant colors, and reveals lower layers through the matte.

This is basic color-distance keying. It does not provide custom key colors,
spatial matte refinement, subject segmentation, tracking or animation. Real-world
hair, reflections, uneven screens and difficult edges still need footage QA.
Audio-only normalization clears masks and key settings from the isolated
measurement while retaining the original clip and required source dependencies.

## Track blend modes

The Track inspector provides Normal, Multiply, Screen, Overlay, Darken, Lighten,
Difference, Exclusion, Soft Light and Hard Light. These modes operate in the
compositor's linear working space. Audio and adjustment tracks are excluded.
Each visual clip uses its track's mode; a transition pair combines before that
common mode blends with the picture below. This avoids choosing one clip's mode
over its transition partner. Per-clip blend modes are not provided.

Track duplication and clip clipboard round-trips retain the mode. The versioned
private clipboard writes a project-schema header, rejects unknown future or
missing modern headers, and still reads legacy input. Older exact-type readers
cannot paste these newer payloads and silently discard their compositing data.
Schema 16 preserves masks, key settings and track modes; older projects migrate
with absent settings producing the original normal rendering path.

## Verification and remaining scope

The mask-only checkpoint passed 452 tests across 15 suites in 58.384 seconds
(`/tmp/life-masks-full.log`). Later focused runs passed 20 chroma/mask/audio checks,
21 clipboard checks and 12 blend/clipboard checks. The final native/helper suite
passes **472 tests across 15 suites in 57.578 seconds**
(`/tmp/life-compositing-full.log`), with two optional diagnostics skipped. Optimized
build passes in **50.98 seconds**, with strict signature and bundled helper checks;
commands and limits are recorded in [VERIFICATION.md](VERIFICATION.md).

Blend tests compare independent linear-color formulae, partial alpha, transparent
foregrounds, bounds and normal-mode identity. Native saved preview and ProRes
exports include a non-linear Difference transition witness. Absolute comparisons
sample actual color-managed graphic inputs and decode BGRA buffers explicitly as
Rec.709; image-generator display-profile conversions are not a linear-color
oracle.

No fresh manual pointer, keyboard or VoiceOver acceptance is claimed. The previous
native inspection returned `cgWindowNotFound`; no new public screenshot is added.
Custom/animated masks, advanced matte quality, tracking, stabilization, LUTs,
calibrated/HDR scopes and the wider footage/performance matrix remain open.
