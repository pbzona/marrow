# Marrow — sample-based music workstation — implementation specification

## 0. Instructions for the implementation agent

Build a functioning, local-first desktop application for making sample-based music, using the Blood programming language from Anomaly (https://github.com/anomalyco/blood). This is a personal creative tool, not a commercial DAW, music streaming service, or social platform. Prioritize a fast, enjoyable workflow and a small reliable audio engine over feature count.

You are responsible for researching the current Blood compiler, implementing the application, testing it, and documenting how to run it. Do not merely produce a plan, mockup, or collection of disconnected examples. Start with the smallest working vertical slice and build outward. Keep the application runnable after each milestone. If a dependency or feature proves impossible, document the concrete limitation and implement the simplest functional alternative rather than pretending it works.

Read the official Blood agent skill and current guide from the repository before writing code:

- https://github.com/anomalyco/blood/tree/dev/skills/blood
- https://github.com/anomalyco/blood/tree/dev/docs/guide
- https://blood-lang.org/
- https://github.com/anomalyco/blood/blob/dev/docs/guide/ownership.md
- https://github.com/anomalyco/blood/blob/dev/docs/guide/effects.md
- https://github.com/anomalyco/blood/blob/dev/docs/guide/ffi.md

Install or locate the compiler using the official instructions, record its exact version, and pin a known working release/commit. Verify APIs and build commands against that version. Blood is evolving quickly: do not assume Rust syntax, invent standard library APIs, or depend on undocumented internals. Use the compiler's diagnostics as a feedback loop. If the environment already contains an existing project, inspect it and preserve any working code.

## 1. Product vision

Marrow is a workstation for making music from samples. A musician might chop a drum break into individual hits, play a beat on the pads, layer a pitched melody over it, then arrange variations into a song. They should be able to move freely between shaping sounds, playing patterns and arranging tracks.

The primary design goal is to minimize the time between finding a promising musical combination and hearing whether it works.

Design principles:

- One screen should allow browsing samples, preparing clips, arranging tracks and auditioning the result.
- Never make destructive edits to source files.
- Make timing and pitch alignment fast but always allow manual corrections.
- Keep the playback engine independent of the UI, so it can be exercised headlessly.
- Support keyboard-driven editing. Avoid deep menu hierarchies.
- No accounts, cloud storage, subscription, telemetry, AI-generated music, or required cloud services.
- Support a user's supplied recordings and authorized connected file libraries. Online discovery is distinct from importing audio.

### Target platform

macOS on Apple Silicon first. Do not block initial delivery on Windows or Linux. Keep platform-specific audio and UI integration behind interfaces so those platforms can be added later.

## 2. Architecture and language decisions

Use Blood for the core application: project state, clip and timeline logic, scheduling, sample management, audio mixing, UI, persistence, and integration orchestration. Prefer first-party packages after checking their actual capabilities.

One Blood package. Keep `*_tests.blood` beside the implementation. Feature folders organize source files, not namespaces or separate packages.

```
package.blood
src/
  main.blood             # bootstrap and dependency wiring
  platform.blood         # native window and device interfaces
  audio/                 # transport, media jobs, mixing and export
  beat/                  # sequencing, scheduling and pattern placement
  chop/                  # slicing, audition and sample export
  discovery/             # search and downloads
  editor/                # session state, input and file actions
  kit/                   # pads, sample editor and kit storage
  library/               # shared index and catalog
  project/               # schema, persistence and history
  swap/                  # sample replacement and comparison
  timeline/              # edits, selection, snapping and navigation
  ui/                    # main view and shared controls
  warp/                  # marker mapping and editing
platform/                # macOS C and Objective-C implementations
assets/                  # app icon and its source
tests/                   # native and CLI integration tests
fixtures/
docs/
README.md
```

Use Blood's typed effects to declare dependencies on clocks, file I/O, external tools, network, and audio hardware. Provide fake substitutes in tests. Structure domain logic as deterministic functions of explicit state and commands where practical. Use ordinary structs and enums; prefer stable IDs and owned, centralized storage to long-lived mutable references.

Use SIMD only where profiling shows that it is useful. Use buffer pools and preallocation for playback. Document ownership and transfer rules at thread boundaries. Use scoped concurrency for background work, but do not run blocking task primitives on the audio thread.

### Integrations

| Capability | Preferred strategy |
|---|---|
| Native UI | Blood's first-party UI package, after checking its drawing, events, and layout APIs |
| Device playback | Blood's audio facilities if appropriate; otherwise a small native CoreAudio or PortAudio C ABI adapter |
| Audio loading/export | First-party audio/format support where sufficient; otherwise a decoder such as libsndfile |
| Tempo/pitch | A tested time-stretching library such as Rubber Band through a narrow C ABI or an offline worker |
| BPM/beat detection | Existing audio analysis library or local worker, with manual override |
| Key estimation | Existing chroma/key-analysis implementation or local worker, with manual override |
| Stem separation | Optional local model worker, e.g. Demucs, acting on imported recordings |
| Persistence | Versioned JSON project files plus optional SQLite sample index |
| Discovery | YouTube Data API and a provider abstraction for metadata search |

These are proposed dependencies, not assertions that Blood bindings already exist. Prefer a minimal C adapter over rewriting a mature DSP algorithm. If a library cannot be linked, keep its interface and use an offline subprocess that accepts local audio and produces local results. Analyze the applicable dependency licenses before packaging. Do not make Python, Node, or a browser frontend the main application simply to bypass Blood; a worker or narrowly scoped adapter is acceptable.

## 3. Main interface

Create a visually distinct, native-feeling application with a compact, dark desktop interface and restrained accent colors. Prioritize tool density, legible typography, precise waveform rendering and low visual clutter.

```
+------------------------------------------------------------------+
| PROJECT     Undo Redo   [Play] [Stop] [Loop]  120 BPM  4/4  Export |
+------------------+-----------------------------------------------+
| LIBRARY          | ARRANGEMENT                                   |
| Search assets    | bars:  1        2        3        4        5   |
| Local/Discovery  |-----------------------------------------------|
|                  | Vocal  [===========]         [========]      |
| Filters          | Backing[=================================]    |
| BPM / Key / Tags | Drums          [=========================]    |
|                  | FX                    [====]                  |
| Asset list       |                                               |
+------------------+-----------------------------------------------+
| Selected clip: waveform / beat grid / in-out markers             |
| Gain   Pan   Pitch   Stretch   Source offset    Fade in/out      |
+------------------------------------------------------------------+
```

Panels should be resizable or collapsible. Preserve user preferences across launches.

### Transport

- Play, pause, stop, seek and loop.
- Space toggles playback.
- Stop returns to last explicit start location; pressing again can return to the beginning.
- BPM field and simple 4/4 meter for MVP.
- Loop region drawn on timeline ruler, editable by dragging handles.
- Readout in bars/beats and elapsed time.
- Visible audio device status and useful error messages.
- Master output meter with clipping indicator.
- Seek and transport events update the visible playhead based on actual audio sample position, not an independent UI timer.

### Sample librarian

Show an indexed list of local or explicitly authorized connected audio assets. Include title/filename, artist when known, duration, BPM, key, tags, source attribution, analysis status and waveform preview.

- Import individual files and folders through a file picker or drag and drop.
- Search case-insensitively; filter by BPM range, key, source and tags.
- Preview imported files without inserting them into the arrangement.
- Optionally audition a prepared clip synchronized to the current project's tempo, via an explicitly enabled preview path.
- Drag an asset into the arrangement to create a new independent clip.
- Imported assets are deduplicated by content hash where practical.
- The index records original paths and handles missing or relocated files gracefully.
- Cache computed waveform peaks, decoded metadata and derived artifacts using the asset hash and analysis/transform version.

### Discovery panel

Integrate searchable song/source discovery so the user does not have to leave the creative workflow to look up promising tracks.

- Use the official YouTube Data API for searching titles, descriptions, creators, videos and relevant source metadata. See https://developers.google.com/youtube/data/reference/rest/v3/search/list.
- Store the API key in local settings or an environment variable; never commit it.
- Allow text search (e.g. artist + instrumental, acapella, live version, drum break), pagination, bookmarks, and opening results in the source service.
- Let users annotate candidate sources with notes, a timestamp, estimated BPM/key, or a project association. Do not pretend YouTube supplies audio analysis metadata when it does not.
- Provide a way to associate a discovery result with a matching audio asset that the user imports or already has in an authorized connected file library.
- Separate metadata-only discovery records from playable local audio assets. A bookmark alone is not an audio file.
- Do not implement protected-media fetching, extraction, or automatic reconstruction from external streaming sources. Imported audio and source-provider integrations operate on user-supplied files or explicitly authorized connected file libraries.
- Discovery must be optional; editing and playback work without network access or API credentials. If the API is unavailable, local search remains fully functional.
- Future discovery providers can implement the same search/bookmark interface.

### Arrangement

- Multiple stereo audio tracks, named and colored independently.
- Horizontal time ruler with zoom and scroll; vertical track scrolling.
- Clips display their name and source waveform.
- Click selects a clip. Drag repositions it; drag edges trims it; split at the playhead.
- Snap options: off, bar, beat, half beat, quarter beat.
- Duplicate selected clip, multi-select, delete, cut/copy/paste, undo/redo.
- Volume, pan, mute and solo per track; clip gain and fades.
- Clip overlap within a track is permitted and mixed predictably; do not silently overwrite clips.
- Track add/delete/reorder.
- Clips retain source-relative trim, pitch and stretch parameters independently.
- Offer a small set of shortcut keys and document them; no extensive shortcut customization required for MVP.
- Render actual cached waveform peaks, not decorative random bars.

### Clip inspector

Select a clip to reveal its source waveform, source offset, duration, BPM, key, pitch semitones, time-stretch ratio, gain, mute, fades and provenance.

- Set source in/out points precisely.
- Shift the beat-grid origin by clicking or dragging a downbeat marker.
- Manually enter detected or corrected source BPM and key.
- Fit to project tempo with a single action.
- Change pitch independently of tempo where supported.
- Toggle stretch on/off, and distinguish simple playback-rate change (which also changes pitch) from pitch-preserving stretch.
- Show a clear processing state when a derived sample is not ready.
- Cache expensive transformations; never perform an expensive offline stretch or stem-separation job on the audio callback.

## 4. Core domain model

Design all persistent references using stable IDs, not pointers. Illustrative schema; adapt types to Blood's current capabilities.

```
Project:
  schemaVersion
  id, name
  sampleRate
  tempoBpm
  meter                 # fixed 4/4 initially
  tracks[]
  assets[]
  discoveryBookmarks[]
  loopRegion?: TickRange

Asset:
  id, contentHash
  localPath
  label, artist?
  sourceReference?      # URL/description for provenance, not download
  nativeSampleRate, channels, frameCount
  analysis:
    estimatedBpm?, manualBpm?
    estimatedKey?, manualKey?
    beatOriginFrames?
    confidence?
  parentAssetId?        # for stems or derived imported material
  tags[]

Track:
  id, name, color
  gainDb, pan, muted, solo
  clips[]

Clip:
  id, assetId
  startTick                 # placement in arrangement
  sourceStartFrame
  sourceEndFrame            # exclusive
  durationMode              # natural or fit-to-beats
  targetDurationTicks?      # explicit if fitted
  pitchSemitones
  gainDb, fadeInTicks, fadeOutTicks
  stretchMode               # off / rate / preserve pitch
  muted

DiscoveryBookmark:
  id, provider, sourceId, sourceUrl
  title, creator?, notes?, timestamp?
  linkedAssetId?

ProjectCommand:
  InsertClip | MoveClip | TrimClip | SplitClip | DeleteClip
  | ChangeClipParameter | AddTrack | DeleteTrack | ReorderTrack
  | ChangeTempo | ChangeLoop | ... 
```

When storage and playback representations differ, define conversion explicitly. Persist editable intent; do not persist transient audio device state, temporary handles, generated waveform arrays or worker queues.

### Time semantics

Use integer musical ticks (e.g. 960 ticks/quarter note) for arrangement coordinates and integer sample frames for audio and source offsets. Use a high-precision or rational conversion between ticks and sample frames, with a documented rounding policy. Never repeatedly add rounded frame lengths for every beat; derive absolute boundaries from the timeline origin to limit cumulative drift.

For constant tempo:

```
seconds = ticks / ticksPerQuarter * 60 / BPM
frame = round(seconds * sampleRate)
```

Use exclusive end boundaries everywhere. A tempo change moves beat-aligned placement in seconds; natural-mode clips preserve source playback duration, while fit-to-beats clips retain their requested musical length. An asset's manually corrected beat grid controls aligning selected source beats to arrangement beats.

Make this behavior explicit in tests. Do not implement tempo automation or variable meter until the constant-tempo engine is correct.

## 5. Audio engine

The central abstraction is a renderer that fills a caller-owned buffer of PCM frames given a playback state and a position.

```
Audio device / offline WAV writer
            |
       render block
            |
  transport + immutable render plan
            |
  clip voices -> track mixers -> master output
```

### Playback and data ownership

- Default to 48 kHz stereo floating-point PCM internally; support device negotiation and resample imported audio as needed.
- Support mono input by mapping to stereo.
- For the first milestone, load decoded samples into memory. Show useful errors for unsupported or impractically large files. Streaming can come later.
- Build a playback plan containing ready-to-use clip/track parameters and stable references to source buffers.
- UI edits submit commands or immutable render-plan updates through a bounded nonblocking mechanism.
- A single audio consumer owns mutable playback state; publication and reclamation of plans/buffers must not cause allocation or free calls on the callback.
- Keep asset buffers alive until the audio thread acknowledges it no longer uses them. Reclaim them outside the realtime path.
- When edits occur during playback, apply at the next block boundary; minimize discontinuities with short ramps where appropriate.
- On seek/stop/loop, reset or reconstruct voices so no stale note/clip state survives.
- The callback must not allocate, free, log, access disk/network, acquire blocking locks, or launch subprocesses.
- Verify callback integration, foreign thread entry and ownership requirements against the actual Blood runtime and native audio backend. Do not assume "no GC" proves realtime safety.

### Rendering

For each output block:

1. Determine absolute output frame range.
2. Find all clips intersecting that range; use a sorted index if needed.
3. Map output frames to source position using clip trim and rate/derived transform.
4. Mix only the intersecting portions using interpolated samples where necessary.
5. Apply clip gain/fades, then track gain/pan, mute/solo.
6. Sum track output into preallocated master buffer.
7. Apply master gain and metering; define the clipping policy for device playback and export.
8. Advance sample position, handling loop boundaries exactly, including boundaries inside the same block.

Use a single rendering implementation for realtime playback and offline export. The UI event loop is not the audio clock. Preserve fractional resampling phase or derive it from absolute source position to avoid block-boundary drift.

For pitch-preserving time stretch and independent pitch shifting, create derived audio asynchronously and cache it. A derived clip must retain correct mapping between the original source and resulting playback interval. Show pending/failed/stale status; never silently substitute a different transformation. If necessary, implement simple rate-based playback first and add pitch-preserving processing afterward.

## 6. Analysis, auditioning and preparation

Background jobs may operate on local assets while the UI remains responsive.

- Produce multi-resolution min/max waveform peaks for efficient horizontal zooming.
- Estimate tempo and beat origin, with confidence when available. Provide editable correction for half/double tempo and inaccurate downbeats.
- Estimate musical key; represent major/minor and unknown. Do not assert uncertain estimates as fact.
- Rank compatible local samples by BPM distance (including half/double matches), key compatibility, and available tags. Treat compatibility as a suggestion, not a rule.
- Support auditioning different imported clips against a selected loop via a temporary preview channel that does not alter project state.
- Add optional stem extraction from imported audio via a local processing worker. Register generated stems as derived assets with parent provenance. The application must remain usable without the worker.
- Process cancellations and errors visibly. Jobs have stable IDs, statuses and progress when measurable. A failed job does not damage the project or block unrelated editing.

## 7. Save, load and export

- Save a versioned project document to a user-chosen directory.
- Include a relative asset path or original path plus content hash. Derived artifacts may live in a cache directory.
- Save atomically (temporary file and rename); optionally keep the previous revision.
- Restore clips, tracks, tempo, source trims, transforms, gains and bookmarks on reload.
- Offer relink-by-file when an asset is missing; verify its hash or warn when the user intentionally replaces it.
- Support undo/redo through a bounded command history. Only completed edit commands become history entries, not every drag event.
- Add debounced autosave or recovery journal after manual save/load is stable.
- Export a stereo WAV mix of the entire arrangement or selected loop/range using the offline renderer. Support 16-bit PCM at minimum, and optionally 24-bit or float. Render progress and cancel; verify exact frame count and correct header. Report missing assets rather than quietly omitting them.
- Project must remain editable after export. The exported file is derived from user-imported material.

## 8. Testing: use Blood's strengths

Use the actual version's supported unit, property-based and model-checking tools. Test domain logic independently of the GUI and real audio device. Use temporary files, authorized test assets, and in-memory numeric buffers (silence, impulses and arbitrary values) for signal-processing tests; no downloaded song fixtures.

### Unit and integration tests

- Tick/frame conversions at multiple sample rates and tempos.
- Round trips within documented rounding error.
- Clip starts/ends on block boundaries and within blocks.
- Two overlapping clips sum correctly; mute/solo and gain behave predictably.
- Trim excludes frames outside source range.
- Loop transitions preserve exact requested duration.
- Seek followed by play uses the new source offset.
- WAV import/export round trips; mono/stereo; missing/invalid file errors.
- Project schema serialization and missing asset relinking.
- Undo/redo on move, split, trim and delete.
- Background job cancellation and cache key invalidation.
- Discovery adapter tested with fake HTTP responses, including unavailable credentials and failed requests.

### Property tests

- A clip split into two adjacent clips preserves its combined placement and source coverage (without new fades/transform artifacts).
- Applying an edit and its inverse restores the prior project state.
- Transformed source intervals are valid and within bounds.
- Rendering the same deterministic plan in different block sizes produces equivalent output within documented numerical tolerances.
- Clip ID uniqueness and asset-reference integrity persist through sequences of edit commands.
- Snapping always lands on the selected grid, with a documented tie rule.

### Model checking

Use a small finite transport model with states such as Stopped, Playing and Paused, plus seek, loop on/off, and device failure actions. Specify invariants:

- Stopped cannot continue advancing time.
- Paused does not emit stale playback.
- Once a seek is acknowledged, old playback state cannot reenter.
- Looping never advances beyond the modeled loop bounds except in the explicitly modeled wrap transition.
- An invalid or missing playback plan never reaches Playing.

Model only a tractable abstraction, not the entire application. Also test the actual implementation against those semantics. Model checking is not a substitute for realtime or integration tests.

### Performance verification

Benchmark the engine headlessly using simulated blocks and test buffers. Target a 128-frame block at 48 kHz (2.67 ms deadline) for a modest arrangement of at least eight overlapping stereo clips on the target machine. Report measured render timing percentiles, device buffer size and underruns when the real backend supports reporting. Treat this as an engineering target, not a claim of hard realtime guarantees.

## 9. Implementation milestones

### M0 — Feasibility spike

- Pin the Blood compiler and confirm build/test/lint commands.
- Open a native window and draw a sample timeline.
- Decode a local audio file.
- Verify a minimal audio callback or platform adapter.
- Write a short compatibility note documenting discovered limitations and chosen dependencies.

### M1 — Working audio engine and command-line renderer

- Core project/time model, WAV import, gain/pan, multi-clip mix, trims, loops.
- Offline CLI renders a project to WAV.
- Playback backend and buffer scheduling.
- Tests and basic benchmarks.
- No GUI complexity until offline rendering is correct.

### M2 — Native editor

- File import, sample library, actual waveform display and clip inspector.
- Arrangement drag/drop, selection, trim, split, snap, tracks, transport.
- Mute/solo/gain, undo/redo, save/load, WAV export.
- Functional progress/error messages.

### M3 — Sample matching and auditioning

- BPM and downbeat analysis/correction; key metadata and compatibility filters.
- Tempo matching, pitch-preserving stretch and independent pitch shift through a verified integration.
- Loop-synchronized auditioning and alternate sample selection.
- Cache analysis and derived buffers.

### M4 — Discovery and advanced preparation

- YouTube metadata discovery, candidates and bookmarks, linking to imported assets.
- Optional local stem separation.
- Recovery, project relinking, performance and usability polish.

After each milestone, run the actual compiler checks, tests, lint and build supported by the pinned Blood version. Do not stop after M0 or M1 if the environment supports subsequent work. Mark optional integrations honestly when unavailable.

## 10. MVP acceptance criteria

Deliver a desktop app in which the following scenario works end-to-end:

1. Launch the app from the documented command.
2. Create a project and set a tempo.
3. Import two or more user-supplied audio files.
4. View their actual waveforms and metadata.
5. Place clips on different tracks, set their alignment, trim, split and duplicate them.
6. Adjust gain, pan, mute/solo and fades.
7. Play, pause, seek and loop the arrangement; visible playhead agrees with playback.
8. Fit a source to project tempo and adjust its pitch with the implemented transformation path.
9. Search discovery metadata if credentials are configured, bookmark a result and associate it with an imported asset. The editor also works offline.
10. Save, close and reopen the project without losing edits.
11. Export a WAV that matches the arrangement using the same core renderer.
12. Run automated tests and produce an honest verification report.

A feature is not complete when it merely appears in the UI. Every enabled control must perform its advertised operation.

## 11. Explicit non-goals

Do not build a full general-purpose DAW. No piano roll, original composition tools, recording studio workflow, complex plugin hosting (VST/AU/CLAP), advanced mixer routing, mastering suite, cloud collaboration, mobile clients, or custom ML models in the initial implementation. Avoid implementing a general-purpose ECS or framework unrelated to the core workflow.

## 12. Deliverables

- Source repository with Blood as the primary implementation language.
- Build/run instructions from a clean checkout, dependency installation and pinned compiler version.
- Automated tests, example project schema, and headless render command.
- Documented architecture and a brief report on real measured audio performance.
- Native editor with functioning controls and a clear list of supported audio formats and platform limitations.
- A list of known issues and concrete next steps, not a promise of unimplemented features.

Make reasonable, reversible design choices without asking the user about every detail. Ask only if you encounter a blocker that cannot be resolved locally, such as unavailable credentials for a real discovery API test. Do not introduce accounts, external hosted infrastructure or paid dependencies as a prerequisite.

The most important result is an enjoyable workflow for making music from samples: import, audition, chop, play, sequence, arrange, revise and export.
