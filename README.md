<img src="assets/Marrow.svg" width="112" alt="">

# Marrow

Marrow is a sample-based music workstation for Apple Silicon Macs. Chop recordings, build kits, play and sequence beats, and arrange tracks in one window. No accounts, service credentials or network access are required to edit, play or render local recordings.

## Install on macOS

Requires Apple Silicon and macOS 15 or later. Download `Marrow-<version>-macos-arm64.dmg` from [Releases](https://github.com/pbzona/marrow/releases), open it, drag **Marrow** to **Applications**, then eject the disk image. To verify the download, save its `.sha256` file in the same directory and run `shasum -a 256 -c Marrow-<version>-macos-arm64.dmg.sha256` there, substituting the version number.

These builds are ad hoc signed, **not Apple-notarized**. Gatekeeper may block first launch. The checksum checks file integrity, not developer identity. If you trust the source, follow [Apple’s instructions for opening an app from an unidentified developer](https://support.apple.com/en-us/102445), or build from source below.

The app includes FFmpeg and ffprobe for pitch and stretch. No Blood, Homebrew or Python installation is needed for local editing. YouTube imports and stem separation need [optional tools](#import-youtube-audio).

## Common workflows

Start with the [workflow guide](docs/workflows.md) or jump to a task:

- [Import and find sounds](docs/workflows.md#build-a-library) · [Save a phrase](docs/workflows.md#keep-a-phrase-from-a-long-song) · [Switch between Chop and Kit](docs/workflows.md#switch-views-without-losing-your-place)
- [Record a beat](docs/workflows.md#make-a-beat-from-several-recordings) · [Control sample tails](docs/workflows.md#control-the-cutoff) · [Layer loops and make fills](docs/workflows.md#layer-two-loops-at-the-same-playhead) · [Move or delete a group](docs/workflows.md#move-or-delete-a-group-across-tracks)
- [Fit a break to the grid](docs/workflows.md#fit-a-break-to-the-grid) · [Save and export](docs/workflows.md#choose-what-to-save-or-export) · [Recover a project](docs/workflows.md#recover-a-project-or-relink-a-file)

## Adjust values

Drag a number up or right to increase it, down or left to decrease it. Hold **Shift** to snap or **Option** for finer movement. Double-click to type an exact value in place. **Return** applies it, **Esc** cancels, and **⌘Z** undoes a whole drag. This works on BPM, gain, pan, pitch, clip timing, pattern repeats and Kit settings. [Control examples](docs/workflows.md#adjust-tempo-gain-and-pitch).

## Build and run

Use macOS 15+ on arm64, Apple Command Line Tools (Clang 16+), and [Blood 0.0.20](https://github.com/anomalyco/blood/releases/tag/v0.0.20). Tested on macOS 27.2.1 with Apple Clang 21. `package.blood` pins the toolchain. If necessary, run `xcode-select --install` and install Blood using the [official instructions](https://blood-lang.org/):

```sh
curl -fsSL https://raw.githubusercontent.com/anomalyco/blood/HEAD/tools/install/install.sh -o /tmp/blood-install.sh
less /tmp/blood-install.sh          # inspect before running
sh /tmp/blood-install.sh
export PATH="$HOME/.blood/bin:$PATH"
blood toolchain install 0.0.20    # if not already installed
```

Blood sources and their unit tests live in [`src/`](src/), grouped by [feature](SPEC.md#2-architecture-and-language-decisions). The native macOS code lives in [`platform/`](platform/). Run commands from the repository root, alongside `package.blood`:

```sh
blood --version                  # 0.0.20 (#9858feae, store vintage #c0ae8ad1)
blood build -o marrow
./marrow
```

For this standalone build, install **FFmpeg** (`brew install ffmpeg`) for pitch-preserving stretch, independent pitch shifting and the native smoke test. No FFmpeg is needed for basic editing, rate changes, playback or WAV export of unprocessed samples. No Python or Node runtime is needed by the editor. The optional Demucs CLI has its own Python and model dependencies.

## Where your samples live

- Downloads stay in `~/Music/Marrow/YouTube/`. Marrow discovers completed downloads from earlier versions on launch. Local imports stay at their original paths.
- **Songs** holds recordings. **Chops** collects the hits you keep with Save slice, Add to kit or Send to arrangement. Older Marrow slices appear there automatically. Each tab has its own search. Click **+ Kit** on a chop to fill the next free pad.
- **Songs** and **Chops** show newest imports first. Click **×** on a row and confirm to remove it from the shared library without deleting the audio or changing clips and kit pads. Import the file again to bring it back.
- The shared catalog remembers recordings, chops, credits, tags, analysis and saved cues in `~/Library/Application Support/Marrow/library.json`. You don't need to save a project just to keep an import. For older local recordings, open a project that references them or import the original files once.
- Click a **Saved** row or drag it to a track to load it into the current project. Unused recordings aren't decoded at launch or added to the project file. Save your project separately to keep your arrangement. Undoing an import removes the project reference, not the shared recording.

Use **★ Favorite** in Chop to save a keeper. Click the star beside a chop or a Kit pad’s name to toggle it later. **★ Starred** in Chops or **Kit → Browse chops** shows your favorites across projects and works with searches like `tag:kick`.

To reuse hits in another kit, press **K → Browse chops**. Choose a pad, click any hit to preview it, then **Assign**. Only the chosen hit is added to the project. Esc backs out without assigning it.

## Organize tracks

New projects start with **Track 1** through **Track 4**. Click a track name to rename it, or drag it up or down and release at the insertion line. Hold beyond the top or bottom lane to scroll. **Esc** cancels the move. Click the color swatch beside **Pitch** to pick a color directly.

**+ Track** inserts below the selected clip or pattern block. With no selection, or a selection across several tracks, it adds a track at the bottom. Reordering keeps clips, pattern blocks and mixer settings together. **⌘Z** undoes a move or color change.

## Rearrange bars over a backing track

1. Park the arrangement playhead at the start of your backing. Select a recording, clip or cue and open **Chop**. For part of a long recording, zoom to the passage and press **V**. Line up the first gold marker (**A**) with the downbeat.
2. Choose **1 bar** and click **Create pattern**. Kit opens in **Steps** with a row per sample, the 4×4 pads and one column per bar. Choose **Fit** to see the whole loop. Use **Bars** to set the length and the buttons under the grid to change resolution without moving notes.
3. Enable **Step entry**, click the ruler where you want to write, then tap pads in order. `.` skips a step, **Backspace** retraces it. Turn on **Backing** and press **Space** to listen. Switch to **Phrases** for waveform editing, grouping and dragging.
4. Use **Place at playhead** to add the pattern on its own track. Double-click the block to edit it against the rest of the arrangement.

[Worked example and timing controls](docs/kit.md#rearrange-bars-in-kit)

## Make a beat from different songs

1. Select a song, press **C** for Chop, and zoom in on a drum hit. Move the gold lines around the hit and tap its pad to check the start and tail. Click **Add to kit**. This saves the audio and fills the first empty Kit pad without interrupting Chop.
2. Press **Esc**, choose another song, and repeat. Try a kick, a snare and a hat in that order. Press **⌘K** from Chop or **K** from the arrangement to open Kit.
3. Press **Space**. Click steps **1, 9** on row 1, **5, 13** on row 2 and the odd-numbered steps on row 3. Drag sideways to set a hit’s cutoff, or right-click it and choose **To next** to stop at the next trigger. Drag up or down for velocity. Shift-drag horizontally to push it earlier or later. The project BPM changes the rhythm without stretching the hits.
4. Click **Place at playhead** to put the pattern on a new track named after it. Each click creates a separate track so you can layer loops. Or press **Esc** and drag the pattern badge at the bottom to any track. Select a block and set **Repeats**. Double-click it to edit all linked copies, or use **Make independent** before changing just one.
5. Right-click a pad to [edit its sample](docs/kit.md#edit-a-pad-sample). Save the project from the arrangement to keep the kit, patterns and arrangement. **Save kit as…** makes a reusable preset for other projects. **New kit** clears all pads, and **Remove sample** clears the selected pad. Neither removes notes or saved audio. See [Kit, recording and export](docs/kit.md) for controls and file locations.

## Sample a few seconds of a song

**Jump around a long song:** Click or drag the narrow overview strip. Its red window shows which part you're editing. Click halfway along to jump to the middle, or drag to the left edge to return to the start. The first click from a full view zooms in 8×; further jumps keep your zoom. It changes only the view, never the playhead, pads, trims or cuts.

- **Arrangement:** Use **Start / All / End** beside the ruler. **All** fits the entire arrangement, including the loop range and repeated pattern blocks. The strip under the ruler shows all tracks.
- **Waveforms:** **All** shows the full input. Shift-click **‹** or **›** to jump straight to the beginning or end. Source shows the whole recording; Warp, Chop, Kit and Swap show their respective inputs.
- **Keyboard:** **0** fits the arrangement, or the waveform in Chop, Kit or Swap. **Home / End** (Fn-← / Fn-→ on compact Mac keyboards) jump to either edge in the same view.

Point at a transient in **Source**, **Warp**, **Chop** or either **Swap** waveform. Pinch or scroll vertically to zoom there. Swipe horizontally or Shift-scroll to pan. The **‹ − All + ›** buttons pan half a screen, zoom out, reset the view, zoom in and pan right. Swap keeps A and B aligned. In the arrangement, pinch or ⌘-scroll to zoom and scroll to pan.

- **Keep a sample:** Select the song in the library. Zoom in, then Shift-drag across the Source waveform in either direction to save a region. Click its chip to hear it, drag it to a track, or choose **Chop cue** to play just that region on pads.
- **Try a phrase quickly:** Press **C**, zoom and pan until the phrase fills the waveform, then press **V** (**Fit cuts to view**). This evenly spaces the current pads across just the visible audio, replacing manual cuts. **4 / 8 / 16** also divide the visible range. Drag the gold markers to fine-tune. **All** changes only the view; press **All** then **V** to redivide the whole input.

## Try slip, cues and swapping

Open `fixtures/practice.json` and press Space. The top clip **Try me** plays the middle two beats of the existing pulse test signal over a quieter reference. Select it, then try these edits. Use Save As to keep your own copy.

**Slip.** Option-drag the clip body right one beat to hear the earlier accent without moving the clip. Drag left for later material. Slip snaps to the source grid relative to its downbeat, using the source BPM or the project tempo if unknown. Hold Shift to move freely. **⌥← / ⌥→** move the source window one native frame earlier/later; add Shift for the previous/next grid line. Trim first if the clip already spans the entire file. Pins move with the window; placement, length, gain and fades stay put. Rate changes sound live. During Preserve playback, hold still briefly to audition a new offset while the worker prepares it. Esc cancels the drag, release commits one edit.

**Hot cues and regions.** Select a library recording or press **W** on a selected clip to show Source. Shift-click the waveform to add a cue; ordinary clicks set the downbeat. A point plays up to the next later cue or the end of the file. **Save trim** saves the selected clip's exact, fixed source interval instead. Click a colored chip to preview it or drag it from the inspector or library to a lane. Move a flag or enter an exact start frame via **Move**. Rename, recolor or delete the selected cue. Changed cues become defaults for future uses of this recording. They don't change other saved projects, existing clips or the original file. **Chop cue** opens just the selected interval on the keyboard; **Use cues** in regular Chop mode divides the recording or clip at cue starts and fixed ends, up to 16 slices.

**A/B swap.** Select an audible clip and press **B**. The existing loop is used if enabled and overlapping; otherwise the clip's musical slot loops. Use the arrows to browse recordings and saved cues ranked against the selected sample. Songs compare with songs and chops with chops, using the corresponding tab’s filter. **Tab** toggles A (original) and B (candidate), **Space** pauses, **Return** keeps the ready B as one undoable edit, and **Esc** cancels. Both exits restore the parked transport. Swapping preserves placement, musical duration, track, fades and gain, not source-specific warp pins.

Rate mode is immediate and changes pitch with speed. **P** toggles Preserve; **K** requests the shortest pitch shift to the original tonic including its pitch setting, enabling Preserve. This does not turn major into minor. A plays while FFmpeg prepares B. Unknown keys get no shift. Known tempos use the closest normal, half or double interpretation. Measured phrases too short to cover the slot (1% tolerance) are skipped rather than silently slowed down. For unknown BPM, fitting uses the project tempo and available frames; correct the source BPM for beat-accurate comparisons.

## Stretch a split loop to the grid

Split out a phrase with **S**, then drag the **↔** grip at the upper-right of the audio clip until the readout says **4 beats** for one bar, **8 beats** for two, etc. The waveform resizes without changing the source In/Out frames. The opposite edge stays fixed. Other clips don't move, so make room if you don't want them to overlap.

- **⌘-drag either edge** to stretch from that side, including when the clip is too narrow to show the grip. An ordinary edge drag below the grip still trims.
- **Option-drag the ↔ grip** to land the end on the nearest timeline grid line, even if the clip starts off-grid. Use **⌘⌥-drag** on either edge. This uses the current Snap division, or whole beats if Snap is off. Without Option, Snap rounds the length relative to the fixed edge. Hold **Shift** to adjust freely. **Esc** cancels; **⌘Z** undoes a completed stretch.
- Natural clips switch to **Preserve** (FFmpeg) on release. Existing **Rate** clips stay in Rate, so their pitch changes with speed. Warp pins scale with the length. This works without setting a source BPM.

## Move the playhead

Click or drag on the **numbered ruler** to seek within the current view. The **bar/time counter** at the top also accepts clicks and drags across the entire arrangement. In the tracks, grab the pale line and drag it; clicking empty space or touching the line without dragging leaves playback alone. Shift bypasses snap. Playback pauses during a seek and resumes on release if it was running. Esc restores the previous position. The overview strip still changes only the view.

## Tighten a sample against a loop

Select an arrangement clip. The lower **Warp** view follows that clip's trim, not the entire recording. Try this with a vocal that comes in on time but rushes a word:

1. Loop the phrase against the drums. Click the waveform on a sound before the word and another after it. Those two amber pins hold the surrounding timing steady. The trim edges are already pinned.
2. Grab the rushed syllable between them and drag it right onto the beat. You can add and move a pin in one gesture. Both waveforms follow the new timing. The status line shows the source frame and destination bar, beat and tick. A pin cannot cross its neighbors.
3. **Rate** auditions the movement live, changing pitch like a turntable. Adding a pin to an Off clip starts in Rate. For vocals, click Rate to switch to **Preserve** (FFmpeg), or start with **Fit BPM**. During a Preserve drag you hear the previous timing. On release, the previous mix keeps playing until the affected intervals are ready. No offline processing starts on mouse motion. Very short intervals and extreme adjustments can sound rough; start with widely spaced pins.

| Warp gesture | Result |
|---|---|
| Click / drag waveform | Pin the current timing / stretch between neighbors |
| Shift while dragging | Bypass magnetic snap (within 10 screen points of a project grid line) |
| ⌥ click pin / Clear pins | Remove one / all, retaining the overall duration |
| Esc during drag / ⌘Z after release | Cancel the draft / undo one complete gesture |
| Drag the pale line or ⌘-drag in Warp | Seek to the exact local tick without placing a pin |
| Vertical / horizontal scroll | Zoom under the pointer / pan the waveform; **All** resets the view |
| W | Switch between clip Warp and full Source views without changing playback |

Pins belong to a clip, not the file. Duplicates can have different timing. Split and trim keep the surviving pins in place. Changing the clip's target duration scales their beat positions together. With pins present, the mode control switches between Rate and Preserve; clear pins before returning to Off. Changing from Preserve to Rate resets independent pitch shift.

## Play a sample from the keyboard

Select a library recording or an arrangement clip and press **C** (or click **Chop**). A library sample uses the whole recording; a clip uses its trim, timing, pitch and gain. Start tapping **A S D F G H J K**. Each press plays one slice and cuts off the previous one. Holding a key does not repeat it.

- Choose **4**, **8** or **16** equal slices. The extra eight use **Q W E R T Y U I**. Drag the gold handles at the top to move starts. Drag a blue handle at the bottom leftward to shorten a slice without moving the next start. Option-click the blue handle to restore the full length. Esc during a drag restores that cut without leaving Chop. Drag the **first** one to set where pad **A** starts; audio before it stays visible but unassigned. **Use pins** starts cuts at the selected clip's warp pins if it has 1–15. Changing the division replaces the cuts.
- Tap **1** for immediate hits (default), **2** for quarter notes, **3** for eighths or **4** for sixteenths. The last key pressed before the next grid line wins. Amber means queued; crimson means playing.
- Press **Space** to start the ruler loop from its left handle or stop it. The selected arrangement clip is left out of the backing, so you can replace its rhythm by hand. If the arrangement was already playing, the loop starts when you enter. **M** toggles a click at the project BPM. With no backing or click, the first pad starts the clock. **Return** stops all sound and resets the clock.
- Right-click a pad or use the toolbar for **Save slice** (⌘S), **Add to kit**, **Send to arrangement**, **Export WAV** or **Export all**. **⌘K** jumps to Kit. The last played pad stays selected.
- **Esc** or **C** goes back without clearing the layout. Reopen the same song, clip or cue to resume its cuts, zoom, pan, pad selection, launch grid and click setting. **Reset cuts…** restores the full view and eight equal slices for that input only. Layouts last while this project is open; use **Save slice** to keep audio across sessions. Chop itself does not record performances; use **Record** in Kit.

## Make a first mix

1. **Open** `fixtures/example.json` to try the supplied synthetic pulse, or start with **New**. Click the project name to rename it and drag the top BPM value to change tempo. The meter is 4/4.
2. Drop local files directly on lanes, or **Import** recordings and folders. PCM/float WAV is the primary format. AIFF, MP3, FLAC and M4A depend on macOS decoding. Mono is duplicated to stereo. Each source is limited to 67,108,864 frames (about 23 minutes at 48 kHz); the project must fit in RAM. Files are referenced, not copied or modified.
3. Select a library row to inspect it. **Preview** plays the source alone. **+ On loop** starts at the loop's left edge with the source downbeat and uses rate matching if BPM is known. Choose another sample to compare. **Stop** returns to the arrangement. Neither preview is exported. Try `bpm:80-130 key:Am tag:vox` in [library search](docs/catalog.md).
4. Drag a row onto a lane. Drag clip bodies to move and edges to trim. The amber waveform follows the drag so you can line up a hit with the beat grid or the pale playhead. Hold Shift during the drag to bypass snap, Esc to cancel, and use ⌘ scroll over the arrangement to zoom around the pointer; use **In/Out** for exact source frames. Click or drag the ruler to seek without deselecting. Drag the two red handles to set the loop. Scroll over the arrangement or track headers to move vertically through tracks. Shift-scroll or swipe horizontally to pan along the timeline. Scroll over the library to browse results. Use **Snap** to cycle beat, half, quarter, off and bar.
5. Select a clip. Correct the **source** BPM and key in the lower panel. Estimates can be half/double tempo or the wrong key. Press **W** for Source, then click or drag in the source waveform to set the orange downbeat; **Align** moves it to the snapped playhead, provided there is room for the lead-in. White marks show the trim. **Fit BPM** calculates the trimmed section's length in musical ticks and queues a pitch-preserving transform. Without pins, click the mode to cycle **Off → Rate → Preserve → Off**. Rate also changes pitch; Preserve uses FFmpeg. Set duration in ticks or pitch in semitones. Off resets duration and pitch. Transform errors block the affected mix, not editing; fix the dependency and use **Retry**, or switch back to Rate or Off. **Cancel all** cancels pending work.
6. Drag **Pitch** below track gain to transpose the track in semitones (−24 to 24, decimals allowed, 0 resets). This adds to clip or pad tuning without changing duration. It requires FFmpeg and affects arrangement playback and export, leaving the Kit pattern preview and standalone Kit exports unchanged. Click the track's color stripe to change its tint. Use M/S for mute and solo, arrows to reorder and × to delete the track. Select a clip to change its gain, mute and fade lengths in ticks. Overlaps sum. Drag the top meter for master gain. An amber meter and the CLIP label indicate full scale.
7. **Save** writes schema-1 JSON atomically. After a saved project changes, a recovery copy is written after 1.5 s of inactivity at `<project>.marrow.recovery`. Open it explicitly and use Save As. Recovery is not a backup of recordings. For missing or changed media, select its library row and **Relink** an identical file (SHA-256 and frame metadata checked). Import a different recording as a new asset.
8. **Export** renders through the last clip or pattern block end; **Loop WAV** writes one pass of the ruler range, even if looping is off. Both produce 48 kHz stereo PCM16 WAV with hard clipping, not normalization. Escape cancels a running export. Export pauses playback and leaves the project editable.

| Shortcut | Action |
|---|---|
| Space / Return or Esc | Play or pause / stop at cue, then stop again for zero |
| Left / Right | Seek one snap unit, or one tick with snap off |
| L / G / − or + | Loop / snap / zoom |
| 0 / Home / End | Fit the whole timeline / jump to the beginning / jump to the end |
| S / ⌘D / Delete | Split at playhead / duplicate / remove |
| Shift-click / ⌘X, C, V | Toggle selection / cut, copy, paste at snapped playhead |
| ⌘Z / ⇧⌘Z | Undo / redo, up to 64 edits |
| ⌘N, O, I, S / ⇧⌘S | New, open, import, save / save as |
| ⌥ drag / ⌥ arrows | Slip the source / nudge a frame (Shift + ⌥ arrows for grid) |
| B / W / C / K | Compare samples / switch source and warp / Chop / Kit and step sequencer |
| Tab / ⌘F / ⌘E | Collapse library / local filter / export |

## Import YouTube audio

For public recordings you have permission to download, choose **Discovery → Import YouTube link…** and paste a single video URL. No API key is needed for a pasted link. Or click **Import** beside a search result or bookmark. Choose WAV, FLAC, M4A or MP3 (320/192 kbps) and click **Download & Import**. Marrow remembers the preset, selects the finished recording in Songs, and starts local waveform, BPM and key analysis. The status bar lets you cancel.

Install [yt-dlp](https://github.com/yt-dlp/yt-dlp) separately (`brew install yt-dlp`). Standalone builds also need `brew install ffmpeg`. Marrow prefers a dedicated install if present. See [setup and updates](docs/discovery.md#optional-audio-import). The original download limit is 20 minutes and 128 MiB. Files stay in `~/Music/Marrow/YouTube/`, not the analysis cache. Undo removes the project edit, not the file.

## Optional services

[Discovery](docs/discovery.md) uses YouTube Data API **metadata only**. Click **Discovery → API Key**, paste the key into the masked field and click **Save**. Marrow saves it in an owner-only **plaintext** file at `~/Library/Application Support/Marrow/youtube-api-key`. Enter it once after upgrading; Marrow no longer reads or changes the old Keychain entry. Use the same button to replace or remove it; no restart is needed. Search, paginate, open or bookmark results. Notes can include timestamps and estimated BPM/key. Select a local sample, switch to Bookmarks and **Link**. Searching and bookmarking never download audio; only the separate, explicit import action does. Mounted, authorized folders work like other local paths.

**Stems** launches a separately installed `demucs` with `htdemucs` on an imported file. Prepare weights locally before offline use. The command may otherwise download its model. Outputs are imported with a parent ID; keep the cache or copy and relink them. See [worker setup, cache, licenses and limits](docs/media.md).

## Publish a release

Push `main` first, then push a new tag such as `v1.2.3` pointing to a commit on `main`. The [release workflow](.github/workflows/release.yml) runs the tests on a macOS 15 Apple Silicon runner and publishes a GitHub Release with generated notes, the DMG, SHA-256 checksum, matching FFmpeg/LAME sources and project source archives. It skips commits outside `main`, tag updates, deletions and tags with suffixes such as `v1.2.3-rc.1`.

```sh
git tag v1.2.3 origin/main
git push origin refs/tags/v1.2.3
```

To build the same installer locally, run `bash scripts/package-macos.sh 0.1.0` on Apple Silicon with the build prerequisites above and Python 3. The argument sets the app version and filenames. The script verifies both media source downloads, rebuilds the helpers, signs the bundle ad hoc, runs the CLI tests against it and verifies the disk image. Outputs go to `build/dist/`. No tags or releases are created locally.

## Headless and verification

```sh
./marrow new /tmp/new-project.json             # choose a nonexistent path
./marrow render fixtures/example.json /tmp/mix.wav
./marrow render fixtures/example.json /tmp/loop.wav --loop
./marrow bench                                 # mixer and large-project drag timings
blood check && blood lint && blood test
blood test --seeds 100                          # eight VM properties
python3 tests/roundtrip.py                      # optional stdlib CLI test oracle
./marrow smoke                                  # logged-in desktop, device and FFmpeg; silent
```

See [architecture and verification](docs/verification.md) for measurements, tests, known limitations and next steps. The [device](docs/device.md) and [media](docs/media.md) notes include standalone Clang test commands.
