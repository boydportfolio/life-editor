# Accessible editing tools checkpoint — December 4

The selected clip's editing tools now live in a labeled strip above the timeline.
There is no More inspector. Search accepts everyday terms such as brightness,
green screen, slow, loop and opacity; scroll arrows reveal the remaining tools.
Split, Duplicate and Delete stay visible beside the scrolling strip.

## Implemented checklist

- [x] 25 named sections: Trim, Adjust, Filters, Transitions, Speed, Audio,
  Transform, Crop, Mask, Chroma key, Motion, Keyframes, Text, Captions, Timing,
  Arrange, Track, Mixer, Beats, Markers, Stickers, Shapes, Drawing, Multicam, Media.
- [x] Context eligibility, empty-selection creation tools, locked-track Unlock,
  source/placement checks and title-selection editing intent.
- [x] Visual trim draft with separate Apply, source-frame preview, gap-closing
  proposal, source bounds rounded inward and accessible handle adjustments.
- [x] Custom sliders, exact numeric entry and fine +/- controls. Leaving an
  untouched formatted value does not round the authored value. Clip selection
  changes recreate panel draft state.
- [x] Independent width/height, optional linked proportions, full supported
  position/scale/rotation values; crop ratio/fit/fill and independent crop edges.
- [x] Direct mask shape/geometry/feather/inversion and custom chroma-key controls.
- [x] Discoverable property/motion/envelope controls and labeled key actions.
- [x] Named text/layout/font/animation, timing/source slip/roll, track blend and
  placement/group/link/copy tools preserve the existing command pathways.
- [x] Constant clip speed 0.1–16x, precise rates and presets, pitch option,
  prepared Reverse / Speed ramp and duration-driven Stretch under Speed.
- [x] Native audio rate chain respects Apple's individual varispeed-unit limits;
  pitch-preserving playback uses TimePitch. Retimed PCM cache version bumped.

Speed ramps retain the explicit 0.25–4x recipe range. Freeze requires a video
source boundary; loops operate on audio clips. These are real prerequisites,
not additional hidden feature menus. Unsupported operations report their reason.

## Validation

- 31 targeted catalog, automation, property and visual-animation tests passed.
- Eight speed/stretch checks passed; two gated native cases were run separately.
- Native 0.1x/16x audio preview and decoded WAV exports verified duration and
  pitch/varispeed intent with pitch preservation both on and off.
- Native 0.1x/16x video preview and decoded MP4 exports verified duration,
  moving source content and frame agreement.
- Independent review found and corrected negative source-slip clamping,
  untouched numeric rounding, and title creation opening the wrong inspector.

The integrated working-tree suite passed 527 tests across 15 suites; the release
app build passed signature/helper checks. A fresh manual inspection was attempted
but the computer-use native pipe failed to start; no screenshots were published.
See VERIFICATION.md for the exact checks and working-tree qualification. Automated checks do not establish a
new-user usability study, all codec combinations or M1 performance acceptance.

## Benchmark ideas and remaining work

[CapCut's editing guide](https://www.capcut.com/resource/how-to-use-capcut) groups
speed curves, masks and keyframes by named tools. Its
[speed-ramp workflow](https://www.capcut.com/tools/speed-ramp) separates normal
and changing speed. The developer-provided
[Videoleap listing](https://apps.apple.com/us/app/videoleap-ai-video-editor/id1255135442)
emphasizes layered editing and keyframe animation. These informed discoverability;
no competitor artwork or application code was copied.

The full ROADMAP remains open for its broad acceptance gates. In particular,
stabilization, tracking, camera-log/HDR LUT workflows, broader keying quality, voiceover/ducking,
multilingual transcription QA and measured owner workflows are not completed by
this interface work. Every named tool above routes to existing or newly tested
behavior; no placeholders for those future features were added.

Native API references:
[Varispeed rate](https://developer.apple.com/documentation/avfaudio/avaudiounitvarispeed/rate),
[TimePitch rate](https://developer.apple.com/documentation/avfaudio/avaudiounittimepitch/rate).

## Follow-up: imported color looks

A 26th named **Color looks** tool now imports portable SDR 3D `.cube` LUTs with
strength, bypass, replacement and removal. [The LUT checkpoint](LUT-CHECKPOINT.md)
records the supported format, persistence and native export checks.
