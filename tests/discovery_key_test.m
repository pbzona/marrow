// Compile out both production credential sources, even when run unconfigured.
#import <AppKit/AppKit.h>
#include <assert.h>
#define MM_DISCOVERY_TEST 1
static NSString *directory;
static NSString *fallback;
static NSString *keyDirectory(void) { return directory; }
static NSString *environmentKey(void) { return fallback; }
#import "../platform/search.m"

static void checkFiles(void) {
    NSString *file = [directory stringByAppendingPathComponent:@"youtube-api-key"];
    const char *path = file.fileSystemRepresentation;
    NSString *key = nil;
    assert(searchKey(&key) == -1);
    assert(access(directory.fileSystemRepresentation, F_OK) == -1);
    fallback = @"fake-fallback";
    assert(searchKey(&key) == 0 && [key isEqual:fallback]);
    assert(saveKey(@"synthetic", NO));
    struct stat st;
    assert(!stat(directory.fileSystemRepresentation, &st) && (st.st_mode & 0777) == 0700);
    assert(!stat(path, &st) && (st.st_mode & 0777) == 0600);
    assert(st.st_uid == geteuid() && st.st_size == 9);
    assert(!saveKey(@"no-overwrite", NO));
    assert(searchKey(&key) == 0 && [key isEqual:@"synthetic"]);
    assert(!chmod(path, 0644));
    assert(searchKey(&key) == -5 && savedKey(NULL) == -5);
    assert(!chmod(path, 0600));
    assert(!truncate(path, 0));
    assert(searchKey(&key) == -6 && savedKey(NULL) == 0);
    assert(!truncate(path, 4096) && searchKey(&key) == -6);
    NSString *sibling = [directory stringByAppendingPathComponent:@"library.json"];
    assert(!link(path, sibling.fileSystemRepresentation));
    assert(searchKey(&key) == -5);
    assert(!unlink(sibling.fileSystemRepresentation));
    assert([@"{}" writeToFile:sibling atomically:NO encoding:NSUTF8StringEncoding error:NULL]);
    assert(saveKey(@"new-key", YES));
    assert(!stat(path, &st) && (st.st_mode & 0777) == 0600);
    assert(searchKey(&key) == 0 && [key isEqual:@"new-key"]);
    assert(removeKey());
    assert(!stat(sibling.fileSystemRepresentation, &st) && st.st_size == 2);
    assert(!unlink(sibling.fileSystemRepresentation));
    assert(!symlink("missing", path) && searchKey(&key) == -5);
    assert(!unlink(path));
    assert(!mkfifo(path, 0600) && searchKey(&key) == -5);
    assert(!unlink(path));
    assert(!rmdir(directory.fileSystemRepresentation)); // no leftover temporary files
    assert(!symlink(".", directory.fileSystemRepresentation));
    assert(searchKey(&key) == -5 && !saveKey(@"ignored", NO));
    assert(!unlink(directory.fileSystemRepresentation));
}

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

int main(int argc, const char **argv) {
    @autoreleasepool {
        char root[] = "/tmp/marrow-key-test.XXXXXX";
        assert(mkdtemp(root));
        directory = [[NSString stringWithUTF8String:root] stringByAppendingPathComponent:@"Marrow"];
        checkFiles();
        if (argc == 2 && !strcmp(argv[1], "--files")) {
            assert(!rmdir(root));
            puts("Discovery key file tests passed");
            return 0;
        }
        [NSApplication sharedApplication];
        [NSApp finishLaunching];
        NSString *key = nil;
        assert(searchKey(&key) == 0 && [key isEqual:@"fake-fallback"]);
        respond(@"  test-only_123  ", NSAlertFirstButtonReturn, 0);
        assert(mm_search_manage_key() == 1);
        assert(searchKey(&key) == 0 && [key isEqual:@"test-only_123"]);
        respond(@"ignored", NSAlertSecondButtonReturn, 0);
        assert(mm_search_manage_key() == 0);
        respond(@"bad key", NSAlertFirstButtonReturn, 0);
        assert(mm_search_manage_key() == -6);
        assert(searchKey(&key) == 0 && [key isEqual:@"test-only_123"]);
        respond(@"replaced", NSAlertFirstButtonReturn, 0);
        assert(mm_search_manage_key() == 1);
        assert(searchKey(&key) == 0 && [key isEqual:@"replaced"]);
        respond(@"", NSAlertThirdButtonReturn, NSAlertFirstButtonReturn);
        assert(mm_search_manage_key() == 0 && savedKey(NULL) == 0);
        respond(@"", NSAlertThirdButtonReturn, NSAlertSecondButtonReturn);
        assert(mm_search_manage_key() == 3 && savedKey(NULL) == -1);
        assert(searchKey(&key) == 0 && [key isEqual:@"fake-fallback"]);
        fallback = nil;
        assert(saveKey(@"local-only", NO));
        respond(@"", NSAlertThirdButtonReturn, NSAlertSecondButtonReturn);
        assert(mm_search_manage_key() == 2 && searchKey(&key) == -1);
        assert(!rmdir(directory.fileSystemRepresentation) && !rmdir(root));
        puts("Discovery key dialog tests passed");
    }
}
