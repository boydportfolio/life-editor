# December 3 finishing checkpoint

These are bounded additions to the [completion plan](NEXT-STEPS.md). They do not
close the broad music, animation, compositing or release gates.

## Project font repair

The font inspector lists exact unavailable font names across project titles and
captions, with editable and locked occurrence counts. Choose an installed family
and face, review its preview, then explicitly replace matching editable references.
The replacement is one undoable edit. Locked tracks retain their original names;
words, cue timing, animation, effects and all other clip fields are preserved.
Saved appearance-library entries remain separate from project repair.

## Explicit source stretching

The Trim inspector offers a separate Stretch action for ordinary unlinked,
ungrouped audio/video clips outside multicam. Enter a duration, review the actual
represented duration and speed, then apply. The existing 0.25–4× constant-rate
mapping preserves the source window, source markers, pitch preference and
automation mapping. It validates collisions without moving other clips or
overwriting material. The displayed result reflects micro-rational speed
precision; invalid or unrepresentable results are rejected.

This adds an explicit duration-driven action. It does not add video reverse,
variable-speed video, pitch-locked ramps or relationship-aware group retiming.

## Custom chroma-key colors

The key inspector adds Custom beside Green and Blue, using the shared picker and
viewer sampling. Custom samples must be opaque and visibly chromatic; neutral,
too-dark and transparent samples are rejected explicitly. Custom rendering uses
linear RGB chromatic distance, protects neutral/opposing hues and suppresses the
key-facing color component toward gray. Existing green/blue rendering is unchanged.

Schema 17 protects these visible settings from older apps; versioned clipboard
payloads use the same boundary. Broader footage edge quality, animated keys,
tracking and stabilization remain open.

## Reusable transform motion

The motion inspector can save named presets of visible position, scale, rotation
and crop keys. Capturing excludes hidden trimmed keys and rebases the first visible
key to zero. Applying merges the motion at the target playhead, preserves existing
noncoincident keys, retains interpolation and uses fresh key identities. It keeps
the target's media, words, effects and static flips. The whole motion must fit;
there is no implicit scaling or truncation. Application is one undoable edit and
rejects locked, stale and pending-edit contexts.

The local versioned store supports up to 100 presets within 1 MiB, validates names
and keys, and preserves malformed or newer-version data instead of overwriting it.
This covers transform motion; reusable numeric property/effect curves and a visual
preset preview browser remain separate work.

## Automated audio loops

Nonzero crossfades now work over existing volume points. Each pass keeps the
authored envelope and its evaluation offset; a separate unit-gain loop fade and
the authored volume are evaluated together per sample in shared audio preparation,
before any clip limiter. A unity mix envelope prevents applying either gain twice. The
linear/equal-power choices retain their existing defined fade curves. Legacy
loops without volume points keep their existing representation.

The companion fade follows trim, split, roll, splice and constant-rate retiming
clocks. The inspector identifies it and can remove it in one undoable edit while
preserving the authored volume envelope. Remove it before creating another loop.
This adds automation-safe loop creation; it does not add an independent graphical
companion-fade editor or complete all group/source/multicam retiming workflows.

Schema 18 protects the separate fade from older apps and clipboard readers.
Peak normalization includes audible loop processing; source-only isolation uses
neutral original-source audio.

## Preset-store preservation

Text-style and export-preset writes now recheck existing preferences, preserving
malformed, oversized, non-data or future-version stores even if an inspector loaded
before the data changed. Valid existing stores still accept ordinary updates.

## Validation scope

Targeted font repair checks cover exact field preservation, locks, undo/redo,
package round-trip and native preview versus decoded ProRes export. Custom-key
checks cover validation, migration, undo, locks, stale sampling, clipboard,
linear-space pixel expectations and saved/reopened decoded export agreement.
Stretch checks cover source windows, automation, collisions, locks, relationship
rejection, precision reporting, other-track preservation and package/undo paths.
The final combined native/helper suite passes 494 tests across 15 suites; the
optimized app and strict ad-hoc signature/helper checks pass. Loop fixtures compare
decoded samples against the authored curve, not just preview against export.

Final combined commands and results are recorded in [VERIFICATION.md](VERIFICATION.md).
Automated renders are validation artifacts. No new public screenshot or manual
pointer/VoiceOver acceptance is claimed.
