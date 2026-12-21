# Retiming, audio and native product review

Requested December 3, 2026. Implement retiming first, then audio finishing, with
validated incremental commits. Follow with inspection of the running native app,
workflow/visual fixes and genuine public screenshots. This plan does not waive
the broader release gates or signing credentials.

## Retiming

- [x] Prepared video reverse and continuous speed ramps with synchronized audio.
- [x] Editable pitch-preserving variable audio retiming.
- [x] Map in-range source points and ranges through reverse and ramps, and scale clip-local volume, loop fade and opacity with the new duration.
- [x] Prepare a matching linked picture/audio pair as one asset and apply both clips in one undoable edit.
- [ ] Extend prepared retiming to grouped and multicam edits, animated properties, source-clock effects and out-of-range markers.
- [x] Save, collect, relink, undo, cancellation, original protection and decoded export fixtures for prepared media.
- [x] Regenerate a missing preparation from its original while keeping its asset ID and its existing clip references.

## Audio finishing

- [x] Shared post-mix master limiting, oversampled true peaks and explicit loudness-target attenuation. Measure the proposed gain through the active limiter before applying it.
- [x] Keep offline unused library sources out of master processing, and recover from an invalid regenerable cache file.
- [ ] Reduce multicam audition pre-render storage for long sequences.
- [ ] Track processing and practical crossfade controls.
- [ ] Local voiceover, cleanup and explicit optional ducking.
- [ ] Monitoring/export/measurement agreement; preserve multicam audition.

## Product review and GitHub

- [ ] Inspect ordinary editing, retiming, audio, captions, settings and delivery in the running app.
- [ ] Fix observed navigation, clarity, layout and workflow defects.
- [ ] Capture genuine running-app screenshots using redistributable demo media.
- [ ] Update visitor-facing README/screenshots and technical verification separately.
- [ ] Final native/helper suite, optimized build, signatures, clean pushed commits.

Consumer-readiness claims require actual evidence. Accessibility, hardware,
real-footage, usability and signed installation limits remain explicit until verified.

## Implementation sequence

| Milestone | Work | Exit check |
| --- | --- | --- |
| 1 | Establish native baseline and review in-flight retiming and master DSP | Record targeted and full-suite results |
| 2 | Finish retiming source clocks, edit safety and prepared-media workflows | Decode outputs and verify timing, undo, relink and collection |
| 3 | Finish master output and audio controls | Compare monitoring, measurement and decoded export; verify audition and cancellation |
| 4 | Finish existing media library and timeline interactions | Exercise import, source selection, placement, undo and reopen |
| 5 | Build and verify the integrated app and publish scoped commits | Check remote Git history and record remaining manual gates |

### Media library and timeline checkpoint

Source previews refresh on relink and offer a retry for unreadable media. Source
range changes and placement share one undo step. Timeline drops verify that the
asset and its marked source range still match the drag. Mouse clicks preserve
subframe clip positions. Validated placement previews show the actual frame and
sample positions of linked clips, and short clips retain a center drag target.
The native test suite covers these paths, including decoded export of the
selected source range. Real-footage pointer and full keyboard/VoiceOver
acceptance remain open.

### Validation

The first integrated run exercised 546 tests, with one failure in the independent
long multicam drift fixture. Its spectral match chose an incorrect coarse
offset. A diagnostic amplitude fallback reached preview and exact master PCM
comparison, then the native ProRes range export stalled after cancellation.
That diagnostic fallback was removed. The long multicam drift/export path
remains open. Prepared reverse/ramp decoded export, master limiting with an
offline unused asset, timeline interactions and selected-range library export
passed in the integrated run. A dedicated native recovery fixture also passed
for rebuilding a missing asset shared by two trimmed clip references.

The follow-up native run passed all 546 selected tests with the long drift
fixture excluded. The optimized app passed local signature verification. In
the running app, the rehearsal image imported into the library, placed onto
the timeline and stayed in the library after placement was undone. The master
limiter switch exposed editable true-peak ceiling and release settings.
