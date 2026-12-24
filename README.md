# Marrow

Marrow is a sample-based music workstation for Apple Silicon Macs. Chop recordings, build kits, play and sequence beats, and arrange tracks in one window. No accounts, service credentials or network access are required to edit, play or render local recordings.

## Build and run

Use macOS 15+ on arm64, Apple Command Line Tools (Clang 16+), and [Blood 0.0.20](https://github.com/anomalyco/blood/releases/tag/v0.0.20). Tested on macOS 27.2.1 with Apple Clang 21. `package.blood` pins the toolchain. If necessary, run `xcode-select --install` and install Blood using the [official instructions](https://blood-lang.org/):

```sh
curl -fsSL https://raw.githubusercontent.com/anomalyco/blood/HEAD/tools/install/install.sh -o /tmp/blood-install.sh
less /tmp/blood-install.sh          # inspect before running
sh /tmp/blood-install.sh
export PATH="$HOME/.blood/bin:$PATH"
blood toolchain install 0.0.20    # if not already installed
```

From the directory containing `package.blood`:

```sh
blood --version                  # 0.0.20 (#9858feae, store vintage #c0ae8ad1)
blood build -o marrow
./marrow
```

Install **FFmpeg** (`brew install ffmpeg`) for pitch-preserving stretch, independent pitch shifting and the native smoke test. No FFmpeg is needed for basic editing, rate changes, playback or WAV export of unprocessed samples. No Python or Node runtime is needed by the editor. The optional Demucs CLI has its own Python and model dependencies.

## Make a first mix

1. **Open** `fixtures/example.json` to try the supplied synthetic pulse, or start with **New**. Click the project name to rename it and the top BPM value to change tempo. The meter is 4/4.
2. Drop local files directly on lanes, or **Import** recordings and folders. PCM/float WAV is the primary format. AIFF, MP3, FLAC and M4A depend on macOS decoding. Mono is duplicated to stereo. Each source is limited to 67,108,864 frames (about 23 minutes at 48 kHz); the project must fit in RAM. Files are referenced, not copied or modified.
3. Select a library row to inspect it. **Preview** plays the source alone. **+ On loop** starts at the loop's left edge with the source downbeat and uses rate matching if BPM is known. Choose another sample to compare. **Stop** returns to the arrangement. Neither preview is exported. Try `bpm:80-130 key:Am tag:vox` in [library search](docs/catalog.md).
4. Drag a row onto a lane. Drag clip bodies to move and edges to trim; use **In/Out** for exact source frames. Click the ruler to seek without deselecting. Drag the two mint handles to set the loop. Scroll over time to pan, over lane headers to scroll tracks, or over the library to scroll results. Use **Snap** to cycle beat, half, quarter, off and bar.
5. Select a clip. Correct the **source** BPM and key in the lower panel. Estimates can be half/double tempo or the wrong key. Click or drag in the source waveform to set the orange downbeat; **Align** moves it to the snapped playhead, provided there is room for the lead-in. White marks show the trim. **Fit BPM** calculates the trimmed section's length in musical ticks and queues a pitch-preserving transform. Click the mode to cycle **Off → Rate → Preserve → Off**. Rate also changes pitch; Preserve uses FFmpeg. Set duration in ticks or pitch in semitones. Off resets duration and pitch. Transform errors block the affected mix, not editing; fix the dependency and use **Retry**, or switch to Off. **Cancel all** cancels pending work.
6. Track names, gain, pan, M/S, arrows, tint and × edit each track. Select a clip to change its gain, mute and fade lengths in ticks. Overlaps sum. Click the top meter for master gain. Bright red means the output hit full scale.
7. **Save** writes schema-1 JSON atomically. After a saved project changes, a recovery copy is written after 1.5 s of inactivity at `<project>.marrow.recovery`. Open it explicitly and use Save As. Recovery is not a backup of recordings. For missing or changed media, select its library row and **Relink** an identical file (SHA-256 and frame metadata checked). Import a different recording as a new asset.
8. **Export** renders through the last clip end; **Loop WAV** writes one pass of the ruler range, even if looping is off. Both produce 48 kHz stereo PCM16 WAV with hard clipping, not normalization. Escape cancels a running export. Export pauses playback and leaves the project editable.

| Shortcut | Action |
|---|---|
| Space / Return or Esc | Play or pause / stop at cue, then stop again for zero |
| Left / Right | Seek one snap unit, or one tick with snap off |
| L / G / − or + | Loop / snap / zoom |
| S / ⌘D / Delete | Split at playhead / duplicate / remove |
| Shift-click / ⌘X, C, V | Toggle selection / cut, copy, paste at snapped playhead |
| ⌘Z / ⇧⌘Z | Undo / redo, up to 64 edits |
| ⌘N, O, I, S / ⇧⌘S | New, open, import, save / save as |
| Tab / ⌘F / ⌘E | Collapse library / local filter / export |

## Optional services

[Discovery](docs/discovery.md) uses YouTube Data API **metadata only**. Set `YOUTUBE_API_KEY` in the launching environment if desired. Search, paginate, open or bookmark results. Notes can include timestamps and estimated BPM/key. Select a local sample, switch to Bookmarks and **Link**. No audio extraction or automatic download is provided. Mounted, authorized folders work like other local paths.

**Stems** launches a separately installed `demucs` with `htdemucs` on an imported file. Prepare weights locally before offline use. The command may otherwise download its model. Outputs are imported with a parent ID; keep the cache or copy and relink them. See [worker setup, cache, licenses and limits](docs/media.md).

## Headless and verification

```sh
./marrow new /tmp/new-project.json             # choose a nonexistent path
./marrow render fixtures/example.json /tmp/mix.wav
./marrow render fixtures/example.json /tmp/loop.wav --loop
./marrow bench
blood check && blood lint && blood test
blood test --seeds 100                          # six VM properties
python3 tests/roundtrip.py                      # optional stdlib CLI test oracle
./marrow smoke                                  # logged-in desktop, device and FFmpeg; silent
```

See [architecture and verification](docs/verification.md) for measurements, tests, known limitations and next steps. The [device](docs/device.md) and [media](docs/media.md) notes include standalone Clang test commands.
