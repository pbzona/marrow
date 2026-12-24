#pragma once
#include <stddef.h>
#include <stdint.h>

// One import at a time, from a single control thread. Lengths exclude NUL.
int64_t mm_load(const char *path, size_t n);
uint64_t mm_rate(void);
uint64_t mm_channels(void);
void mm_release(void);
void mm_copy(float *dst, size_t samples);
uint64_t mm_hash(char *dst, size_t cap);

// Native source frames [first,end), 48k destination frames, pitch in semitones.
uint64_t mm_job(const char *path, size_t n, const char *hash, size_t hn,
                uint64_t first, uint64_t end, uint64_t targetFrames, double pitch, uint64_t kind);
// A single public YouTube video ID and a fixed audio preset, never CLI options.
uint64_t mm_existing(const char *path, size_t n, char *dst, size_t cap);
uint64_t mm_download(const char *video, size_t n, uint64_t preset);
int64_t mm_poll(uint64_t job, char *dst, size_t cap);
void mm_cancel(uint64_t job);
