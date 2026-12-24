// Main thread: all mm_* calls. CoreAudio: render only, never enters Blood.
#include <AudioToolbox/AudioToolbox.h>
#include <math.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

enum { frames = 128, channels = 2, capacity = 32 };
typedef struct {
    float pcm[frames * channels];
    uint64_t start, loopStart, loopEnd;
} Block;

_Static_assert(ATOMIC_LLONG_LOCK_FREE == 2, "need lock-free 64-bit atomics");
static AudioUnit unit;
static Block ring[capacity];
// Producer publishes complete blocks via written; consumer releases via readCount.
static _Atomic uint64_t written, readCount, position, underruns, peak;
static atomic_flag consuming = ATOMIC_FLAG_INIT;
static unsigned offset; // consumer-owned until reset takes the gate
static bool playing;

uint64_t mm_position(void) { return atomic_load(&position); }
uint64_t mm_underruns(void) { return atomic_load(&underruns); }
uint64_t mm_peak(void) { return atomic_exchange(&peak, 0); }

uint64_t mm_room(void) {
    return capacity - (atomic_load(&written) - atomic_load(&readCount));
}

void mm_submit(const float *pcm, size_t samples, uint64_t start,
               uint64_t loopStart, uint64_t loopEnd) {
    if (!pcm || samples != frames * channels || !mm_room()) return;
    uint64_t w = atomic_load(&written);
    Block *b = &ring[w % capacity];
    memcpy(b->pcm, pcm, sizeof b->pcm);
    b->start = start;
    b->loopStart = loopStart;
    b->loopEnd = loopEnd;
    atomic_store(&written, w + 1);
}

static uint64_t resetQueue(uint64_t frame, bool keepPosition) {
    // Only the main thread may wait, and only for an in-progress copy.
    while (atomic_flag_test_and_set(&consuming)) sched_yield();
    if (keepPosition) frame = atomic_load(&position);
    atomic_store(&readCount, atomic_load(&written));
    offset = 0;
    playing = false;
    atomic_store(&position, frame);
    atomic_store(&peak, 0);
    atomic_flag_clear(&consuming);
    return frame;
}

void mm_reset(uint64_t frame) { resetQueue(frame, false); }

// Drop producer lookahead on a live pad hit. Read the next unconsumed
// frame under the same gate so a racing callback cannot rewind the beat.
uint64_t mm_recue(void) { return resetQueue(0, true); }

static void consume(float *out, unsigned count) {
    if (atomic_flag_test_and_set(&consuming)) {
        memset(out, 0, (size_t)count * channels * sizeof(float));
        return;
    }
    float max = 0;
    uint64_t r = atomic_load(&readCount);
    while (count) {
        if (r == atomic_load(&written)) {
            memset(out, 0, (size_t)count * channels * sizeof(float));
            if (playing) atomic_fetch_add(&underruns, 1);
            break;
        }
        playing = true;
        const Block *b = &ring[r % capacity];
        unsigned n = count < frames - offset ? count : frames - offset;
        for (unsigned i = 0; i < n * channels; ++i) {
            float x = b->pcm[offset * channels + i];
            if (!isfinite(x)) x = 0;
            if (fabsf(x) > max) max = fabsf(x);
            *out++ = x > 1 ? 1 : x < -1 ? -1 : x;
        }
        count -= n;
        offset += n;
        uint64_t next = b->start + offset;
        if (b->loopEnd > b->loopStart && next >= b->loopEnd)
            next = b->loopStart + (next - b->loopEnd) % (b->loopEnd - b->loopStart);
        atomic_store(&position, next);
        if (offset == frames) {
            offset = 0;
            atomic_store(&readCount, ++r);
        }
    }
    double milli = (double)max * 1000 + 0.5;
    uint64_t value = milli >= (double)UINT64_MAX ? UINT64_MAX : (uint64_t)milli;
    uint64_t old = atomic_load(&peak);
    // Only the meter's exchange-to-zero can race this update.
    if (value > old && !atomic_compare_exchange_strong(&peak, &old, value))
        atomic_store(&peak, value);
    atomic_flag_clear(&consuming);
}

static OSStatus render(void *ctx, AudioUnitRenderActionFlags *flags,
                       const AudioTimeStamp *time, UInt32 bus, UInt32 count,
                       AudioBufferList *data) {
    (void)ctx; (void)flags; (void)time; (void)bus;
    if (!data || data->mNumberBuffers != 1 || !data->mBuffers[0].mData ||
        data->mBuffers[0].mDataByteSize < count * channels * sizeof(float))
        return kAudio_ParamError;
    consume(data->mBuffers[0].mData, count);
    return noErr;
}

void mm_stop(void) {
    if (!unit) return;
    AudioOutputUnitStop(unit);
    AudioUnitUninitialize(unit);
    AudioComponentInstanceDispose(unit);
    unit = NULL;
    mm_reset(mm_position());
}

int64_t mm_start(void) {
    if (unit) return 1;
    mm_reset(0);
    atomic_store(&underruns, 0);
    AudioComponentDescription desc = {
        .componentType = kAudioUnitType_Output,
        .componentSubType = kAudioUnitSubType_DefaultOutput,
        .componentManufacturer = kAudioUnitManufacturer_Apple
    };
    AudioComponent component = AudioComponentFindNext(NULL, &desc);
    if (!component) return 0;
    AudioStreamBasicDescription format = {
        .mSampleRate = 48000, .mFormatID = kAudioFormatLinearPCM,
        .mFormatFlags = kAudioFormatFlagsNativeFloatPacked,
        .mBytesPerPacket = channels * sizeof(float), .mFramesPerPacket = 1,
        .mBytesPerFrame = channels * sizeof(float), .mChannelsPerFrame = channels,
        .mBitsPerChannel = 32
    };
    AURenderCallbackStruct callback = { render, NULL };
    OSStatus err = AudioComponentInstanceNew(component, &unit);
    if (!err) err = AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat,
        kAudioUnitScope_Input, 0, &format, sizeof format);
    if (!err) err = AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback,
        kAudioUnitScope_Input, 0, &callback, sizeof callback);
    if (!err) err = AudioUnitInitialize(unit);
    if (!err) err = AudioOutputUnitStart(unit);
    if (!err) return 1;
    mm_stop();
    return err < 0 ? err : -(int64_t)err;
}
