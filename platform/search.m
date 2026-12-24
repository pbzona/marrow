#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <Security/Security.h>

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
static NSDictionary *keyItem(void) {
    return @{ (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: @"Marrow.YouTubeDataAPI",
              (__bridge id)kSecAttrAccount: @"discovery" };
}

static NSString *trimKey(NSString *key) {
    return [key stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *environmentKey(void) {
    return trimKey(NSProcessInfo.processInfo.environment[@"YOUTUBE_API_KEY"]);
}

static BOOL validKey(NSString *key) {
    // Reject pasted shell commands, quotes and embedded header separators.
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-"];
    return key.length && [key rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound;
}

static int64_t searchKey(NSString **out) {
    NSMutableDictionary *query = [keyItem() mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    NSData *data = CFBridgingRelease(result);
    NSString *key;
    if (status == errSecItemNotFound) {
        key = environmentKey();
        if (!key.length) return -1;
    } else {
        // Do not silently switch credentials if the user denied access.
        if (status != errSecSuccess || !data) return -5;
        key = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    }
    if (!validKey(key)) return -6;
    *out = key;
    return 0;
}

static OSStatus saveKey(NSString *key, BOOL replacing) {
    NSData *data = [key dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *values = @{ (__bridge id)kSecValueData: data,
                              (__bridge id)kSecAttrLabel: @"Marrow – YouTube API key" };
    if (replacing) {
        return SecItemUpdate((__bridge CFDictionaryRef)keyItem(), (__bridge CFDictionaryRef)values);
    }
    NSMutableDictionary *item = [keyItem() mutableCopy];
    [item addEntriesFromDictionary:values];
    return SecItemAdd((__bridge CFDictionaryRef)item, NULL);
}

int64_t mm_search_manage_key(void) {
    @autoreleasepool {
        // Check presence without requesting the password or prefilling the field.
        OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)keyItem(), NULL);
        if (status != errSecSuccess && status != errSecItemNotFound) return -5;
        BOOL saved = status == errSecSuccess;
        BOOL fallback = environmentKey().length > 0;
        NSAlert *panel = [NSAlert new];
        panel.messageText = @"YouTube Data API key";
        panel.informativeText = saved ? @"A key is saved in macOS Keychain. Paste a new key to replace it."
            : fallback ? @"Currently using YOUTUBE_API_KEY. A saved key takes priority over the environment."
                       : @"Paste your key for YouTube metadata searches. It stays in macOS Keychain, outside your projects.";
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
            return saveKey(key, saved) == errSecSuccess ? 1 : -7;
        }
        if (saved && choice == NSAlertThirdButtonReturn) {
            NSAlert *confirm = [NSAlert new];
            confirm.messageText = @"Remove the saved YouTube key?";
            confirm.informativeText = fallback ? @"Discovery will use YOUTUBE_API_KEY instead. This does not revoke the key at Google."
                : @"This removes the key from Keychain, not from Google. Your bookmarks will stay in the project.";
            [confirm addButtonWithTitle:@"Cancel"];
            [confirm addButtonWithTitle:@"Remove"];
            if ([confirm runModal] != NSAlertSecondButtonReturn) return 0;
            if (SecItemDelete((__bridge CFDictionaryRef)keyItem()) != errSecSuccess) return -8;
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
