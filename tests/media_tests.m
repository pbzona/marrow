#import "../platform/media.h"
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <assert.h>
#import <math.h>
#import <unistd.h>

static const unsigned rate = 44100;
static const unsigned duration = 8;
static const unsigned frames = duration * rate;

// First second silent, then 440 Hz. The other fixture has C major on a 120 BPM grid.
static NSData *fixture(BOOL chord) {
    uint32_t bytes = 2*frames;
    uint32_t header[] = {0x46464952, 36+bytes, 0x45564157, 0x20746d66, 16, 0x00010001,
                         rate, 2*rate, 0x00100002, 0x61746164, bytes};
    NSMutableData *data = [NSMutableData dataWithBytes:header length:sizeof header];
    [data increaseLengthBy:bytes];
    int16_t *samples = (int16_t *)((char *)data.mutableBytes + sizeof header);
    for (unsigned i = 0; i < frames; i++) {
        double phase = 2*M_PI*i/rate;
        if (!chord) samples[i] = i < rate ? 0 : 14000*sin(440*phase);
        else if (i >= rate/4 && (i-rate/4) % (rate/2) < rate/4) {
            samples[i] = 9000*(sin(261.626*phase)+sin(329.628*phase)+sin(391.995*phase));
        }
    }
    return data;
}

static NSString *finish(uint64_t job, BOOL success) {
    char out[8192];
    for (int i = 0; i < 1000; i++) {
        int64_t len = mm_poll(job, NULL, 0);
        if (!len) { usleep(10000); continue; }
        assert(llabs(len) < (int64_t)sizeof out);
        memset(out, '!', sizeof out);
        assert(mm_poll(job, out, sizeof out) == len);
        assert(out[llabs(len)] == '!');
        NSString *value = [[NSString alloc] initWithBytes:out length:llabs(len) encoding:NSUTF8StringEncoding];
        if (success != (len > 0)) NSLog(@"unexpected job result: %@", value);
        assert(success == (len > 0));
        return value;
    }
    abort();
}

static uint64_t submit(NSString *file, NSString *hash, uint64_t kind, double pitch) {
    return mm_job(file.UTF8String, strlen(file.UTF8String), hash.UTF8String, hash.length,
                  rate, 3*rate, 144000, pitch, kind);
}

static void checkTone(NSString *path, int expectedHz) {
    assert(mm_load(path.UTF8String, strlen(path.UTF8String)) == 144000);
    assert(mm_rate() == 48000 && mm_channels() == 2);
    float *pcm = calloc(144000*2, sizeof(float));
    mm_copy(pcm, 144000*2);
    int rising = 0;
    for (int i = 24000; i < 120000; i++) {
        if (pcm[i*2] > 0 && pcm[i*2-2] <= 0) rising++;
        assert(fabs(pcm[i*2] - pcm[i*2+1]) < 0.0001);
    }
    free(pcm);
    assert(abs(rising-expectedHz*2) <= 3);
}

// Stand in for the optional CLI, not its model. Exercise argument and output layout.
static int mockDemucs(NSArray<NSString *> *args) {
    assert(args.count == 8 && [args[5] isEqual:@"-o"]);
    NSString *dir = [args[6] stringByAppendingPathComponent:@"htdemucs"];
    NSFileManager *fm = NSFileManager.defaultManager;
    assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]);
    for (NSString *stem in @[@"vocals.wav", @"drums.wav", @"bass.wav", @"other.wav"]) {
        assert([fm copyItemAtPath:args[7] toPath:[dir stringByAppendingPathComponent:stem] error:nil]);
    }
    return 0;
}

