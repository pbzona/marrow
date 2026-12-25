#import "media.h"
#import <AVFoundation/AVFoundation.h>
#import <Accelerate/Accelerate.h>
#import <CommonCrypto/CommonDigest.h>
#import <Foundation/Foundation.h>
#import <fcntl.h>
#import <sys/stat.h>
#import <time.h>
#import <unistd.h>

@interface MMediaJob : NSObject
@property(atomic) BOOL cancelled;
@property(atomic, strong) NSTask *task;
@property(nonatomic, copy) NSString *result;
@property(nonatomic) BOOL failed;
@end
@implementation MMediaJob
@end

static const size_t maxFrames = 64 * 1024 * 1024; // 512 MiB of stereo PCM
static NSFileManager *files(void) { return NSFileManager.defaultManager; }

static NSString *string(const char *bytes, size_t count) {
    if (!bytes || !count || memchr(bytes, 0, count)) return nil;
    return [[NSString alloc] initWithBytes:bytes length:count encoding:NSUTF8StringEncoding];
}

static NSString *localPath(const char *bytes, size_t count) {
    NSString *path = string(bytes, count);
    return path ? [NSURL fileURLWithPath:path].path : nil;
}

static BOOL sameSource(const struct stat *a, const struct stat *b) {
    return a->st_dev == b->st_dev && a->st_ino == b->st_ino && a->st_size == b->st_size &&
           a->st_mtimespec.tv_sec == b->st_mtimespec.tv_sec && a->st_mtimespec.tv_nsec == b->st_mtimespec.tv_nsec &&
           a->st_ctimespec.tv_sec == b->st_ctimespec.tv_sec && a->st_ctimespec.tv_nsec == b->st_ctimespec.tv_nsec;
}

static BOOL unchanged(NSString *path, const struct stat *source) {
    struct stat now;
    return stat(path.fileSystemRepresentation, &now) == 0 && sameSource(source, &now);
}

static NSString *digest(NSString *path, MMediaJob *job, const struct stat *source) {
    FILE *src = fopen(path.fileSystemRepresentation, "rb");
    if (!src) return nil;
    struct stat opened;
    if (source && (fstat(fileno(src), &opened) || !sameSource(source, &opened))) {
        fclose(src);
        return nil;
    }
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    unsigned char block[65536], hash[CC_SHA256_DIGEST_LENGTH];
    size_t n;
    while (!job.cancelled && (n = fread(block, 1, sizeof block, src))) CC_SHA256_Update(&ctx, block, (CC_LONG)n);
    BOOL ok = !job.cancelled && !ferror(src) && (!source || (!fstat(fileno(src), &opened) && sameSource(source, &opened)));
    fclose(src);
    if (!ok) return nil;
    CC_SHA256_Final(hash, &ctx);
    NSMutableString *hex = [NSMutableString string];
    for (size_t i = 0; i < sizeof hash; i++) [hex appendFormat:@"%02x", hash[i]];
    return hex;
}

// Serial worker only. Retain one verified digest, never PCM or an open file.
// Expiry is measured from the last full hash, not extended on hits.
static NSString *workerDigest(NSString *path, MMediaJob *job, const struct stat *source) {
    static struct stat previous;
    static NSString *verified;
    static uint64_t verifiedAt;
    if (verified && sameSource(source, &previous) &&
        clock_gettime_nsec_np(CLOCK_MONOTONIC) - verifiedAt < 5*NSEC_PER_SEC) return verified;
    NSString *actual = digest(path, job, source);
    if (actual && unchanged(path, source)) {
        previous = *source;
        verified = actual;
        verifiedAt = clock_gettime_nsec_np(CLOCK_MONOTONIC);
        return actual;
    }
    return nil;
}

static AVAudioFile *audio(NSString *path) {
    if (!path || ![[files() attributesOfItemAtPath:path error:nil].fileType isEqual:NSFileTypeRegular]) return nil;
    return [[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:path]
                                  commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:nil];
}

