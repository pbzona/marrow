#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/acl.h>
#include <sys/stat.h>
#include <unistd.h>

// The UI owns one slot. Each session retains its own delegate until invalidation;
// a late completion after cancellation cannot write into a newer request's slot.
@interface MMSearchReply : NSObject <NSURLSessionDataDelegate>
@property(nonatomic, strong) NSMutableData *body;
@property(atomic) int64_t result; // pending 0, byte count >0, failure <0
@end

@implementation MMSearchReply
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completion {
    completion(nil); // Never forward the API-key header.
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveData:(NSData *)data {
    if (data.length > 512 * 1024 - self.body.length) {
        self.result = -3;
        [task cancel];
        return;
    }
    [self.body appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    didCompleteWithError:(NSError *)error {
    if (self.result) return;
    NSInteger status = [(NSHTTPURLResponse *)task.response statusCode];
    if (error || !status) self.result = -2;
    else if (status != 200) self.result = -status;
    else self.result = self.body.length ? (int64_t)self.body.length : -4;
}
@end

static MMSearchReply *reply;
static NSURLSessionDataTask *active;

static NSString *text(const uint8_t *bytes, size_t count) {
    return [[NSString alloc] initWithBytes:bytes length:count encoding:NSUTF8StringEncoding];
}

// Keep the secret on the native side. The editor gets status codes only.
static const char keyName[] = "youtube-api-key";

static NSString *trimKey(NSString *key) {
    return [key stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

#ifndef MM_DISCOVERY_TEST
static NSString *keyDirectory(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/Marrow"];
}

static NSString *environmentKey(void) {
    return trimKey(NSProcessInfo.processInfo.environment[@"YOUTUBE_API_KEY"]);
}
#endif

// Pin the directory while operating on its children. It can already exist
// (the optional import tool also lives here). Never follow a Marrow symlink.
static int openKeyDirectory(BOOL create) {
    const char *path = keyDirectory().fileSystemRepresentation;
    if (create && mkdir(path, 0700) && errno != EEXIST) return -1;
    int dir = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (dir < 0) return -1;
    struct stat st;
    if (fstat(dir, &st) || st.st_uid != geteuid() || (st.st_mode & 0022) ||
        (create && fchmod(dir, 0700))) {
        close(dir);
        errno = EACCES;
        return -1;
    }
    return dir;
}

static BOOL privateFile(int fd) {
    struct stat st;
    if (fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_uid != geteuid() ||
        st.st_nlink != 1 || (st.st_mode & 0777) != 0600) return NO;
    // On macOS an inherited ACL can grant access beyond the mode bits.
    acl_t acl = acl_get_fd_np(fd, ACL_TYPE_EXTENDED);
    if (!acl) return errno == ENOENT;
    acl_free(acl);
    return NO;
}

static BOOL validKey(NSString *key) {
    // Reject pasted shell commands, quotes and embedded header separators.
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"];
    return key.length && key.length <= 512 && [key rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound;
}

// A null output is a presence check for the dialog, not a read.
static int64_t savedKey(NSString **out) {
    int dir = openKeyDirectory(NO);
    if (dir < 0) return errno == ENOENT ? -1 : -5;
    int fd = openat(dir, keyName, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
    int error = errno;
    close(dir);
    if (fd < 0) return error == ENOENT ? -1 : -5;
    BOOL safe = privateFile(fd);
    uint8_t bytes[513];
    ssize_t count = safe && out ? read(fd, bytes, sizeof bytes) : 0;
    close(fd);
    if (!safe || count < 0) return -5;
    if (out) {
        if (count == sizeof bytes) return -6;
        NSString *key = trimKey(text(bytes, count));
        if (!validKey(key)) return -6;
        *out = key;
    }
    return 0;
}

static int64_t searchKey(NSString **out) {
    int64_t status = savedKey(out);
    if (status != -1) return status; // Only absence permits environment fallback.
    NSString *key = environmentKey();
    if (!key.length) return -1;
    if (!validKey(key)) return -6;
    *out = key;
    return 0;
}

static BOOL saveKey(NSString *key, BOOL replacing) {
    int dir = openKeyDirectory(YES);
    if (dir < 0) return NO;
    // Publish only a complete, private file. Never truncate the previous key.
    NSString *name = [@".key-" stringByAppendingString:NSUUID.UUID.UUIDString];
    const char *temp = name.fileSystemRepresentation;
    int fd = openat(dir, temp, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    BOOL ok = NO;
    if (fd >= 0) {
        NSData *data = [key dataUsingEncoding:NSUTF8StringEncoding];
        ok = privateFile(fd) && write(fd, data.bytes, data.length) == (ssize_t)data.length && !fsync(fd);
        if (close(fd)) ok = NO;
        if (ok) ok = !renameatx_np(dir, temp, dir, keyName, replacing ? 0 : RENAME_EXCL);
        if (!ok) unlinkat(dir, temp, 0);
    }
    close(dir);
    return ok;
}

static BOOL removeKey(void) {
    int dir = openKeyDirectory(NO);
    if (dir < 0) return NO;
    BOOL ok = !unlinkat(dir, keyName, 0);
    close(dir);
    return ok;
}

int64_t mm_search_manage_key(void) {
    @autoreleasepool {
        int64_t status = savedKey(NULL);
        if (status != 0 && status != -1) return status;
        BOOL saved = status == 0;
        BOOL fallback = environmentKey().length > 0;
        NSAlert *panel = [NSAlert new];
        panel.messageText = @"YouTube Data API key";
        NSString *prompt = saved ? @"Paste a new key to replace the saved one."
            : fallback ? @"A saved key takes priority over YOUTUBE_API_KEY."
                       : @"Paste your key for YouTube metadata searches.";
        panel.informativeText = [prompt stringByAppendingString:
            @" Marrow saves it as plain text in an owner-only file in Application Support, outside your projects."];
        NSSecureTextField *field = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(0, 0, 360, 26)];
        field.placeholderString = saved ? @"Replacement API key" : @"API key";
        panel.accessoryView = field;
        panel.window.initialFirstResponder = field;
        [panel addButtonWithTitle:saved ? @"Replace" : @"Save"];
        [panel addButtonWithTitle:@"Cancel"];
        if (saved) [panel addButtonWithTitle:@"Remove…"];
        NSModalResponse choice = [panel runModal];
        NSString *key = trimKey(field.stringValue);
        field.stringValue = @"";
        if (choice == NSAlertFirstButtonReturn) {
            if (!validKey(key)) return -6;
            return saveKey(key, saved) ? 1 : -7;
        }
        if (saved && choice == NSAlertThirdButtonReturn) {
            NSAlert *confirm = [NSAlert new];
            confirm.messageText = @"Remove the saved YouTube key?";
            confirm.informativeText = fallback ? @"Discovery will use YOUTUBE_API_KEY instead. This does not revoke the key at Google."
                : @"This removes the key from this Mac, not from Google. Your bookmarks will stay in the project.";
            [confirm addButtonWithTitle:@"Cancel"];
            [confirm addButtonWithTitle:@"Remove"];
            if ([confirm runModal] != NSAlertSecondButtonReturn) return 0;
            if (!removeKey()) return -8;
            return fallback ? 3 : 2;
        }
        return 0;
    }
}

int64_t mm_search_start(const uint8_t *query, size_t count, const uint8_t *page, size_t length) {
    @autoreleasepool {
        [active cancel];
        active = nil;
        reply = nil;
        if (!count) return 0;
        NSString *key = nil;
        int64_t error = searchKey(&key);
        if (error) return error;
        NSURLComponents *url = [NSURLComponents componentsWithString:@"https://youtube.googleapis.com/youtube/v3/search"];
        NSMutableArray *items = [@[
            [NSURLQueryItem queryItemWithName:@"part" value:@"snippet"],
            [NSURLQueryItem queryItemWithName:@"type" value:@"video"],
            [NSURLQueryItem queryItemWithName:@"maxResults" value:@"20"],
            [NSURLQueryItem queryItemWithName:@"fields" value:@"nextPageToken,items(id/videoId,snippet(title,channelTitle,description))"],
            [NSURLQueryItem queryItemWithName:@"q" value:text(query, count)]
        ] mutableCopy];
        if (length) [items addObject:[NSURLQueryItem queryItemWithName:@"pageToken" value:text(page, length)]];
        url.queryItems = items;
        // NSURLComponents leaves literal '+' unescaped; form decoders read it as space.
        url.percentEncodedQuery = [url.percentEncodedQuery stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url.URL];
        [request setValue:key forHTTPHeaderField:@"X-Goog-Api-Key"];
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.timeoutIntervalForResource = 20;
        config.URLCache = nil;
        reply = [MMSearchReply new];
        reply.body = [NSMutableData data];
        NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:reply delegateQueue:nil];
        active = [session dataTaskWithRequest:request];
        [active resume];
        [session finishTasksAndInvalidate];
        return 0;
    }
}

int64_t mm_search_size(void) {
    int64_t result = reply.result;
    if (result < 0) {
        active = nil;
        reply = nil;
    }
    return result;
}

void mm_search_take(uint8_t *bytes, size_t count) {
    if (reply.result > 0 && reply.body.length == count) [reply.body getBytes:bytes length:count];
    active = nil;
    reply = nil;
}

void mm_search_browse(const uint8_t *video, size_t count) {
    @autoreleasepool {
        NSString *url = [@"https://www.youtube.com/watch?v=" stringByAppendingString:text(video, count)];
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:url]];
    }
}