int main(void) {
    @autoreleasepool {
        NSArray<NSString *> *args = NSProcessInfo.processInfo.arguments;
        if ([args[0].lastPathComponent isEqual:@"demucs"]) return mockDemucs(args);
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]);
        setenv("MARROW_MEDIA_CACHE", dir.fileSystemRepresentation, 1);
        NSString *file = [dir stringByAppendingPathComponent:@"test é ;.wav"];
        const char *src = file.UTF8String;
        size_t length = strlen(src);
        assert(mm_load(src, length) < 0 && mm_rate() == 0);
        assert([@"bad" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil]);
        assert(mm_load(src, length) < 0 && mm_channels() == 0);
        NSData *tone = fixture(NO);
        assert([tone writeToFile:file atomically:YES]);
        assert(mm_load(src, length+1) < 0); // embedded NUL
        assert(mm_load(src, length) == frames && mm_rate() == rate && mm_channels() == 1);
        float *pcm = calloc(frames*2+1, sizeof(float));
        pcm[2*frames] = 7;
        mm_copy(pcm, frames*2+1);
        assert(pcm[2*frames] == 7 && pcm[2*rate+2] == pcm[2*rate+3] && pcm[2*rate+2] > 0.01);
        free(pcm);
        unsigned char sha[32];
        CC_SHA256(tone.bytes, (CC_LONG)tone.length, sha);
        NSMutableString *hash = [NSMutableString string];
        for (int i = 0; i < 32; i++) [hash appendFormat:@"%02x", sha[i]];
        char hex[64];
        assert(mm_hash(hex, sizeof hex) == 64 && memcmp(hex, hash.UTF8String, 64) == 0);
        uint64_t job = submit(file, hash, 0, 0);
        uint64_t cancel = submit(file, hash, 1, 0);
        mm_cancel(cancel);
        assert([finish(cancel, NO) hasPrefix:@"Cancelled"]);
        NSString *stretch = finish(job, YES);
        assert([stretch hasPrefix:dir]);
        checkTone(stretch, 440);
        NSDate *before = [fm attributesOfItemAtPath:stretch error:nil].fileModificationDate;
        assert([finish(submit(file, hash, 0, 0), YES) isEqual:stretch]);
        assert([before isEqual:[fm attributesOfItemAtPath:stretch error:nil].fileModificationDate]);
        NSString *octave = finish(submit(file, hash, 0, 12), YES);
        assert(![octave isEqual:stretch]);
        checkTone(octave, 880);
        assert([tone isEqual:[NSData dataWithContentsOfFile:file]]);
        uint32_t stereo[] = {0x46464952,40,0x45564157,0x20746d66,16,0x00020001,
                             32000,128000,0x00100004,0x61746164,4,0xc0004000};
        assert([[NSData dataWithBytes:stereo length:sizeof stereo] writeToFile:file atomically:YES]);
        assert(mm_load(src, length) == 1 && mm_rate() == 32000 && mm_channels() == 2);
        float pair[2];
        mm_copy(pair, 2);
        assert(pair[0] == 0.5f && pair[1] == -0.5f);
        assert([fixture(YES) writeToFile:file atomically:YES]);
        assert([finish(submit(file, hash, 0, 0), NO) containsString:@"changed"]);
        assert(mm_load(src, length) == frames);
        assert(mm_hash(hex, sizeof hex) == 64);
        NSString *chordHash = [[NSString alloc] initWithBytes:hex length:64 encoding:NSUTF8StringEncoding];
        NSString *analysis = finish(submit(file, chordHash, 1, 0), YES);
        NSLog(@"BPM, key and origin: %@", analysis);
        NSArray<NSString *> *fields = [analysis componentsSeparatedByString:@"\t"];
        assert(fields.count == 3 && fabs(fields[0].doubleValue-120) < 1);
        assert([fields[1] isEqual:@"C major"] && abs(fields[2].intValue-(int)rate/4) < 500);
        assert([finish(submit(file, chordHash, 1, 0), YES) isEqual:analysis]);
        NSMutableData *silence = [tone mutableCopy];
        [silence resetBytesInRange:NSMakeRange(44, silence.length-44)];
        assert([silence writeToFile:file atomically:YES]);
        assert([finish(submit(file, nil, 1, 0), YES) isEqual:@"0.000\tunknown\t0"]);
        assert([fixture(YES) writeToFile:file atomically:YES]);
        setenv("PATH", dir.fileSystemRepresentation, 1);
        if (![fm isExecutableFileAtPath:@"/opt/homebrew/bin/demucs"] && ![fm isExecutableFileAtPath:@"/usr/local/bin/demucs"]) {
            assert([finish(submit(file, chordHash, 2, 0), NO) isEqual:@"demucs not installed"]);
        }
        NSString *mock = [dir stringByAppendingPathComponent:@"demucs"];
        assert([fm createSymbolicLinkAtPath:mock withDestinationPath:[NSURL fileURLWithPath:args[0]].path error:nil]);
        NSArray *stems = [finish(submit(file, chordHash, 2, 0), YES) componentsSeparatedByString:@"\n"];
        assert(stems.count == 4 && [stems.firstObject hasSuffix:@"vocals.wav"]);
        assert([fm removeItemAtPath:dir error:nil]);
        NSLog(@"Media tests passed");
    }
}