static BOOL writePCM(int fd, const char *bytes, size_t left, MMediaJob *job) {
    while (left && !job.cancelled) {
        ssize_t n = write(fd, bytes, left);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return NO;
        bytes += n;
        left -= n;
    }
    return left == 0;
}

// Each job has a fresh reader. Only linear PCM guarantees sample-exact random
// access. Other codecs decode from zero as on import, discarding the prefix.
// Import/analysis supply a destination; transforms stream to the descriptor.
static int64_t readPCM(AVAudioFile *file, int64_t first, int64_t end, MMediaJob *job,
                       float *out, int fd) {
    enum { capacity = 16384 };
    unsigned channels = file.processingFormat.channelCount;
    AVAudioPCMBuffer *block = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:capacity];
    if (!block) return -1;
    int64_t pos = 0;
    if (first && file.fileFormat.streamDescription->mFormatID == kAudioFormatLinearPCM) {
        file.framePosition = first;
        if (file.framePosition != first) return -1;
        pos = first;
    }
    NSMutableData *scratch = fd >= 0 ? [NSMutableData dataWithLength:capacity*8] : nil;
    while (pos < end && !job.cancelled) {
        if (![file readIntoBuffer:block frameCount:(unsigned)MIN(end-pos, capacity) error:nil]) return -1;
        if (!block.frameLength) break;
        unsigned skip = (unsigned)MIN(block.frameLength, MAX(0, first-pos));
        pos += block.frameLength;
        if (skip == block.frameLength) continue;
        if (scratch) out = scratch.mutableBytes;
        float *l = block.floatChannelData[0], *r = block.floatChannelData[channels-1];
        for (unsigned i = skip; i < block.frameLength; i++) {
            *out++ = isfinite(l[i]) ? l[i] : 0;
            *out++ = isfinite(r[i]) ? r[i] : 0;
        }
        if (scratch && !writePCM(fd, scratch.bytes, (block.frameLength-skip)*8, job)) return -1;
    }
    return job.cancelled ? -1 : pos-first;
}

// Analysis owns a separate decode. No worker ever reads the import slot or a Blood pointer.
static int64_t decode(AVAudioFile *file, NSData **pcm, MMediaJob *job) {
    AVAudioFramePosition frames = file.length;
    unsigned channels = file.processingFormat.channelCount;
    if (frames <= 0 || !channels || channels > 2 || file.processingFormat.sampleRate <= 0) return -1;
    if ((size_t)frames > maxFrames) return -2;
    NSMutableData *data = [NSMutableData dataWithLength:(size_t)frames * 8];
    int64_t used = readPCM(file, 0, frames, job, data.mutableBytes, -1);
    if (used <= 0) return -1;
    data.length = used * 8;
    *pcm = data;
    return used;
}

static NSData *loaded;
static NSString *loadedHash;
static uint64_t loadedRate, sourceChannels;

int64_t mm_load(const char *path, size_t n) {
    @autoreleasepool {
        loaded = nil;
        loadedHash = nil;
        loadedRate = sourceChannels = 0;
        NSString *source = localPath(path, n);
        AVAudioFile *file = audio(source);
        NSData *pcm;
        int64_t count = decode(file, &pcm, nil);
        if (count <= 0) return count;
        loadedHash = digest(source, nil, NULL);
        if (!loadedHash) return -1;
        loadedRate = llround(file.processingFormat.sampleRate);
        sourceChannels = file.processingFormat.channelCount;
        loaded = pcm;
        return count;
    }
}

uint64_t mm_rate(void) { return loadedRate; }
uint64_t mm_channels(void) { return sourceChannels; }
void mm_copy(float *dst, size_t samples) {
    if (dst && loaded) memcpy(dst, loaded.bytes, MIN(samples, loaded.length / sizeof(float)) * sizeof(float));
}
void mm_release(void) { loaded = nil; }
uint64_t mm_hash(char *dst, size_t cap) {
    if (dst && loadedHash && cap >= loadedHash.length) memcpy(dst, loadedHash.UTF8String, loadedHash.length);
    return loadedHash.length;
}

