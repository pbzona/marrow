// Standalone white-box tests. See docs/device.md for build and live mode.
#include "../platform/device.c"
#include <assert.h>
#include <stdio.h>
#include <time.h>
#include <unistd.h>

static void offline(void) {
    float pcm[256] = { 0.25f, -0.5f, -1.25f, 2, NAN, INFINITY };
    float out[512];
    mm_reset(104);
    mm_submit(pcm, 255, 104, 100, 106);
    assert(mm_room() == capacity);
    consume(out, 256);
    assert(!mm_underruns() && mm_position() == 104);
    mm_submit(pcm, 256, 104, 100, 106);
    memset(pcm, 0, sizeof pcm);
    assert(mm_room() == capacity - 1 && mm_position() == 104 && !mm_peak());
    consume(out, 1);
    assert(out[0] == 0.25f && out[1] == -0.5f && mm_peak() == 500);
    assert(mm_position() == 105 && mm_room() == capacity - 1);
    consume(out, 1);
    assert(out[0] == -1 && out[1] == 1 && mm_position() == 100);
    consume(out, 126);
    assert(!out[0] && !out[1] && mm_peak() == 2000 && !mm_peak());
    assert(mm_position() == 100 && !mm_underruns());
    for (int i = 0; i <= capacity; ++i) {
        pcm[0] = i / (2.f * capacity);
        mm_submit(pcm, 256, 128 * i, 0, 0);
    }
    assert(mm_room() == 0);
    for (int i = 0; i < capacity / 2; ++i) {
        consume(out, 256);
        assert(out[0] == 2*i / (2.f * capacity) && out[256] == (2*i+1) / (2.f * capacity));
    }
    assert(mm_room() == capacity && mm_position() == frames * capacity);
    mm_submit(pcm, 256, frames * capacity, 0, 0);
    consume(out, 179);
    assert(mm_underruns() == 1 && mm_position() == frames * (capacity + 1));
    for (int i = 256; i < 358; ++i) assert(!out[i]);
    mm_submit(pcm, 256, frames * (capacity + 1), 0, 0);
    mm_submit(pcm, 256, frames * (capacity + 2), 0, 0);
    consume(out, 23);
    mm_reset(777);
    consume(out, 256);
    for (int i = 0; i < 512; ++i) assert(!out[i]);
    assert(mm_room() == capacity && mm_position() == 777 && mm_underruns() == 1);
    mm_submit(pcm, 256, 777, 0, 0);
    consume(out, 1);
    assert(out[0] == 0.5f && mm_position() == 778);
    mm_submit(pcm, 256, 905, 0, 0);
    assert(mm_recue() == 778 && mm_room() == capacity);
    mm_submit(pcm, 256, 778, 0, 0);
    consume(out, 128);
    assert(mm_position() == 906 && out[0] == 0.5f);
    puts("offline device tests passed");
}

static void live(void) {
    int64_t status = mm_start();
    if (status != 1) fprintf(stderr, "mm_start: %lld\n", status);
    assert(status == 1);
    AudioDeviceID device;
    UInt32 size = sizeof device;
    assert(!AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
        kAudioUnitScope_Global, 0, &device, &size));
    AudioObjectPropertyAddress addr = { kAudioDevicePropertyBufferFrameSize,
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    UInt32 buffer;
    size = sizeof buffer;
    assert(!AudioObjectGetPropertyData(device, &addr, 0, NULL, &size, &buffer));
    Float64 rate;
    addr.mSelector = kAudioDevicePropertyNominalSampleRate;
    size = sizeof rate;
    assert(!AudioObjectGetPropertyData(device, &addr, 0, NULL, &size, &rate));
    printf("hardware: %.0f Hz, %u frames\n", rate, buffer);

    float silence[256] = {0};
    uint64_t start = clock_gettime_nsec_np(CLOCK_MONOTONIC);
    uint64_t submitted = 0;
    while (clock_gettime_nsec_np(CLOCK_MONOTONIC) - start < 3000000000ULL) {
        uint64_t room = mm_room();
        assert(room <= capacity);
        while (room--) {
            mm_submit(silence, 256, submitted, 0, 0);
            submitted += 128;
        }
        usleep(1000);
    }
    uint64_t consumed = mm_position();
    printf("3s silent stream: %llu frames consumed, %llu underruns\n",
           consumed, mm_underruns());
    assert(consumed > 0 && consumed <= submitted);
    for (int i = 0; i < 200; ++i) {
        mm_reset(i);
        assert(mm_position() == (uint64_t)i && mm_room() == capacity);
        mm_submit(silence, 256, i, 0, 0);
        usleep(250);
    }
    mm_reset(777);
    usleep(60000);
    assert(mm_position() == 777 && mm_room() == capacity);
    mm_stop();
    mm_stop();
    assert(mm_start() == 1 && !mm_underruns() && !mm_position());
    mm_stop();
    puts("live device tests passed");
}

int main(int argc, char **argv) {
    offline();
    if (argc == 2 && !strcmp(argv[1], "--live")) live();
    return 0;
}
