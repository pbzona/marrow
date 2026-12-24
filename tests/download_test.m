// Run with tests/download_test.py, which provides a temporary download root
// and a fixture-only executable in place of the YouTube network step.
#import "../platform/media.m"
#include <assert.h>

static uint64_t submit(NSString *video, uint64_t preset, NSString *root) {
    return enqueue(YES, ^NSString *(MMediaJob *job, NSString **error) {
        return downloadAudio(job, video, preset, root, executable(@"yt-dlp"), error);
    });
}

static NSString *finish(uint64_t token, BOOL success) {
    char bytes[8192];
    for (int i = 0; i < 1500; i++) {
        int64_t n = mm_poll(token,bytes,sizeof bytes);
        if (n == 0) { usleep(10000); continue; }
        assert(llabs(n) <= (int64_t)sizeof bytes);
        NSString *result = string(bytes,llabs(n));
        if (success != (n > 0)) NSLog(@"Unexpected worker result: %@",result);
        assert(success == (n > 0));
        return result;
    }
    abort();
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        assert(argc == 2);
        NSString *root = [NSString stringWithUTF8String:argv[1]];
        assert([[executable(@"yt-dlp") stringByDeletingLastPathComponent] isEqual:root]);
        NSString *video = @"Test0Abcd_1";
        NSArray *formats = @[@"wav",@"flac",@"m4a",@"mp3",@"mp3"];
        finish(submit(@"invalid-url!",0,root),NO);
        finish(submit(video,5,root),NO);
        for (NSUInteger i=0; i<formats.count; i++) {
            NSString *text = finish(submit(video,i,root),YES);
            NSDictionary *record = [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            assert([record[@"title"] isEqual:@"Fixture pulse"] && [record[@"creator"] isEqual:@"Local"]);
            NSString *path = record[@"path"];
            assert([path.pathExtension isEqual:formats[i]]);
            NSString *dir = path.stringByDeletingLastPathComponent;
            char row[9000], hash[64];
            size_t size = mm_existing(dir.UTF8String,strlen(dir.UTF8String),row,sizeof row);
            NSArray *fields = [string(row,size) componentsSeparatedByString:@"\t"];
            assert(fields.count == 5 && [fields[4] isEqual:text]);
            int64_t frames = mm_load(path.UTF8String,strlen(path.UTF8String));
            assert(frames > 0 && frames == [fields[1] longLongValue]);
            assert(mm_hash(hash,sizeof hash) == sizeof hash && [fields[0] isEqual:string(hash,sizeof hash)]);
            assert(mm_rate() == (uint64_t)[fields[2] longLongValue] && mm_channels() == (uint64_t)[fields[3] longLongValue]);
            mm_release();
            assert([finish(submit(video,i,root),YES) isEqual:text]);
        }
        finish(submit(@"Private0000",0,root),NO);
        finish(submit(@"Failure0000",0,root),NO);
        uint64_t token = submit(@"Cancel00000",0,root);
        NSString *ready = [root stringByAppendingPathComponent:@"running"];
        for (int i=0; i<200 && ![files() fileExistsAtPath:ready]; i++) usleep(10000);
        assert([files() fileExistsAtPath:ready]);
        mm_cancel(token);
        finish(token,NO);
        dispatch_sync(downloads, ^{});
        for (NSString *entry in [files() contentsOfDirectoryAtPath:root error:nil]) {
            assert(![entry hasPrefix:@".import-"] && ![entry hasPrefix:@"Failure0000-"] &&
                   ![entry hasPrefix:@"Private0000-"] && ![entry hasPrefix:@"Cancel00000-"]);
        }
        puts("Offline download presets, metadata, reuse, rejected inputs and cancellation passed");
    }
}