// Pool spectral peaks by pitch class and correlate against major/minor key profiles.
static NSString *estimateKey(const float *pcm, size_t frames, double rate, MMediaJob *job) {
    enum { logN = 13, N = 1 << logN };
    if (frames < N) return @"unknown";
    FFTSetup plan = vDSP_create_fftsetup(logN, kFFTRadix2);
    if (!plan) return @"unknown";
    float window[N], re[N], im[N], power[N/2];
    DSPSplitComplex bins = {re, im};
    vDSP_hann_window(window, N, vDSP_HANN_NORM);
    double chroma[12] = {0};
    for (size_t i = 0; i + N <= frames && !job.cancelled; i += MAX(N/2, frames/512)) {
        for (size_t j = 0; j < N; j++) re[j] = window[j] * (pcm[2*(i+j)] + pcm[2*(i+j)+1]);
        memset(im, 0, sizeof im);
        vDSP_fft_zip(plan, &bins, 1, logN, FFT_FORWARD);
        vDSP_zvmags(&bins, 1, power, 1, N/2);
        for (int k = 1; k < N/2 - 1; k++) {
            if (power[k] < 1e-5 || power[k] <= power[k-1] || power[k] <= power[k+1]) continue;
            double offset = 0.5 * (power[k-1]-power[k+1]) / (power[k-1]-2*power[k]+power[k+1]);
            double hz = (k + offset) * rate / N;
            if (hz >= 65 && hz <= 2000) chroma[lround(69 + 12*log2(hz/440)) % 12] += sqrt(power[k]);
        }
    }
    vDSP_destroy_fftsetup(plan);
    static const double profiles[][12] = {
        {6.35,2.23,3.48,2.33,4.38,4.09,2.52,5.19,2.39,3.66,2.29,2.88},
        {6.33,2.68,3.52,5.38,2.60,3.53,2.54,4.75,3.98,2.69,3.34,3.17}
    };
    double total = 0, norm = 0, best = 0, second = 0;
    int key = 0;
    for (int j = 0; j < 12; j++) total += chroma[j];
    if (!total) return @"unknown";
    for (int j = 0; j < 12; j++) {
        if (chroma[j] > 0.8 * total) return @"unknown";
        chroma[j] -= total/12;
        norm += chroma[j]*chroma[j];
    }
    for (int k = 0; k < 24; k++) {
        const double *p = profiles[k/12];
        double mean = 0, sum = 0, scale = 0;
        for (int j = 0; j < 12; j++) mean += p[j]/12;
        for (int j = 0; j < 12; j++) {
            sum += (p[j]-mean) * chroma[(j+k)%12];
            scale += (p[j]-mean)*(p[j]-mean);
        }
        double score = sum / sqrt(norm*scale);
        if (score > best) { second = best; best = score; key = k; }
        else if (score > second) second = score;
    }
    if (best < 0.5 || best-second < 0.04) return @"unknown";
    NSArray *names = @[@"C",@"C#",@"D",@"Eb",@"E",@"F",@"F#",@"G",@"Ab",@"A",@"Bb",@"B"];
    return [NSString stringWithFormat:@"%@ %@", names[key%12], key < 12 ? @"major" : @"minor"];
}

