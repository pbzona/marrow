// Native keyboard routing without synthetic system-wide input or user files.
#import "../platform/window.m"
#include <assert.h>

static void sendKey(NSString *text, unsigned short code) {
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil characters:text
        charactersIgnoringModifiers:text isARepeat:NO keyCode:code];
    [NSApp postEvent:event atStart:YES];
}

static void inlineInput(NSString *text, unsigned short code) {
    sendKey(text, code);
    char buf[256];
    mm_event(buf, sizeof(buf));
}

static void expectResponse(NSString *keyText, unsigned short code, NSString *expected) {
    sendKey(keyText, code);
    for (int i = 0; i < 200; i++) {
        char buf[256];
        uint64_t n = mm_event(buf, sizeof(buf));
        if (n) {
            assert([string(buf, n) isEqual:expected]);
            return;
        }
    }
    assert(false);
}

static void pickerLocation(void) {
    NSString *suite = NSUUID.UUID.UUIDString;
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:suite];
    NSString *sub = [root stringByAppendingPathComponent:@"Samples"];
    NSString *file = [sub stringByAppendingPathComponent:@"Kick.wav"];
    NSFileManager *fm = NSFileManager.defaultManager;
    assert([fm createDirectoryAtPath:sub withIntermediateDirectories:YES attributes:nil error:nil]);
    assert([fm createFileAtPath:file contents:nil attributes:nil]);
    MMFilePicker *picker = [MMFilePicker new];
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.02 repeats:NO block:^(NSTimer *t) {
        NSTextField *path = [picker valueForKey:@"location"];
        path.stringValue = file;
        [picker go:nil];
    }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSModalPanelRunLoopMode];
    assert([[picker run:window kind:2 title:@"Open" value:root defaults:prefs] isEqual:file]);
    prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
    picker = [MMFilePicker new];
    sendKey(@"\033", 53);
    assert(![picker run:window kind:3 title:@"Save" value:root defaults:prefs]);
    assert([[picker valueForKey:@"directory"] isEqual:sub]);
    assert([fm removeItemAtPath:sub error:nil]);
    picker = [MMFilePicker new];
    sendKey(@"\033", 53);
    assert(![picker run:window kind:1 title:@"Import" value:root defaults:prefs]);
    assert([[picker valueForKey:@"directory"] isEqual:root]);
    assert([[prefs stringForKey:MMLastDirectory] isEqual:sub]);
    [prefs removePersistentDomainForName:suite];
    assert([fm removeItemAtPath:root error:nil]);
}

int main(void) {
    @autoreleasepool {
        mm_window();
        [events removeAllObjects];
        mm_number(566, 11, 90, 25, "120", 3);
        assert(numberField.currentEditor && numberField.currentEditor.selectedRange.length == 3);
        inlineInput(@"9", 25);
        inlineInput(@"8", 28);
        inlineInput(@".", 47);
        inlineInput(@"5", 23);
        expectResponse(@"\r", 36, @"number\t98.5");
        mm_invalid_number();
        assert(numberField.currentEditor.selectedRange.length == 4);
        expectResponse(@"\033", 53, @"key\tescape\t0");
        mm_end_number();
        assert(!numberField && window.contentView.subviews.count == 0);
        expectResponse(@"k", 40, @"key\tk\t0");
        sendKey(@"\033", 53);
        char out[256];
        uint64_t n = mm_dialog(0,"Filter",6,"kick",4,out,sizeof(out));
        assert([string(out,n) isEqual:@"kick"]);
        sendKey(@"\r", 36);
        n = mm_dialog(4,"Confirm",7,"Test",4,out,sizeof(out));
        assert([string(out,n) isEqual:@"yes"]);
        sendKey(@"\033", 53);
        assert(!mm_dialog(7,"Save?",5,"Test",4,out,sizeof(out)));
        assert(window.contentView.subviews.count == 0);
        pickerLocation();
        mm_quit();
        puts("Inline entry, validation, keyboard focus and picker location passed");
    }
}
