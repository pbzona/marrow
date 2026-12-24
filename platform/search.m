#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>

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

int64_t mm_search_start(const uint8_t *query, size_t count, const uint8_t *page, size_t length) {
    @autoreleasepool {
        [active cancel];
        active = nil;
        reply = nil;
        if (!count) return 0;
        NSString *key = [NSProcessInfo.processInfo.environment[@"YOUTUBE_API_KEY"]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!key.length) return -1;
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