// 10 ms onset envelope. Prefer the first well-supported lag over its multiples.
static NSString *analyse(const float *pcm, size_t frames, double rate, MMediaJob *job) {
    size_t hop = MAX(1, lround(rate/100)), count = frames/hop;
    NSMutableData *buffer = [NSMutableData dataWithLength:count*sizeof(float)];
    float *onset = buffer.mutableBytes;
    double prev = 0, energy = 0;
    for (size_t i = 0; i < count && !job.cancelled; i++) {
        double sum = 0;
        for (size_t j = 0; j < 2*hop; j++) {
            double x = pcm[i*2*hop + j];
            sum += x*x;
        }
        double rms = sqrt(sum/(2*hop));
        // A decaying peak suppresses repeated triggers from within-note modulation.
        onset[i] = fmax(0, rms - prev);
        energy += onset[i]*onset[i];
        prev = fmax(rms, prev * 0.92);
    }
    size_t period = 0, origin = 0;
    double best = energy*0.18, bpm = 0;
    size_t minLag = MAX(1, lround(60*rate/(190*hop)));
    size_t maxLag = MIN(count/2, (size_t)lround(60*rate/(65*hop)));
    for (size_t lag = minLag; lag <= maxLag && !job.cancelled; lag++) {
        double score = 0;
        for (size_t i = lag; i < count; i++) score += onset[i]*onset[i-lag];
        if (score > best*1.02) { best = score; period = lag; }
    }
    if (period) {
        bpm = 60*rate/(period*hop);
        // The strongest early attack is a beat-grid anchor, not a measure classifier.
        for (size_t i = 1; i < MIN(count, period*4); i++)
            if (onset[i] > onset[origin]*1.05) origin = i;
    }
    NSString *key = estimateKey(pcm, frames, rate, job);
    return [NSString stringWithFormat:@"%.3f\t%@\t%zu", bpm, key, origin*hop];
}

static NSString *executable(NSString *name) {
    NSBundle *bundle = NSBundle.mainBundle;
    if ([bundle.bundlePath.pathExtension isEqual:@"app"] &&
        ([name isEqual:@"ffmpeg"] || [name isEqual:@"ffprobe"])) {
        NSString *helper = [bundle pathForAuxiliaryExecutable:name];
        if (helper && [files() isExecutableFileAtPath:helper]) return helper;
    }
    NSString *path = NSProcessInfo.processInfo.environment[@"PATH"] ?: @"";
    for (NSString *dir in [[path stringByAppendingString:@":/opt/homebrew/bin:/usr/local/bin"] componentsSeparatedByString:@":"]) {
        if (!dir.isAbsolutePath) continue;
        NSString *tool = [dir stringByAppendingPathComponent:name];
        if ([files() isExecutableFileAtPath:tool]) return tool;
    }
    return nil;
}

// Prefer a Marrow-specific install so updates need not change the user's
// global Python, Homebrew dependencies or shell configuration.
static NSString *youtubeTool(void) {
    NSString *local = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/Marrow/yt-dlp/bin/yt-dlp"];
    return [files() isExecutableFileAtPath:local] ? local : executable(@"yt-dlp");
}

static BOOL run(MMediaJob *job, NSString *name, NSArray *args, BOOL (^feed)(int), NSString **error) {
    NSString *tool = name.isAbsolutePath ? name : executable(name);
    if (!tool) {
        *error = [name stringByAppendingString:@" not installed"];
        return NO;
    }
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:tool];
    task.arguments = args;
    NSMutableDictionary *environment = [NSProcessInfo.processInfo.environment mutableCopy];
    [environment removeObjectForKey:@"YOUTUBE_API_KEY"];
    if ([tool.lastPathComponent isEqual:@"yt-dlp"]) {
        // Do not pass API credentials, browser settings or unrelated secrets.
        NSMutableDictionary *minimal = [NSMutableDictionary dictionary];
        for (NSString *key in @[@"PATH", @"HOME", @"TMPDIR", @"LANG"]) {
            if (environment[key]) minimal[key] = environment[key];
        }
        task.environment = minimal;
    } else task.environment = environment;
    NSPipe *pipe = feed ? [NSPipe pipe] : nil;
    // A cancelled or failed ffmpeg can close stdin during a write. Suppress
    // SIGPIPE on this descriptor alone, leaving the host's signal policy intact.
    if (feed && (!pipe || fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) < 0)) {
        *error = @"Cannot open audio pipe";
        return NO;
    }
    task.standardInput = pipe ? (id)pipe : NSFileHandle.fileHandleWithNullDevice;
    task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (job.cancelled) return NO;
    NSError *cause;
    if (![task launchAndReturnError:&cause]) {
        *error = cause.localizedDescription;
        return NO;
    }
    job.task = task;
    if (job.cancelled) [task terminate];
    BOOL sent = YES;
    if (feed) {
        sent = !job.cancelled && feed(pipe.fileHandleForWriting.fileDescriptor);
        [pipe.fileHandleForWriting closeFile];
    }
    [task waitUntilExit];
    job.task = nil;
    if (!sent && !task.terminationStatus) {
        *error = @"Cannot decode requested interval";
        return NO;
    }
    if (task.terminationStatus) {
        *error = [NSString stringWithFormat:@"%@ failed (status %d)", name, task.terminationStatus];
        return NO;
    }
    return !job.cancelled;
}

