# Product completion plan

November 27, 2026. This plan incorporates the source audit and competitor research
into the existing [requirement register](ROADMAP.md). It adds priorities; it does
not replace unfinished requirements or mark broad phase gates complete.

Latest completed checklist slice: [local color-look import](LUT-CHECKPOINT.md).

Latest interface work: [accessible tools and wider speed](ACCESSIBLE-TOOLS-CHECKPOINT.md).

Latest bounded work: [December 3 finishing checkpoint](FINISHING-CHECKPOINT.md).
Project font repair, explicit constant-rate Stretch, custom key colors and named
transform-motion presets and automation-safe loop crossfades are implemented;
the remaining workstreams and broad
acceptance criteria below apply.

## Delivery order

| Priority | Scope | Acceptance |
| --- | --- | --- |
| 1. Media library | Library-only import, searchable thumbnail/list views, bins/favorites, source video/audio/image preview, source in/out, explicit placement and drag to a compatible track. | Organization and ranges persist; undo; no silent overwrite; missing media; stale/foreign drags rejected; source-to-export coverage. |
| 2. Music and retiming | Editable audio loops with adjustable crossfades; reverse; variable speed/speed ramps; explicit Loop/Stretch/Freeze actions; accurate source/marker/envelope remapping. | Shared preview/export, continuous audio, rational clocks, bounded/cancellable preparation, protected originals and required intermediates. |
| 3. Timeline interaction | Validated placement ghosts, collision/source/lock feedback, cancel/stale-gesture protection, source-frame trim preview, linked/group editing and keyboard alternatives. | Real pointer and keyboard workflows plus command tests; exact undo; large/long projects. |
| 4. Animation | Visual property graphs, group time/value editing, easing previews, reusable motion and consistent supported-property navigation. | Source clocks, hidden keys, split/trim/retime, save/reopen and decoded export agreement. |
| 5. Text and captions | Saved styles, font previews/favorites/recents, missing-font replacement, original reusable layouts, faster cue/word edits and multilingual on-device speech QA. | Timing and styles round-trip; no network transcription fallback; explicit unavailable-language states. |
| 6. Audio finishing | Master gain/limiting, true peaks, loudness targets, track processing, crossfades, local voiceover/cleanup and optional ducking. | Distinguish clip and summed-mix processing; no hidden processing; decoded sample/measurement checks. |
| 7. Effects/compositing | Complete existing browse/drop/duration/settings paths; then stabilization, masks/feathering, chroma key, blend modes, tracking, reframing, LUTs and scopes. | Original assets; preview/export agreement; editable persisted controls; no placeholder UI. |
| 8. Media/project reliability | Real phone/camera formats, mixed/VFR/long footage, HDR-to-SDR, corrupt media, missing resources, collection/migration/recovery and disk/disconnect failures. | Tested matrix rather than codec-inventory claims; preserve destination and project on failure. |
| 9. Delivery | Saved export presets, custom resolution/rational FPS, quality/bitrate controls, file-size estimates, ranges, queues, still-frame export and video/SRT delivery. | Validate codec limits; never silently round user settings; snapshot/cancellation/atomic replacement coverage. |
| 10. Product quality | Full keyboard/VoiceOver, contrast/targets, restrained interface typography, 1280×800, usability sessions, M1 16GB profiling/adaptive quality, three owner workflows and signed installation. | Actual measurements and genuine running-app evidence; source preview remains distinct from a consumer release. |

## Settings and saving

Provide a substantial, searchable settings window while retaining a quiet editor.
Separate application defaults from undoable project settings and per-export
choices. Include common landscape/portrait/square/cinema resolutions and custom
dimensions/rational rates within validated renderer/encoder bounds. Every visible
setting must change actual supported behavior. Avoid speculative or decorative
toggles. Preserve explicit canvas/frame-rate intent through first video import.

Keep Command-S, Save As, project collection, recent projects and unsaved-change
protection easy to reach. Autosave and recovery controls must remain independent:
disabling background writes to the named project must not silently remove crash
recovery. Project failures must remain visible.

## Scope boundaries

The local native Mac workflow, large viewer, layered timeline, direct controls
and minimal persistent text remain requirements. Do not add mandatory accounts,
uploads, subscriptions, watermarks or network/AI services. Multiple sequences,
nesting, interchange and a font bundle are further product additions to evaluate;
collaboration, external plugins, other platforms and HDR export remain outside
initial scope unless separately selected.

## Benchmark sources

- [Final Cut Pro](https://www.apple.com/final-cut-pro/): native editing, organization, tracking, captions and reframing.
- [DaVinci Resolve Edit](https://www.blackmagicdesign.com/products/davinciresolve/edit): trimming, retiming, keyframes and project workflows.
- [Adobe Premiere](https://www.adobe.com/products/premiere.html): transcript editing, graphics and media workflows.
- [CapCut editing](https://www.capcut.com/resource/how-to-use-capcut): approachable social styling, masks and speed curves.
- [Shotcut features](https://www.shotcut.org/features/): open-source local editing, filters, scopes and delivery.

These references inform priorities, not a requirement to clone every competitor.
Implementation checkpoints and VERIFICATION.md record what actually passes.
