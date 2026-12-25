# Chop → Kit → arrangement

For a worked example, [build a one-bar beat](workflows.md#make-a-beat-from-several-recordings), then [layer a second pattern or keep a loop while changing kits](workflows.md#layer-two-loops-at-the-same-playhead).

## Collect hits

**C** opens Chop on the selected recording or clip. Drag the top gold handles to set starts. Drag a bottom blue handle left to end a hit early, including the last pad. Option-click that handle to follow the next start again. Playback, saved chops, kit assignments and exports all use the trimmed length. The selected pad letter appears in the top bar. Use the buttons there or right-click a pad:

- **Save slice** (⌘S in Chop) keeps a standalone sample in **Chops**, separate from Songs.
- **Add to kit** also assigns that sound to the first empty pad. Check the kit name and next free pad above the button before adding a hit. The button briefly confirms the assigned pad. When no pads are available, the header reads **Kit full**. Repeat across songs without a separate export or import step. If the kit is full, open it and select a pad and use **Remove sample**.
- **Send to arrangement** returns to the parked playhead and creates a normal clip on the source clip's track, or the first track for library audio. If that lane would change the sound through pitch, gain, pan, mute or solo, Marrow creates a neutral track for the slice instead.
- **Export WAV** writes the selected slice. **Export all** writes one numbered WAV per slice into a folder, choosing another filename on collisions.

These are 48 kHz stereo float WAVs of the individual hit, including its timing, gain and edge ramps, without the backing, metronome or project master gain. Managed copies go in `~/Library/Application Support/Marrow/Samples/`. Identical audio can reuse an existing library entry. Undo changes the project, not the files. Going back with Esc, C or Open kit keeps your cuts and view for this input while the project is open. Reopen a cue with **Chop cue**. **Reset cuts…** asks before restoring the full view and eight equal slices. It does not remove saved audio.

## Reuse saved chops

The **Chops** tab lists hits across projects, including the ones made by **Add to kit** and **Send to arrangement**. It shows lengths in milliseconds. Click **+ Kit** to fill the next empty pad, or drag a chop to a track. Use the inspector’s **Tags** field to label sounds, then filter by `tag:kick` or `tag:snare`.

For a specific pad, open **Kit → Browse chops**. This stops the transport and opens the collection. Choose a pad on the left, click rows to audition them, and click **Assign to pad** to load one. This replaces the pad sound and its settings but keeps the pattern notes. ⌘Z undoes the assignment. Preview alone doesn’t add a file to your project. Esc returns to Kit. The browser and the Chops tab share a search, separate from Songs.

## Start a new kit or remove a sample

**New kit** next to **Load kit** resets all 16 pads. Use **Save kit as…** first if you want to reload the old sounds later. Click the kit name to rename it. **New** in the pattern row creates a new sequence instead.

To remove one sound, click its row or pad, then **Remove sample** above the waveform. Both actions keep the pattern notes, arrangement blocks and saved audio. A cleared pad stays silent until you assign another sound. Use **⌘Z** to undo.

## Play and edit a kit

[Drag numeric controls](workflows.md#adjust-tempo-gain-and-pitch) to adjust by ear. Hold Shift to snap or Option for fine edits. Double-click for exact entry and press Return.

Press **⌘K** from Chop or **K** from the arrangement. The arrangement pauses. Click **Open Chop** at the bottom right or press **⌘C** to return to the same song, clip or cue with your cuts and zoom intact. Plain **C** plays a pad. **Esc** returns to the arrangement. Each project has one kit shared by its patterns. Pads map to the physical keyboard, starting at the bottom left:

```text
1 2 3 4     pads 13–16
Q W E R     pads  9–12
A S D F     pads  5–8
Z X C V     pads  1–4
```

Click a pad to play it or select its row silently. **Assign** uses the recording selected in Songs or Chops before opening Kit. **Browse chops** lets you pick a different hit without leaving Kit. Assignment replaces the sound for that row across all patterns, not its notes.

- Drag across the waveform to select a range or use the gold handles and **In/Out** frame fields. Pinch or scroll vertically to zoom; swipe horizontally or Shift-scroll to pan. **All** resets the view without changing the trim.
- Gain is in dB. Pan runs from −1 to +1. Pitch (semitones) and speed (multiplier) both change playback rate, like a turntable. Attack and decay are fades in milliseconds. **Reverse** plays the selected region backward.
- Pads play together. **Hold** cuts a live pad on key or mouse release. Otherwise it plays through. Set two pads to the same nonzero **Choke** group to let a closed hat cut off an open hat. **M/S** mute or solo a row.

## Edit a pad sample

Right-click a populated pad or its row, or select it and click **Edit sample** at the bottom of Kit. Drag across the large waveform to choose the part you want to play. Drag either gold handle to fine-tune it, or double-click **In** or **Out** to type an exact frame. **Reset trim** restores all the audio assigned to that pad. If you need audio outside a saved slice, go back to its source in Chop and make a longer slice.

Press **Space** or **Preview** to check the sound without recording a note. **Return** stops playback. Adjust pitch, speed, gain and fades below the waveform, or choose **Browse chops** to replace the sound. Edits affect this pad across all patterns. They leave the source file and other pads alone. **⌘Z** undoes an edit. **Done** or **Esc** returns to Kit with the edits in place.

## Sequence or record

**Space** starts or stops a repeating pattern. Click a cell to toggle it. Each page holds 16 sixteenth notes in 4/4. Choose 16, 32 or 64 steps for one, two or four bars. Shortening asks before dropping notes. **Swing** runs from −100 to +100. **0** is straight. Positive values delay the second sixteenth of each pair, negative values play it earlier. Try **+40** for the old 60% feel or **+66.7** for triplets. Double-click and enter `0` to reset. Existing projects keep their timing. Project BPM changes note spacing, not sample speed.

**Cut a phrase short:** Drag horizontally from a note to where it should stop. The gold line shows the selected note’s length; drag its end handle to adjust. Cutoffs snap to sixteenth-note boundaries. Hold **Option** when starting the drag for finer control. To span pages, keep the note selected and use the page buttons to reach its tail. A gate never stretches the audio or changes the pad’s trim.

Right-click a note to select it. **To next** sets its cutoff to the next trigger of that pad, including swing and timing offsets. It uses the current pattern, so apply it again if you move the next trigger. **Full hit** removes the gate. For live keyboard playback, use **Hold** to stop a sample when you release the key.

Drag vertically on a cell to change velocity. Shift-drag left or right for timing. Shift-click or right-click selects a note without deleting it. The fields below the grid edit velocity (1–127), shift (±240 ticks, up to +359 on offbeats to accommodate reverse swing) and gate (0 plays the full sound). There are 960 ticks per quarter note. A gate cuts off a hit without resampling it.

Turn on **Click** (M), choose **Quantize** (0/25/50/75/100%) and press **Record**. Play the pads over the loop. You hear live hits immediately; the new notes join the next pass. Recording overdubs one note per pad per step. Hitting the same cell replaces it. Quantize strength moves new notes toward the nearest swung subdivision; 0% keeps the performed timing at tick resolution. Hold pads record their gate. Click Record again to stop overdubbing, or **Return** to stop playback. ⌘Z and ⇧⌘Z undo and redo; Esc during a drag cancels that gesture.

## Arrange and export

Use **New**, **Duplicate** (⌘D) and the arrows to make variations. Click a pattern or kit name to rename it. **Place at playhead** creates a new track named after the pattern and places the block at the current playhead. Every placement gets its own mixer controls, even when layering loops at the same position. ⌘Z removes the block and its new track together. Alternatively exit with Esc and drag the current pattern badge onto a lane. Move blocks by dragging; hold Shift for free placement. Set **Repeats** (1–128), ⌘D for another linked block or Delete to remove a block. Double-click reopens the pattern. **Make independent** copies its notes into a new pattern; pad sounds are still shared. A hit may ring across repeats but stops at the end of the block.

- **⌘S in Kit** opens **Save kit as…**. If that name is taken, Marrow suggests a numbered copy. Selecting an existing name asks before replacing it. Use **⇧⌘S** for a project copy, or **Esc** then **⌘S** to save the project. The kit file is a `.marrow.kit.json` preset with pad settings and references to source files, not embedded audio. **Load kit** swaps the project's sounds while keeping its sequences. After you choose a preset, Marrow asks whether to save the current kit if any pad has a sample. **Save Kit…** saves it to a separate file before loading, **Don’t Save** loads immediately, and **Cancel** keeps the current kit. Canceling the save or a failed save also stops the load. Keep the WAVs with your backups and relink moved files.
- **WAV** renders one pattern cycle. **Stems** renders each audible pad as an aligned stereo WAV with a numbered suffix, using the same choke timing as the full loop. Existing stem files are not overwritten. The metronome and unrecorded live taps are excluded.
- **MIDI** writes the pattern notes, not audio, to a type-0 file on drum channel 10 (notes 36–51, 960 PPQN). It includes timing, velocity and tempo, even for muted or unassigned rows. Natural hits use a sixteenth-note gate, shortened on retrigger or at the end of the pattern.
- The arrangement's **Export** and **Loop WAV** include placed pattern blocks and normal audio clips together.