static BOOL rendered(NSString *path, uint64_t target) {
    AVAudioFile *file = audio(path);
    return file && file.length == (int64_t)target && file.processingFormat.sampleRate == 48000 && file.processingFormat.channelCount == 2;
}

static NSString *transform(MMediaJob *job, AVAudioFile *file, NSString *root, const struct stat *source,
                           uint64_t first, uint64_t end, uint64_t target, double pitch, NSString **error) {
    if (end <= first || end > (uint64_t)file.length || !target || target > maxFrames || !isfinite(pitch) || fabs(pitch) > 48) {
        *error = @"Invalid trim, output length or pitch";
        return nil;
    }
    long rate = lround(file.processingFormat.sampleRate * exp2(pitch/12));
    double tempo = (end-first)*48000.0/(target*rate);
    if (rate < 1 || tempo < 1.0/64 || tempo > 64) {
        *error = @"Stretch ratio out of range";
        return nil;
    }
    NSString *name = [NSString stringWithFormat:@"%llu-%llu-%llu-%ld.wav", first, end, target, rate];
    NSString *output = [root stringByAppendingPathComponent:name];
    if (rendered(output, target)) return output;
    NSMutableString *filter = [NSMutableString stringWithFormat:@"asetrate=%ld,aresample=48000", rate];
    // Give atempo a complete window even on short cuts; final trim removes the tail.
    if (tempo != 1) [filter appendString:@",apad=pad_len=4096"];
    while (tempo < 0.5) { [filter appendString:@",atempo=0.5"]; tempo *= 2; }
    while (tempo > 2) { [filter appendString:@",atempo=2"]; tempo /= 2; }
    if (tempo != 1) [filter appendFormat:@",atempo=%.15g", tempo];
    [filter appendFormat:@",apad=whole_len=%llu,atrim=end_sample=%llu", target, target];
    NSString *temp = [root stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".wav"]];
    NSArray *args = @[@"-nostdin",@"-v",@"error",@"-f",@"f32le",@"-ar",@(file.processingFormat.sampleRate).stringValue,
                      @"-ac",@"2",@"-i",@"pipe:0",@"-af",filter,@"-ar",@"48000",@"-ac",@"2",@"-c:a",@"pcm_f32le",temp];
    BOOL ok = run(job, @"ffmpeg", args, ^BOOL(int fd) {
        return readPCM(file, first, end, job, NULL, fd) == (int64_t)(end-first);
    }, error) && rendered(temp, target);
    if (ok && !unchanged(file.url.path, source)) {
        *error = @"Source changed; reimport audio";
        ok = NO;
    }
    if (ok && !job.cancelled && rename(temp.fileSystemRepresentation, output.fileSystemRepresentation) == 0) return output;
    [files() removeItemAtPath:temp error:nil];
    return nil;
}

static NSString *stemList(NSString *dir) {
    NSMutableArray *paths = [NSMutableArray array];
    for (NSString *name in @[@"vocals.wav", @"drums.wav", @"bass.wav", @"other.wav"]) {
        NSString *path = [dir stringByAppendingPathComponent:name];
        if (audio(path).length <= 0) return nil;
        [paths addObject:path];
    }
    return [paths componentsJoinedByString:@"\n"];
}

