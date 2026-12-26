# Making music in Marrow

[Build and launch](../README.md#build-and-run) · [Kit controls](kit.md) · [Library search](catalog.md#search) · [YouTube setup](discovery.md#optional-audio-import)

For a first session, try [making a beat](#make-a-beat-from-several-recordings) and [layering a second loop](#layer-two-loops-at-the-same-playhead). To practice timing edits without importing anything, open [practice.json](../fixtures/practice.json) in Marrow and follow [the pulse exercise](../README.md#try-slip-cues-and-swapping). Use **⇧⌘S** to save a copy.

| I want to… | Start here |
|---|---|
| Set a value by ear or type an exact number | [Adjust controls](#adjust-tempo-gain-and-pitch) |
| Find a song, import a link or reuse a hit | [Build a library](#build-a-library) |
| Save a phrase or slice a long song | [Keep a phrase](#keep-a-phrase-from-a-long-song) |
| Get back to the same cuts from Kit | [Switch views](#switch-views-without-losing-your-place) |
| Rearrange bars over a backing track | [Chop → Create pattern → Steps](kit.md#rearrange-bars-in-kit) |
| Play drums or record a pattern | [Make a beat](#make-a-beat-from-several-recordings) |
| Stop a sample at the next hit | [Control the cutoff](#control-the-cutoff) |
| Stack loops, make a fill or change kits | [Layer and arrange](#layer-two-loops-at-the-same-playhead) |
| Move or delete several parts together | [Select across tracks](#move-or-delete-a-group-across-tracks) |
| Fit a break to the grid or replace a phrase | [Edit audio on the timeline](#fit-a-break-to-the-grid) |
| Save a kit, export stems or bounce a song | [Choose an output](#choose-what-to-save-or-export) |
| Reopen a session or fix missing audio | [Recover a project](#recover-a-project-or-relink-a-file) |

## Adjust tempo, gain and pitch

Drag the displayed number horizontally or vertically. Right and up increase it. Left and down decrease it. You can press or release a modifier during the drag. The same controls work in the arrangement and in Kit.

- Drag the top **BPM** to change the project tempo. Hold **Shift** for whole beats per minute or **Option** for fine adjustments. Double-click and type `93.5`, then press **Return** for an exact tempo. The BPM in the lower inspector describes the source recording. Set that one to `0` to use its estimate.
- Drag a track’s **dB** value to balance it against another track. Shift snaps to whole dB. Pan runs from `-1` (left) through `0` (center) to `1` (right). Drag the master meter to adjust the full mix.
- Drag **Pitch** under track gain. Shift snaps to semitones. Changes that need FFmpeg processing take effect after release. A pad’s **Pitch** in Kit changes playback speed as well.
- For exact trim frames, note gates, or pattern repeats, double-click the value. The hint shows the valid range. Use **Esc** to cancel a drag or text edit. **⌘Z** undoes one complete edit.

## Build a library

- **Local files:** Press **⌘I** and choose files or a folder. Drag a file straight onto a lane if you also want a clip there. Local files stay at their original paths. In the file browser, double-click a folder to enter it, or paste a path and click **Go**. Use ⌘-click or Shift-click to select multiple items for import. The browser remembers the last folder you used across launches. Canceling leaves the previous location in place.
- **YouTube:** For a public recording you have permission to download, choose **Discovery → Import YouTube link…**, paste the video URL, choose a format and click **Download & Import**. A pasted link needs no API key. To search inside Marrow, [set up Discovery](discovery.md), then use **Import** on a result or bookmark.
- **Saved sounds:** **Songs** holds recordings. **Chops** holds saved slices across projects. Both show new additions first. Press **Tab** if the sidebar is hidden. Click a saved row to load it, then **Preview** to hear it alone or **+ On loop** to hear it against the arrangement. **Stop** ends the preview.

Use **Tags** to label hits `kick`, `snare` or `hat`. Press **⌘F** in the relevant tab and try `tag:kick` or `bpm:85-105 key:Am`. Clear the filter to see everything. Songs and Chops have separate filters.

To remove a row, click **×** and confirm. The file, existing clips and assigned pads stay intact. Import the file again to restore the row. To clear only one pad, use **Remove sample** in Kit instead.

## Keep a phrase from a long song

1. Select the song. Click the narrow overview strip near the phrase, then scroll vertically or pinch over the waveform to zoom. Scroll horizontally to pan. The overview changes what you see. The numbered timeline ruler moves the playhead.
2. In **Source**, Shift-drag across the phrase. Click its colored cue chip to check the boundaries. Rename it, then drag the chip onto a track to use the phrase directly. If you've already trimmed a clip, select it, switch to Source with **W** and choose **Save trim**.
3. For playable slices, choose **Chop cue** on that region. Alternatively press **C** on a song for the whole file, or on an arrangement clip for its trimmed, processed audio.
4. Frame the part you want, then press **V** to divide the visible audio across the current pads. **4 / 8 / 16** change the pad count and replace the cuts. Drag the gold handles at the top to set starts. To cut a hit short, drag its blue handle at the bottom to the left. The dimmed gap stays silent and the next pad starts in the same place. Option-click the blue handle to restore the full slice. Tap **A S D F G H J K** to listen. Pads 9–16 use **Q W E R T Y U I**.
5. Right-click a pad and choose **Save slice** for a reusable WAV, **Add to kit** to also fill the first free pad, or **Send to arrangement** to put a clip at the parked playhead.

A cue references the original recording. A saved slice has its own audio file. **All** zooms out without changing cuts. **Reset cuts…** asks before restoring eight equal slices. Save the slices you want before closing the project, since the working layout lasts only while the project is open.

## Switch views without losing your place

| Where you are | What to press |
|---|---|
| Arrangement | **C** opens Chop on the selection. **K** opens Kit. **⌘C** copies clips. |
| Chop | **⌘K** opens Kit. **⌘S** saves the selected slice. **Esc** returns to the arrangement. |
| Kit | **Open Chop** or **⌘C** returns to the source you came from, including a trimmed clip or cue. Plain **C** plays pad 3. **⌘S** opens **Save kit as…**. **Esc** returns to the arrangement. |
| Browse chops | **Esc** returns to Kit without assigning the preview. |
| A/B Swap | **Tab** compares, **Return** accepts a ready replacement, **Esc** cancels. |

If Kit has no source to return to, press **Esc**, select a song or clip and press **C**. To resume a cue after going back to the arrangement, select its chip and choose **Chop cue** again.

## Make a beat from several recordings

1. Set the project BPM at the top. In a fresh kit, use **Add to kit** on a kick, snare and closed hat in that order. Press **Esc** between songs. For hits you already saved, use **Chops → + Kit** or **Kit → Browse chops** to choose a specific pad.
2. Open Kit, choose **Steps**, select **1** under **Bars** and set the grid to **1/16**. Tap **Z**, **X** and **C** to check the three sounds. If the start is late on every hit, trim the silence with the left gold handle in the pad waveform.
3. Press **Space**. Click steps **1 and 9** on the kick row, **5 and 13** on the snare row, and **1, 3, 5, 7, 9, 11, 13, 15** on the hat row. Drag every other hat down for a quieter accent. Shift-drag a snare slightly right to play it late.
4. To play a part by hand, turn on **M** for the click, choose **Quantize** and click **Record**. Play over the loop. Recorded hits join the next pass. Click **Record** again to stop adding notes, or **Return** to stop playback.
5. Click the pattern name, call it `Drums`, then click **Place at playhead**. Press **Space** in the arrangement to hear it with your tracks. Save with **⌘S**.

Chop lets you audition slices against a backing loop. In Kit, enable **Backing** to monitor the arrangement while you record. See [pad mapping and sound controls](kit.md#play-and-edit-a-kit) for pitch, speed, reverse and envelopes.

## Control the cutoff

| What should change? | What to do in Kit |
|---|---|
| One note in Steps | Drag sideways from the note to its end. Drag the gold end handle to adjust. Hold **Option** at the start for finer control. |
| A phrase should stop at its next trigger | Right-click the first note to select it, then click **To next** below the grid. Repeat after moving the next note. **Full hit** clears the cutoff. |
| Every hit on a pad | Right-click the pad to [edit its sample](kit.md#edit-a-pad-sample). Drag the gold trim handles or enter **In / Out** frames. This affects all patterns using the pad. |
| A live hit should stop when you release the key | Enable **Hold** on the pad. |
| A closed hat should cut off an open hat | Give both pads the same nonzero **Choke** group. |

A note cutoff can shorten a sound. To make audio last longer, [stretch a clip](#fit-a-break-to-the-grid) or slow the pad down, which also lowers its pitch.

## Layer two loops at the same playhead

1. Place the `Drums` pattern. Select its block and set **Repeats** to **4** for four passes. Click the ruler at the block's left edge to park the playhead there.
2. Press **K** and click **New** in the **pattern** row. Leave **New kit** alone: all patterns in the project share one set of pads.
3. Name this pattern `Keys`. Assign a melodic chop to an unused pad via **Browse chops**, then trigger it on step **1**. Try a second hit on **9** and use **To next** on the first if the tails overlap.
4. Click **Place at playhead**. Marrow creates another track at the same position. Set its repeats, then use each track's **M** and **S** to check the parts separately. Adjust track gain and pan. To place a block on an existing track instead, leave Kit with **Esc** and drag the pattern badge onto that lane.

**Tune one layer:** Double-click **Pitch** under the track gain. Enter semitones from −24 to 24. Try `-12` for an octave down, `7` for a fifth up or `0.25` for 25 cents up. Enter `0` to reset. The shift applies to every clip and pattern block on that track, including repeats. A linked copy on another track keeps its own tuning. Timing stays fixed. Wait for FFmpeg processing to finish before exporting.

**Make a fill:** Select a block and press **⌘D**. The copy follows all repeats and still shares the original notes. Select the copy, choose **Make independent**, set **Repeats** to **1**, then double-click to edit just that pattern. Pad assignments remain shared.

**Keep the first kit's sound while using another:** Save the project and use **Save kit as…** for the preset. In Kit, use **WAV** to render one pattern cycle. Import the WAV onto an audio track at the original start, duplicate it for the required repeats, then mute the old pattern track to avoid doubling. Repeat for any other patterns whose sounds you want to keep. Now use **Load kit**. The audio clips keep their sound when pads change.

## Move or delete a group across tracks

Click an audio clip or a pattern block, then **Shift-click** the others. Shift-click again to remove an item from the selection. Drag the body of any selected item to move the whole group. The item you grab snaps to the grid, and the others keep their time offsets and lane spacing. Hold Shift **after** starting the drag for free movement. The group stops at the first or last track and at the start of the song.

Press **Esc** during the drag to cancel. Press **Delete** to remove the selected clips and blocks. **⌘Z** restores the whole move or deletion in one step. Click a single item without dragging to work on it alone.

## Fit a break to the grid

1. Drag the recording onto a lane. Press **G** to cycle snap. Select the clip, seek to the first cut on the numbered ruler and press **S**. Select the right-hand piece, seek to the end of the phrase and press **S** again. Select the middle piece. Move or remove the surrounding pieces if needed.
2. Drag the upper-right **↔** grip to **4 beats** for one bar or **8 beats** for two. **⌘-drag** either edge also stretches. A plain edge drag trims. To land the end on a grid line instead of rounding the clip length, hold **Option** while dragging the ↔ grip. Use **G** before dragging to choose the division. Option uses whole beats when Snap is off. Hold Shift to bypass snap.
3. Set the red loop handles around the phrase, enable **Loop** with **L** and play. Use **Rate** for a pitch change with speed or **Preserve** for pitch-preserving stretch. Preserve requires [FFmpeg](../README.md#build-and-run).

To align a hit inside a clip, park the playhead on the target beat. Grab the clip body near the hit and drag until the peak in the amber waveform meets the pale playhead. Hold **Shift** to move freely if snap pulls the start to the grid. Release to place it, or press **Esc** to cancel.

If the first beat lines up but a later hit rushes, [pin the surrounding beats in Warp](../README.md#tighten-a-sample-against-a-loop) and drag the early hit right. If the whole phrase starts on the wrong sound, **Option-drag** the clip body to slip the audio without moving the clip. Drag right for earlier material or left for later material.

To try another sound in that slot, select the clip and press **B**. Browse candidates with the arrow keys. **Tab** compares the original and candidate. **P** toggles Preserve and **K** requests key matching. [Swap details and limits](../README.md#try-slip-cues-and-swapping).

## Choose what to save or export

| What you want to keep | Command | What you get |
|---|---|---|
| Editable song | **⌘S** in the arrangement | Project JSON with the arrangement, kit, patterns and audio references. **⇧⌘S** in the arrangement saves a copy. |
| One hit or a folder of slices | Chop → **Export WAV** or **Export all** | Individual WAV files without backing or click. Use **Save slice** to add a hit to Chops. |
| Reusable pad setup | Kit → **Save kit as…** | A preset referencing the recordings. **Load kit** offers to save occupied pads before replacing them. |
| One pattern or its individual sounds | Kit → **WAV** or **Stems** | One cycle as a stereo WAV or aligned WAVs per audible pad. Library **Stems** instead [separates an imported recording with Demucs](../README.md#optional-services). |
| Notes for another sequencer | Kit → **MIDI** | Timing, velocity and tempo. Supply sounds in the receiving instrument. |
| A section of the arrangement | **Loop WAV** | One pass between the ruler handles, even with Loop off. |
| The full song | **Export** or **⌘E** in the arrangement | Stereo WAV through the last clip or pattern block. Place patterns first. |

Before a final bounce, stop any preview, check mute and solo buttons and play the loudest section. If the meter shows **CLIP**, lower track gain or drag the top meter to lower master gain. Arrangement exports hard-clip at full scale.

## Recover a project or relink a file

Save once early. After an edit and about 1.5 seconds of inactivity, a project with a file path gets a recovery copy beside it. For `Beat.marrow.json`, look for `Beat.marrow.json.marrow.recovery`. Check timestamps, open the newer copy with **⌘O**, then use **⇧⌘S** to save the recovered work separately.

For a missing recording, select the library row or its arrangement clip, click **Relink** and choose an identical copy. A different recording needs a new import. If a stretch failed, check FFmpeg and click **Retry**.

Back up the project and kit files, original recordings, [managed chops and downloads](../README.md#where-your-samples-live), and `~/Library/Application Support/Marrow/library.json`. Project files and presets reference their audio. Keep a copy of any separated stems you rely on before clearing caches.
