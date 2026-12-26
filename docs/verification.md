# Architecture and verification — December 2026

## Compatibility and ownership

The implementation targets Apple Silicon macOS. The pinned compiler is Blood 0.0.20, build `9858feae`, store `c0ae8ad1`. Consulted the [official skill](https://github.com/anomalyco/blood/tree/612371507369c92b8f262f35a587ac0d0ff1cf57/skills/blood), [guide](https://github.com/anomalyco/blood/tree/612371507369c92b8f262f35a587ac0d0ff1cf57/docs/guide) including ownership, effects and FFI, and the installed compiler's `guide`, `show` and `map`. The dev skill describes a newer snapshot; the executable and tests use the pinned version. Blood is pre-alpha.

- `src/main.blood` wires host services and the `Device`, `Desktop`, `Media` and `Discovery` extern services. `project/model`, `project/persistence`, `timeline/edits` and `audio/transport` hold editable intent, not pointers or device state. History snapshots include metadata, not PCM. JSON uses stable numeric references, `next` for allocation and YouTube video IDs for candidates. Editor imports save absolute paths. Relative paths resolve from the document directory. [Example](../fixtures/example.json) references a generated, low-amplitude 16 kHz mono pulse, not a downloaded recording.
- The [Blood UI guide](https://github.com/anomalyco/blood/blob/612371507369c92b8f262f35a587ac0d0ff1cf57/docs/guide/ui.md) documents canvas, events and a managed run loop. Marrow uses a thin AppKit window, file-panel, drop-target and bitmap drawing bridge instead, so Blood can own the polling loop and refill the PCM queue around drawing. `ui/view`, `editor/controller`, `commands`, `editor/files` and `editor/state` implement layout, hit testing, gestures and commands in Blood. A completed drag is one undo entry. The UI does not determine audio time.
- [Blood's audio package](https://github.com/anomalyco/blood/tree/612371507369c92b8f262f35a587ac0d0ff1cf57/pkg/audio) documents DSP, WAV and resampling, not a default-output device driver. AVFoundation decodes several local formats at native rate; a CoreAudio AudioUnit adapts the stereo 48 kHz client stream to the default device. No foreign audio thread enters Blood. AVFoundation's temporary decode is copied to a Blood-owned `Sample` then released. Overview peaks are a session cache keyed by content hash, starting at 64-frame min/max bins and halving in resolution. Analysis and transformed samples use versioned disk caches.
- `Pool` owns job handles and PCM. Media processing uses a serial native dispatch queue, not Blood task primitives on the callback. Workers copy inputs and own their own files and decodes. Polling transfers results back to Blood. Superseded stretch jobs are cancelled and obsolete derived PCM retired immediately before resolving replacement plan indices; originals remain until closing that project. The native [worker notes](media.md) describe exact FFmpeg parameters, cancellation and dependency licensing. Apple system frameworks are linked, not shipped. The macOS distribution includes standalone FFmpeg and ffprobe helpers, but does not redistribute yt-dlp, Demucs or model weights.
- A plan contains ready voice parameters and bank indices. Only the Blood producer reads these; the bounded single-producer/single-consumer queue publishes **copies of PCM** with position/loop metadata, never borrowed pointers. Reset invalidates pending slots on edits and seeks; a block already delivered to hardware cannot be recalled. The consumer owns the current partial-block offset, meters before clipping, and publishes the actual next consumed frame. Silence on starvation does not advance position. See [device invariants](device.md).

## Timing and signal policy

960 ticks per quarter. For nonnegative positions round once to nearest, ties upward, using `f64`: `tick * rate / (16 * BPM)`. Snap ties go forward. All end boundaries are exclusive. Natural duration is the source-frame span converted to 48 kHz, rounded once. A fitted span is the difference between two absolute musical boundaries. Splitting shares a source boundary; natural resampling can differ by a frame at a cut. Each output sample's fractional source index is computed from absolute position and interpolated linearly, holding the final sample at the trim. Fade ramps are linear; track balance attenuates the opposite side. Clip, track and master dB combine before summing in float. No limiter, normalization or dither. Device hard clips at ±1; WAV maps to ±32767. `src/audio/export.blood` streams into an atomic file and rejects empty or oversized RIFF output.

## Warp mechanics

`Clip.markers` defaults to an empty array, so existing schema-1 files need no migration. A pin like `{"source":36000,"tick":960}` maps absolute source frame 36,000 to one beat after this clip starts. Both coordinates must increase strictly between `(first,0)` and `(end,target)`. The map is editable intent, not a list of generated files. `src/warp/markers.blood` provides both directions of interpolation; `src/timeline/edits.blood` partitions or rebases pins across cuts. Manual inspector In/Out edits keep internal pins fixed and cannot cross them. Arrangement edge trims can remove pins outside the remaining interval.

The plan keeps one voice per clip with a sorted array of intervals. A binary search locates the first interval in the block, followed by a walk of just the intersections. The gain envelope is clip-wide. Rate interpolation crosses internal pin boundaries. Preserve uses independently processed intervals keyed by source hash, frame range, exact output frame count and pitch. Dragging an existing pin changes only its neighbors' requested lengths. Preserve is **not** a continuous phase-locked time stretcher; it can introduce seams on sustained tones. Avoid pinning every beat by default.

`src/warp/editor.blood` keeps a draft outside the document until mouse-up. Rate drags patch two boundaries in the live plan, without flushing the PCM already queued. In Preserve, existing PCM indices stay stable while the worker appends replacements. Until every required interval is available, the old timing remains audible, but bounce checks the new plan and rejects incomplete audio. Cancellation or failure stops an invalid mix. The UI batches waveform columns through CoreGraphics, reads PCM below the finest cached resolution and caches library ranking across playhead redraws.

## Temporary keyboard audition

Chop uses a separate, monotonically advancing device-frame clock. Only the backing position wraps. The pad plan plays a single prepared clip; the loop plan omits that clip. Background results are applied after exiting so neither plan can lose its sample indices. Cuts are offsets in rendered output frames. A current strike and one pending strike are sufficient: each new key replaces the pending launch. Launch boundaries are computed from project ticks and the left loop handle; a partial final beat ends at the loop edge. No note list is retained.

`mm_recue` discards queued lookahead and returns the next unconsumed frame under the reset gate. Blood immediately refills from that frame before repainting. This avoids waiting for a full ring on each key press, but cannot recall samples already sent to the hardware. The silent smoke test injects key and pointer events, verifies cut movement, launch scheduling, key-repeat rejection, pin and 16-pad layouts, and checks that project JSON, dirty state and cue survive exit. Separate non-silent buffer tests cover beat boundaries, slice changes, clip trim and click timing. Physical key-to-speaker latency has not been measured.

## Kit and pattern checks

`src/beat/smoke.blood` replays native editor hits using two synthetic recordings, including slice capture and reimport, kit assignment, grid edits, undo/redo, live polyphony and key release, recording, pattern placement, linked editing, project reopen and WAV/stem/MIDI output. `tests/roundtrip.py` separately checks non-silent scheduled PCM from 24 and 48 kHz sources at 120 and 150 BPM, including repeated blocks and swung, nudged hits. The native smoke run is not a listening or input-latency measurement.

`src/kit/phrase_smoke.blood` cuts a 120 BPM source into bars, creates a synced pattern at 100 BPM, polls the media worker, monitors a separate arrangement clip, tests whole-bar entry and replacement, restores the original with Backspace, seeks, splits and undoes in Phrases, jumps across the Steps overview, edits step 512 and places the block. `tests/roundtrip.py` renders two distinct pitches through Sync and Repitch and checks the split offset and the last bar of a 32-bar pattern. Backing tests mix known sample values to check mute, solo, phase, selected-block anchoring and exclusion of linked copies.

The same pad scheduling logic builds Kit preview, stems, arrangement and CLI render plans. A sorted suffix of drum voices has a prefix-maximum end-frame index for seeking past finished hits without dropping overlapping tails. Numeric tests cover reverse interpolation, gate boundaries, chokes before stem isolation, recording at a loop boundary and a 65,536-hit arrangement. Project validation limits block expansion to 65,536 hits and 128 repeats per block. Live input retains at most 64 simultaneous voices. See [Kit controls](kit.md).

## Audition and editing regression checks

`./marrow smoke` uses a temporary library to recover an earlier download, import another WAV, reopen the catalog without loading PCM, place a saved row, and cancel or accept a saved swap. It drags the first Chop boundary while zoomed and verifies pad A starts at the edited frame. The [Discovery tests](discovery.md) use temporary owner-only files and synthetic keys; they never need a real credential.

`./marrow smoke` also exercises free and snapped slip, single-frame nudging, restoring an asynchronously auditioned pitch-preserving slip, cue creation, preview, placing a saved range, Chop cue boundaries, swapping while playing, A/B cancellation, applying a key-matched swap and undoing it. It checks undo and redo of reimporting an identical missing recording and guards against a stale clipboard referencing a reused ID. The smoke inputs remain silent; the separate numeric tests check the actual PCM contribution of a swapped voice over a backing and the absolute frame boundary of natural splits. A split can still miss by a frame when source-rate conversion and tick-length constraints cannot both be satisfied exactly.

Playback skips muted or solo-excluded unavailable voices but preserves their arrangement length. Both WAV writers still validate excluded audio. CLI regression tests check that output cannot replace project or recording targets through aliases. `fixtures/practice.json` is a manually playable cue, slip and swap example using the same local pulse fixture.

## In-window controls

`blood test src/ui/value_edit_tests.blood` covers dragging, snapping, cancellation and undo. Test the actual macOS text editor and prompt keyboard routing in a logged-in desktop session:

```sh
testdir=$(mktemp -d)
clang -Wall -Werror -fobjc-arc -framework AppKit -framework CoreGraphics tests/controls_test.m -o "$testdir/controls"
"$testdir/controls"
```

## Control drag benchmark

`./marrow bench` also times 50 changed pointer positions after five warmups in a project with 512 audio clips and 65,536 scheduled hits. It runs the arrangement preview on a parked device clock. Each iteration renders a short buffer for a checksum outside the timed section. These numbers exclude drawing, file I/O, the initial undo snapshot and the final commit.

Median time per preview update on the development Mac, Blood 0.0.20, December 2026:

| Control | Full rebuild | Incremental preview |
|---|---:|---:|
| Track gain | 6.36 ms | 0.096 ms |
| Track pan | 6.34 ms | 0.096 ms |
| Clip gain | 6.26 ms | <0.001 ms |
| Project BPM | 6.49 ms | 0.247 ms |

Mixer edits recompute levels from the original controls, including when a channel was fully panned out. Tempo edits reuse the sorted pattern hits and recalculate gates, chokes and the seek index in frames. Changes that alter the number of hits, such as repeats, still rebuild the schedule. `blood test src/audio/plan_preview_tests.blood` compares preview audio with a fresh plan across seeks, loop boundaries, edits and cancellation.

## Measured checks

Apple M4 Pro, macOS 27.2.1, Apple Clang 21.0.0. Clean `git archive` build, Blood 0.0.20. No claim of hard realtime or listening quality.

- `blood check`, `blood build -o marrow` and `blood lint` succeeded with zero lint findings. `blood test` passed 68 tests. `blood test --seeds 100` passed eight properties × 100 seeds. `std.Tape` requires the default VM; do not force native release mode for the entire test suite. The transport model explores 100 reachable abstract states × 17 actions, comparing the actual transport including cue and stop memory.
- `python3 tests/roundtrip.py`: eleven black-box CLI tests passed. A non-silent ramp checks both sides of a pin across block boundaries, whole and loop export within one PCM unit. Invalid, duplicate and out-of-range pin coordinates are rejected. `fixtures/example.json` still renders without markers.
- `./marrow bench`: 100 warmups, 10,000 timed 128-frame renders per case at 48 kHz. Eight simultaneous 44.1 kHz stereo sources, all in memory. Plain p50/p95/p99/max: **2.458 / 2.667 / 2.833 / 16.083 µs**. With **63 pins per clip**: **2.250 / 2.875 / 3.000 / 29.333 µs**. Compare with a 2,667 µs block deadline. This isolates the mixer; it does not time drawing, worker jobs or device latency.
- Native microbenchmarks: 1,024 Retina waveform columns took about 279 µs batched vs 610 µs individually. Eight adjacent uncached stretches of a four-minute stereo WAV took 228.6 ms vs 581.7 ms before range streaming (median of five alternating runs). Test process peak RSS fell from 138.2 to 51.3 MiB on that fixture. See [worker tests](media.md) for cancellation and source-change checks.
- `./marrow smoke` opened a real window, injected editor events for two temporary silent WAVs, tested preview isolation, trim, move, split, duplicate, history, pin dragging/removal/cancellation, zoom, pitch, save/reopen, export and live plan replacement. With an empty media cache it reported **57 redraws in two seconds, zero ring underruns**. Default device: 512 frames at 48 kHz. This is not a listening test or sustained-load guarantee.

- The optional YouTube importer passed the five-preset offline worker suite with yt-dlp 2025.12.08 and 2026.12.12 plus FFmpeg 8.0.1. The native dialog test used synthetic input. No live YouTube audio was fetched. Final audio decoding and indexing use the same synchronous registration path as local files.

## Known limits and next steps

1. The producer shares the UI thread. Dialogs suspend queue production. Decode, folder imports and loading worker results can stall it; long UI stalls can still exhaust the queue. Next: isolate production on a dedicated Blood-owned thread and add measured edit ramps. Abrupt edits or loop edges may click. Device hot-swap recovery is not tested.
2. Entire original recordings and undoable imports stay resident. There is no aggregate memory budget or automatic cache eviction. Add streaming and disk peak pyramids before using very large libraries. Linear interpolation is not an anti-aliasing resampler. FFmpeg `atempo` can smear transients and introduce padding; independently transformed split pieces need not be sample-identical.
3. Constant 4/4, no tempo automation. Analysis is approximate; the strongest early onset isn't necessarily a musical downbeat. Snap and trimming are tick-based on the timeline; use inspector frames for finer source cuts. Overlapping clips mix but can obscure one another. Multi-selection applies to clipboard, split and delete; dragging moves the grabbed clip only.
4. Recovery starts after the first manual save or open, is not automatically offered, and may be older than the manual document. Check timestamps before restoring. Finder drops preserve tabs and line breaks in filenames. The multi-file picker rejects names with line breaks. No network library sync or bundled model. Live YouTube credentials and real Demucs inference were not tested; see [discovery](discovery.md) and [workers](media.md). Next: verify those integrations with user-supplied credentials and prepared weights, and exercise long sessions and manual accessibility workflows.