static NSString *separate(MMediaJob *job, NSString *source, NSString *root, NSString **error) {
    NSString *output = [root stringByAppendingPathComponent:@"htdemucs"];
    NSString *cached = stemList(output);
    if (cached) return cached;
    NSString *temp = [root stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSArray *args = @[@"-n",@"htdemucs",@"--filename",@"{stem}.{ext}",@"-o",temp,source];
    NSString *dir = [temp stringByAppendingPathComponent:@"htdemucs"];
    if (run(job, @"demucs", args, nil, error) && stemList(dir) && !job.cancelled) {
        [files() removeItemAtPath:output error:nil];
        [files() moveItemAtPath:dir toPath:output error:nil];
    }
    [files() removeItemAtPath:temp error:nil];
    return stemList(output);
}

static NSString *process(MMediaJob *job, NSString *path, NSString *hash, uint64_t first, uint64_t end,
                         uint64_t target, double pitch, uint64_t kind, NSString **error) {
    struct stat source;
    if (stat(path.fileSystemRepresentation, &source) || !S_ISREG(source.st_mode)) {
        *error = @"Missing or unsupported audio";
        return nil;
    }
    AVAudioFile *file = audio(path);
    if (file.length <= 0 || !file.processingFormat.channelCount || file.processingFormat.channelCount > 2) {
        *error = @"Missing or unsupported audio";
        return nil;
    }
    NSString *actual = workerDigest(path, job, &source);
    if (!actual || (hash && ![hash isEqual:actual]) || !unchanged(path, &source)) {
        *error = @"Source changed; reimport audio";
        return nil;
    }
    if (job.cancelled) return nil;
    NSString *base = NSProcessInfo.processInfo.environment[@"MARROW_MEDIA_CACHE"];
    if (!base.isAbsolutePath) base = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Marrow/Media"];
    NSString *root = [[base stringByAppendingPathComponent:@"v1"] stringByAppendingPathComponent:actual];
    if (![files() createDirectoryAtPath:root withIntermediateDirectories:YES attributes:nil error:nil]) {
        *error = @"Cannot create media cache";
        return nil;
    }
    if (kind == 0) return transform(job, file, root, &source, first, end, target, pitch, error);
    if (kind == 2) return separate(job, path, root, error);
    if (kind != 1) { *error = @"Unknown media job"; return nil; }
    NSString *output = [root stringByAppendingPathComponent:@"analysis.tsv"];
    NSString *result = [NSString stringWithContentsOfFile:output encoding:NSUTF8StringEncoding error:nil];
    if ([result componentsSeparatedByString:@"\t"].count == 3) return result;
    NSData *pcm;
    int64_t frames = decode(file, &pcm, job);
    if (frames <= 0) { *error = @"Cannot decode audio for analysis"; return nil; }
    result = analyse(pcm.bytes, frames, file.processingFormat.sampleRate, job);
    if (!job.cancelled && ![result writeToFile:output atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
        *error = @"Cannot save analysis";
        return nil;
    }
    return result;
}

static NSMutableDictionary<NSNumber *, MMediaJob *> *jobs;
static dispatch_queue_t worker, downloads;
static uint64_t nextJob;

typedef NSString *(^MediaWork)(MMediaJob *, NSString **);
static uint64_t enqueue(BOOL network, MediaWork work) {
    MMediaJob *job = [MMediaJob new];
    uint64_t token;
    @synchronized (MMediaJob.class) {
        if (!jobs) {
            jobs = [NSMutableDictionary dictionary];
            worker = dispatch_queue_create("marrow.media", DISPATCH_QUEUE_SERIAL);
            downloads = dispatch_queue_create("marrow.downloads", DISPATCH_QUEUE_SERIAL);
        }
        token = ++nextJob;
        jobs[@(token)] = job;
    }
    dispatch_async(network ? downloads : worker, ^{ @autoreleasepool {
        if (job.cancelled) return;
        NSString *error = @"Media processing failed";
        NSString *result = work(job, &error);
        @synchronized (MMediaJob.class) {
            if (!job.cancelled) {
                job.failed = !result;
                job.result = result ?: error;
            }
        }
    }});
    return token;
}

uint64_t mm_job(const char *path, size_t n, const char *hash, size_t hn, uint64_t first, uint64_t end,
                uint64_t targetFrames, double pitch, uint64_t kind) {
    @autoreleasepool {
        NSString *source = localPath(path, n), *expected = string(hash, hn);
        return enqueue(NO, ^NSString *(MMediaJob *job, NSString **error) {
            if (!source || (hn && !expected)) { *error = @"Invalid path or hash"; return nil; }
            return process(job, source, expected, first, end, targetFrames, pitch, kind, error);
        });
    }
}

int64_t mm_poll(uint64_t token, char *dst, size_t cap) {
    @autoreleasepool {
        @synchronized (MMediaJob.class) {
            MMediaJob *job = jobs[@(token)];
            if (job && !job.result) return 0;
            NSString *text = job ? job.result : (token && token <= nextJob ? @"Cancelled or consumed" : @"Unknown job");
            int64_t n = [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
            if (dst && cap >= (size_t)n) {
                memcpy(dst, text.UTF8String, n);
                [jobs removeObjectForKey:@(token)];
            }
            return !job || job.failed ? -n : n;
        }
    }
}

void mm_cancel(uint64_t token) {
    @autoreleasepool {
        NSTask *task;
        @synchronized (MMediaJob.class) {
            MMediaJob *job = jobs[@(token)];
            if (!job) return;
            job.cancelled = YES;
            task = job.task;
            [jobs removeObjectForKey:@(token)];
        }
        if (task.running) [task terminate];
    }
}

// Keep completed recordings outside the disposable analysis cache. Only
// publish a directory once its audio and small metadata record both validate.
static NSString *recording(NSString *folder, NSString *format, NSString *video, NSString **error) {
    NSString *path = [folder stringByAppendingPathComponent:[@"audio." stringByAppendingString:format]];
    AVAudioFile *file = audio(path);
    if (!file || file.length <= 0 || file.processingFormat.channelCount > 2) {
        *error = @"No importable audio. Check that this is a public, non-live video under 20 minutes.";
        return nil;
    }
    if ((uint64_t)file.length > maxFrames) { *error = @"Recording exceeds Marrow’s memory limit"; return nil; }
    NSString *info = [folder stringByAppendingPathComponent:@"metadata.json"];
    *error = @"Invalid YouTube metadata";
    if ([files() attributesOfItemAtPath:info error:nil].fileSize > 16384) return nil;
    NSData *data = [NSData dataWithContentsOfFile:info];
    NSDictionary *metadata = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![metadata isKindOfClass:NSDictionary.class] || ![metadata[@"id"] isEqual:video]) return nil;
    NSString *title = metadata[@"title"], *artist = metadata[@"channel"];
    if (![artist isKindOfClass:NSString.class]) artist = metadata[@"uploader"];
    NSDictionary *result = @{@"path":path,
                             @"title":[title isKindOfClass:NSString.class] ? title : video,
                             @"creator":[artist isKindOfClass:NSString.class] ? artist : @""};
    NSData *json = [NSJSONSerialization dataWithJSONObject:result options:0 error:nil];
    if (json.length > 8192) return nil;
    return [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
}

static NSArray<NSString *> *downloadFormats(void) { return @[@"wav", @"flac", @"m4a", @"mp3", @"mp3"]; }

// Recover completed imports from earlier versions without a network job or
// decoding entire songs into the sample bank. Reuse the worker's validation.
uint64_t mm_existing(const char *path, size_t n, char *dst, size_t cap) {
    @autoreleasepool {
        NSString *folder = localPath(path,n), *name = folder.lastPathComponent;
        if (name.length != 13 || [name characterAtIndex:11] != '-') return 0;
        NSUInteger preset = [name characterAtIndex:12] - '0';
        if (preset >= downloadFormats().count) return 0;
        NSString *video = [name substringToIndex:11], *error = nil;
        NSString *format = downloadFormats()[preset];
        NSString *result = recording(folder,format,video,&error);
        if (!result) return 0;
        NSString *filePath = [folder stringByAppendingPathComponent:[@"audio." stringByAppendingString:format]];
        AVAudioFile *file = audio(filePath);
        NSString *hash = digest(filePath,nil,NULL);
        if (!file || !hash) return 0;
        NSString *row = [NSString stringWithFormat:@"%@\t%lld\t%lld\t%u\t%@",hash,file.length,
                         llround(file.processingFormat.sampleRate),file.processingFormat.channelCount,result];
        NSData *bytes = [row dataUsingEncoding:NSUTF8StringEncoding];
        if (!dst || bytes.length > cap) return 0;
        [bytes getBytes:dst length:bytes.length];
        return bytes.length;
    }
}

static NSString *downloadAudio(MMediaJob *job, NSString *video, uint64_t preset, NSString *root, NSString *tool, NSString **error) {
    NSArray *formats = downloadFormats();
    NSCharacterSet *alphabet = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"];
    if (video.length != 11 || [video rangeOfCharacterFromSet:alphabet.invertedSet].location != NSNotFound || preset >= formats.count) {
        *error = @"Invalid YouTube video or audio preset";
        return nil;
    }
    NSString *format = formats[preset];
    NSString *dest = [root stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%llu",video,preset]];
    if ([files() fileExistsAtPath:dest]) return recording(dest,format,video,error);
    NSString *ffmpeg = executable(@"ffmpeg");
    if (!tool) {
        *error = @"Install yt-dlp: brew install yt-dlp";
        return nil;
    }
    if (!ffmpeg || !executable(@"ffprobe")) {
        *error = @"Install FFmpeg: brew install ffmpeg";
        return nil;
    }
    NSString *stage = [root stringByAppendingPathComponent:[@".import-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    if (![files() createDirectoryAtPath:stage withIntermediateDirectories:YES attributes:nil error:nil]) {
        *error = @"Cannot create the Marrow download directory in Music";
        return nil;
    }
    @try {
        // Ignore local plugins/config (especially exec hooks, credentials and
        // custom output paths). Only a canonical single-video URL reaches the tool.
        NSArray *args = @[@"--ignore-config", @"--no-plugin-dirs", @"--no-remote-components",
                          @"--no-cookies", @"--no-cookies-from-browser", @"--no-cache-dir",
                          @"--no-playlist", @"--no-overwrites", @"--no-progress", @"--no-simulate",
                          @"--socket-timeout", @"20", @"--retries", @"2", @"--max-filesize", @"128M",
                          @"--match-filters", @"availability=public & !is_live & !has_drm & duration<=1200",
                          @"--ffmpeg-location", ffmpeg.stringByDeletingLastPathComponent,
                          @"-f", preset == 2 ? @"bestaudio[ext=m4a]/bestaudio" : @"bestaudio",
                          @"-x", @"--audio-format", format, @"--audio-quality", preset == 4 ? @"192K" : @"320K",
                          @"--paths", stage, @"-o", @"audio.%(ext)s",
                          @"--print-to-file", @"after_move:%(.{id,title,channel,uploader})j",
                          [stage stringByAppendingPathComponent:@"metadata.json"],
                          @"--", [@"https://www.youtube.com/watch?v=" stringByAppendingString:video]];
        if (!run(job,tool,args,nil,error)) {
            *error = @"yt-dlp failed. Check availability, your connection, and yt-dlp updates.";
            return nil;
        }
        if (job.cancelled || !recording(stage,format,video,error)) return nil;
        if (![files() moveItemAtPath:stage toPath:dest error:nil]) {
            *error = @"Could not save recording in Music/Marrow/YouTube";
            return nil;
        }
        return recording(dest,format,video,error);
    } @finally {
        [files() removeItemAtPath:stage error:nil];
    }
}

uint64_t mm_download(const char *video, size_t n, uint64_t preset) {
    @autoreleasepool {
        NSString *source = string(video,n);
        NSString *music = [files() URLsForDirectory:NSMusicDirectory inDomains:NSUserDomainMask].firstObject.path;
        NSString *root = [music stringByAppendingPathComponent:@"Marrow/YouTube"];
        if (!root || !source) return 0;
        return enqueue(YES, ^NSString *(MMediaJob *job, NSString **error) {
            return downloadAudio(job,source,preset,root,youtubeTool(),error);
        });
    }
}
