# Local asset catalog

`catalog(p, query, reference)` returns indices into `p.assets`, best match first. Pass an asset **ID** as `reference`, or `0` to rank by project tempo. The reference itself stays in the results if it matches. Recompute indices when the project or query changes; store IDs for persistent selections. A/B Swap ranks a combined snapshot of project and shared metadata. Songs, Chops and the kit picker use the same filters but display newest additions first, regardless of selection or analysis. Project assets come first and take precedence over library rows with the same SHA-256. The search reads no audio or discovery bookmarks.

`src/library/index.blood` saves a versioned, atomic index in `~/Library/Application Support/Marrow/library.json`. Project IDs and cue IDs are reassigned on insertion. Editing metadata updates the shared defaults, but opening an older project does not replace them. New projects start empty; a saved row is loaded on selection, drag, or temporary A/B audition. Only accepting a swap adds its recording to the project. If a recording moved, select it and use **Relink**. A damaged catalog is not overwritten automatically. Back up both the index and the files, since the index contains no audio.

**×** removes the shared entry and its defaults after confirmation. It leaves the audio and project references intact. The index remembers removed hashes so opening old projects or rescanning downloaded files will not silently add them back. Explicitly importing the file or saving the same chop again restores the entry.

## Songs and Chops

The tabs use one shared index and separate filters. Managed Chop captures carry a `chopped` flag in the project, library and kit preset metadata. Older entries from Marrow’s `Library/Application Support/Marrow/Samples/` folder are recognized by location. The shared flag follows the content hash even when a project has its own copy or path. Neither file length nor a name like `kick.wav` changes the category of a normal import. Exporting a WAV by itself does not add a catalog entry.

Favorites are stored by audio hash in the shared index, not in project files. **★ Starred** narrows Chops, the Kit browser and A/B Swap for chopped clips without affecting Songs. Removing a recording from the library clears its star. See [reusing saved chops](kit.md#reuse-saved-chops).

## Search

In **Songs**, **Chops** or **Kit → Browse chops**, open **Tags ▾** to see the tags in that collection and how many recordings use each. Select one or more to require all of them. Click again to remove a tag. **Done** or Escape closes the menu and keeps the results. The **×** beside the search text (or **Clear** in Kit) removes the search and tag filters without changing **★ Starred**. Add tags to a selected recording with **Tags** in the inspector.

The sidebar shows the visible range above the rows. Scroll or drag the scrollbar to browse. Each row shows duration and tags, with a waveform for loaded audio.

Try `drums live bpm:90-120 key:Am tag:break source:tape`. Every whitespace-separated term must match. Matching is case-insensitive. A blank query shows the full selected collection.

- Plain words match substrings in the label, artist, file path, tags, source or key. Different words can match different fields.
- `bpm:90-120` includes both endpoints. Decimal bounds are allowed. The filter uses actual BPM, not half- or double-time alternatives. Unknown tempos do not match.
- `key:Am` matches A minor, not A major. Use `A` or `Amaj` for major. Sharps and flats can be spelled with `#`/`♯` and `b`/`♭`; equivalent spellings such as `C#` and `Db` match. Use compact spellings in the query, even when metadata says `A minor`.
- `tag:break` matches a whole tag. Separate tags in metadata with spaces, commas or semicolons. Repeat `tag:` to require multiple tags.
- `source:tape` matches a substring of the source field only.

Malformed recognized filters return no matches. Manual tempo and key corrections override analysis estimates for both filtering and ranking.

## Ranking

A missing reference ID falls back to project tempo with no key or tag preference. If the reference has no tempo, its key and tags still count. Lower scores rank first, with ties in project order.

1. Take the smallest absolute difference from the target tempo using the candidate's BPM, half BPM or double BPM. Express it as a percentage of the target. Unknown tempo costs 100 points.
2. If the reference has a known key, add 0 for the same key, 1 for relative major/minor, 3 for a fourth or fifth in the same mode, 4 for parallel major/minor, 6 for unknown and 9 otherwise.
3. Subtract one point per distinct shared tag, up to three.

These are suggestions, not restrictions on playback. Run `blood test src/library/catalog_tests.blood` for the filter and ranking fixtures.
