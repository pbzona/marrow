# CoreAudio output verification

On December 24, 2026, the default output on this Apple Silicon Mac (macOS 27.2.1, Apple Clang 21.0.0) reported **48,000 Hz, 512 frames per hardware buffer** (10.67 ms). In a three-second silent playback run the adapter consumed **143,872 stereo frames with 0 ring underruns**. A native producer refilled available slots every ~1 ms. The test also ran 200 resets while the device was active, checked that a paused position stayed fixed, and stopped and reopened the unit. The live test passed again under ThreadSanitizer; the offline tests passed under AddressSanitizer and UndefinedBehaviorSanitizer.

This measures the device adapter, not Blood mixing performance, system-wide hardware dropouts, acoustic latency or audible quality. The live test sends silence. Offline tests use nonzero PCM to verify channel order, clipping, pre-clamp peaks, input ownership, loop wraps, partial reads, ring wrap, underrun padding and seek behavior.

Run from the project root on macOS:

```sh
clang -std=c11 -O2 -Wall -Wextra -Werror tests/device_test.c \
  -framework AudioUnit -framework AudioToolbox -framework CoreAudio \
  -o /tmp/marrow-device-test
/tmp/marrow-device-test          # no hardware required
/tmp/marrow-device-test --live   # also open default output
```

The test includes the implementation directly to exercise the same consumer without hardware. Do not link a second copy. For sanitizer runs replace `-O2` with `-O1 -g -fsanitize=thread` or `-O1 -g -fsanitize=address,undefined`.

## Boundary and clock

- Blood 0.0.20 (#9858feae) `extern service` passes `[f32]` as pointer and sample count. On the main thread, start once, check for `1` (otherwise no component or a negated/negative OSStatus), and submit only while `mm_room()` is nonzero. Each call copies exactly 256 interleaved floats into a 128-frame slot. Invalid sizes and full-ring writes are ignored. The 32 slots hold at most 85.33 ms. Apple's DefaultOutput AudioUnit accepts a 48 kHz client stream; hardware conversion is left to the unit.
- Only C runs on the callback. The producer publishes a block after copying it, and cannot overwrite it until the consumer releases the whole slot. The callback processes arbitrary frame counts, measures the absolute peak before hard clipping to ±1, and substitutes silence for nonfinite samples. `mm_peak()` returns thousandths, rounded, and clears the meter.
- `mm_position()` is the next timeline frame after the PCM consumed by CoreAudio, not the producer cursor or a DAC latency estimate. The producer renders looped PCM; each block carries its start and exclusive loop bounds for cursor updates. Zero loop end disables wrapping. Missing PCM emits silence without advancing. `mm_underruns()` counts short callbacks after consumption begins, not startup or intentional pause; restarting the device clears the session count.
- Call `mm_reset(frame)` before seeking or pausing and stop submitting while paused. Only the main thread may wait for an active copy; a callback that encounters reset outputs silence without waiting. Reset discards queued and partially consumed blocks and clears the meter. It cannot recall audio already handed to the hardware. `mm_stop()` stops, uninitializes and disposes the unit.
