// Exercise the real AppKit dialogs against an in-memory Security.framework
// substitute. Never access a developer's Keychain or send a network request.
#import <AppKit/AppKit.h>
#import <Security/Security.h>
#include <assert.h>

static NSData *stored;
static BOOL denied;
static unsigned reads;

static NSDictionary *checked(CFDictionaryRef query) {
    NSDictionary *q = (__bridge NSDictionary *)query;
    assert([q[(__bridge id)kSecClass] isEqual:(__bridge id)kSecClassGenericPassword]);
    assert([q[(__bridge id)kSecAttrService] isEqual:@"Marrow.YouTubeDataAPI"]);
    assert([q[(__bridge id)kSecAttrAccount] isEqual:@"discovery"]);
    return q;
}
static OSStatus lookup(CFDictionaryRef query, CFTypeRef *out) {
    NSDictionary *q = checked(query);
    if (denied) return errSecAuthFailed;
    if (!stored) return errSecItemNotFound;
    if (out) {
        assert([q[(__bridge id)kSecReturnData] boolValue]);
        *out = CFBridgingRetain(stored);
        reads++;
    }
    return errSecSuccess;
}
static OSStatus insertItem(CFDictionaryRef query, CFTypeRef *out) {
    assert(!stored && !out);
    stored = checked(query)[(__bridge id)kSecValueData];
    return errSecSuccess;
}
static OSStatus updateItem(CFDictionaryRef query, CFDictionaryRef values) {
    checked(query);
    assert(stored);
    if (denied) return errSecAuthFailed;
    stored = ((__bridge NSDictionary *)values)[(__bridge id)kSecValueData];
    return errSecSuccess;
}
static OSStatus deleteItem(CFDictionaryRef query) {
    checked(query);
    assert(stored);
    stored = nil;
    return errSecSuccess;
}
#define SecItemCopyMatching lookup
#define SecItemAdd insertItem
#define SecItemUpdate updateItem
#define SecItemDelete deleteItem
#import "../platform/search.m"

// Feed a synthetic value into the actual secure text control. A confirmation
// dialog has no input field. Cancel must never write its pending input.
static void respond(NSString *value, NSModalResponse choice, NSModalResponse confirm) {
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.05 repeats:NO block:^(NSTimer *unused) {
        (void)unused;
        NSWindow *modal = NSApp.modalWindow;
        assert(modal);
        if (value) {
            NSSecureTextField *field = (NSSecureTextField *)modal.initialFirstResponder;
            assert([field isKindOfClass:NSSecureTextField.class]);
            assert(!field.stringValue.length);
            field.stringValue = value;
        }
        [NSApp stopModalWithCode:choice];
        if (confirm) respond(nil,confirm,0);
    }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSModalPanelRunLoopMode];
}

int main(void) {
    @autoreleasepool {
        // This test expects an explicitly fake environment, set by its runner.
        assert([environmentKey() isEqual:@"fake-fallback"]);
        [NSApplication sharedApplication];
        [NSApp finishLaunching];
        NSString *key = nil;
        assert(searchKey(&key) == 0 && [key isEqual:@"fake-fallback"]);
        respond(@"  test-only_123  ", NSAlertFirstButtonReturn, 0);
        assert(mm_search_manage_key() == 1 && reads == 0);
        assert(searchKey(&key) == 0 && [key isEqual:@"test-only_123"]);
        respond(@"ignored", NSAlertSecondButtonReturn, 0);
        assert(mm_search_manage_key() == 0 && reads == 1);
        respond(@"bad key", NSAlertFirstButtonReturn, 0);
        assert(mm_search_manage_key() == -6);
        assert(searchKey(&key) == 0 && [key isEqual:@"test-only_123"]);
        respond(@"replaced", NSAlertFirstButtonReturn, 0);
        assert(mm_search_manage_key() == 1);
        assert(searchKey(&key) == 0 && [key isEqual:@"replaced"]);
        denied = YES;
        assert(searchKey(&key) == -5 && mm_search_manage_key() == -5);
        denied = NO;
        respond(@"", NSAlertThirdButtonReturn, NSAlertFirstButtonReturn);
        assert(mm_search_manage_key() == 0 && stored);
        respond(@"", NSAlertThirdButtonReturn, NSAlertSecondButtonReturn);
        assert(mm_search_manage_key() == 3 && !stored);
        assert(searchKey(&key) == 0 && [key isEqual:@"fake-fallback"]);
        puts("Discovery key dialog tests passed");
    }
}
