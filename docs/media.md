# Local media worker (macOS)

`platform/media.h` is the C ABI imported by `src/audio/media.blood`. Build `platform/media.m` with Apple Clang, ARC, Foundation, AVFoundation and Accelerate. CommonCrypto provides SHA-256 via the system library. No callback into Blood, Python interpreter, network access or audio device is needed for decode, analysis or transforms.

## Dependencies and verification

Packaged builds prefer `Marrow.app/Contents/MacOS/ffmpeg` and `ffprobe`. For standalone builds install FFmpeg (`brew install ffmpeg`) for independent pitch and stretch. The fallback checks absolute PATH entries, then `/opt/homebrew/bin` and `/usr/local/bin`. The worker launches a process with separate arguments, never a shell.

[build-media.sh](../scripts/build-media.sh) compiles FFmpeg 9.1 and LAME 4.1 from pinned sources, not the Homebrew binaries. Only file and pipe protocols are enabled. No GPL or nonfree configure flags are used. The app contains license notices in `Contents/Resources/Licenses`; each release includes the matching source tarballs and build script in `Marrow-<version>-media-sources.tar.gz`. Extract it and run `bash build-media.sh` in its directory to rebuild offline. See [Media-Notices.txt](../assets/Media-Notices.txt).

Optional stems require the `demucs` CLI with `htdemucs`, its Python/audio dependencies, FFmpeg and locally available model weights. For example, install Demucs into a separate virtual environment and put its `bin` directory on PATH before launching Marrow. Prepare the weights separately if offline: Demucs itself may download them on first use. The app does not install it. Missing tools fail individual jobs, not imports or playback.

Run from the repository root on macOS with FFmpeg installed:

```sh
clang -O2 -Wall -Wextra -Werror -fobjc-arc platform/media.m tests/media_tests.m \
  -framework Foundation -framework AVFoundation -framework Accelerate \
  -o /tmp/marrow-media-tests && /tmp/marrow-media-tests
```

Replace `-O2` with `-O1 -g -fsanitize=address,undefined` or `-O1 -g -fsanitize=thread` for separate sanitizer runs. Apple Clang 21 on arm64 passed these checks. Generated PCM fixtures test channel order and mono duplication, native rates, digest, invalid files, cancellation, stale hashes, cache reuse, silence, a 120 BPM C-major loop with first beat at frame 11025, and real FFmpeg output. A two-second trim becomes exactly 144000 stereo frames at 48 kHz, with zero crossings checked at 440 Hz and at 880 Hz (+12 semitones). A stand-in CLI verifies stem output handling; the missing-Demucs error was tested, **not** real model inference.

## Ownership and limits

- All byte strings are UTF-8 slices without a terminating NUL. No operation belongs on the realtime thread. `mm_load` is synchronous, uses one control-thread import slot and returns native frame count, `-2` for more than 67,108,864 frames (512 MiB decoded) or `-1` for missing/invalid/unsupported media. Read the slot before the next load. `mm_copy` copies interleaved stereo float **samples** into Blood-owned storage. `mm_channels` reports the original channel count, and `mm_release` releases the temporary decode after the copy. `mm_hash` returns the 64 lowercase hex bytes of the original file's SHA-256 when capacity allows.
- AVAudioFile handles mono/stereo regular files; multichannel input is rejected. PCM WAV and float WAV are tested. Generated AIFF, FLAC, AAC/M4A and MP3 also decoded in a manual smoke test. Codec support follows macOS; decoder padding may affect duration. Transforms use the same AVFoundation frame coordinates as playback, not FFmpeg's decoder offsets.
- `mm_job` copies arguments, returns a stable ID and enqueues work on a serial dispatch queue. The worker checks the file hash before using the versioned cache in `~/Library/Caches/Marrow/Media/v1/<sha256>` (override root with absolute `MARROW_MEDIA_CACHE`). Cache entries have no automatic eviction. Do not modify sources during processing. Analysis may hold another full decode. Stretch jobs stream only the requested interval to FFmpeg through a pipe in blocks of at most 16,384 frames. Linear PCM seeks directly to the start. Compressed sources decode sequentially from zero, discarding the prefix to match import coordinates, so late cuts on long compressed sources can still be expensive. The serial worker reuses one verified digest for up to five seconds when device, inode, size and both modification/change timestamps match; it still checks the requested hash. A long separation delays other jobs.
- Poll returns zero pending, otherwise the required byte count, negative for errors. Insufficient capacity does not consume the result; a successful copy consumes it. Poll or cancel every job. Cancel releases its ID immediately, requests subprocess termination and suppresses late results. Hashing/decoding already underway may finish before the queue advances.
- Kind 0 returns a cached stereo float WAV path. The key adds native `[first,end)`, target frame count and effective pitch rate. `asetrate` rounds the pitch-adjusted sample rate to integer Hz (±48 semitones); chained `atempo` stages compensate to hit the requested duration (combined factor 1/64–64). Each pinned interval gets its own cache entry. Track pitch adds to a Preserve clip’s pitch in the same pass. For Rate clips and placed pattern hits, the worker shifts the trimmed source at its natural duration before the engine applies the existing speed, timing and gates. Output is padded/trimmed to exact length. Very short or extreme edits may smear transients or leave silence near the tail.
- Kind 1 returns `bpm<TAB>key<TAB>originFrames`. Onset autocorrelation uses 10 ms windows over roughly 65–190 BPM. The strongest early attack estimates the beat anchor, not a reliable bar downbeat. Pooled FFT chroma is compared with major/minor profiles. Estimates can pick half/double tempo or relative keys; silence yields 0 BPM and `unknown`. Corrections belong to the project, not the analysis cache.
- Kind 2 returns newline-separated local paths for vocals, drums, bass and other. Copy important stems out of the cache before deleting it.
