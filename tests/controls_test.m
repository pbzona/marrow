// Native keyboard routing without synthetic system-wide input or user files.
#import "../platform/window.m"
#include <assert.h>

static void postKey(NSEventType type, NSString *text, unsigned short code) {
    NSEvent *event = [NSEvent keyEventWithType:type location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil characters:text
        charactersIgnoringModifiers:text isARepeat:NO keyCode:code];
    [NSApp postEvent:event atStart:YES];
}

static void sendKey(NSString *text, unsigned short code) {
    postKey(NSEventTypeKeyDown, text, code);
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

static void onModal(void (^action)(void)) {
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.02 repeats:NO block:^(NSTimer *t) { action(); }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSModalPanelRunLoopMode];
}

static void pickerPendingPath(void) {
    NSString *suite = NSUUID.UUID.UUIDString;
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:suite];
    NSString *sub = [root stringByAppendingPathComponent:@"Samples"];
    NSString *typed = [sub stringByAppendingPathComponent:@"Kick.wav"];
    NSString *selected = [root stringByAppendingPathComponent:@"Snare.wav"];
    NSFileManager *fm = NSFileManager.defaultManager;
    assert([fm createDirectoryAtPath:sub withIntermediateDirectories:YES attributes:nil error:nil]);
    assert([fm createFileAtPath:typed contents:nil attributes:nil]);
    assert([fm createFileAtPath:selected contents:nil attributes:nil]);
    for (int kind = 1; kind <= 2; kind++) {
        MMFilePicker *picker = [MMFilePicker new];
        onModal(^{
            NSTextField *path = [picker valueForKey:@"location"];
            path.stringValue = typed;
            NSTableView *table = [picker valueForKey:@"table"];
            [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
            assert([path.stringValue isEqual:root]);
            [[picker valueForKey:@"accept"] performClick:nil];
        });
        assert([[picker run:window kind:kind title:@"Pick" value:root defaults:prefs] isEqual:selected]);
    }
    MMFilePicker *picker = [MMFilePicker new];
    onModal(^{
        NSTextField *path = [picker valueForKey:@"location"];
        path.stringValue = @"Missing";
        [picker newFolder:nil];
        onModal(^{
            assert(path.window && [[picker valueForKey:@"directory"] isEqual:root]);
            path.stringValue = @"Samples";
            [picker newFolder:nil];
            onModal(^{
                sendKey(@"\r", 36);
                onModal(^{ [picker submit:nil]; });
            });
        });
    });
    NSString *created = [sub stringByAppendingPathComponent:@"Untitled folder"];
    assert([[picker run:window kind:6 title:@"Choose" value:root defaults:prefs] isEqual:created]);
    assert([fm fileExistsAtPath:created]);
    assert(![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"Untitled folder"]]);
    [prefs removePersistentDomainForName:suite];
    assert([fm removeItemAtPath:root error:nil]);
}

static void kitSaveAs(void) {
    NSString *suite = NSUUID.UUID.UUIDString;
    NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:suite];
    NSString *sub = [root stringByAppendingPathComponent:@"Kits"];
    NSString *name = @"Drums.marrow.kit.json";
    NSString *second = @"Drums 2.marrow.kit.json";
    NSString *existing = [root stringByAppendingPathComponent:name];
    NSFileManager *fm = NSFileManager.defaultManager;
    assert([fm createDirectoryAtPath:sub withIntermediateDirectories:YES attributes:nil error:nil]);
    assert([fm createFileAtPath:existing contents:nil attributes:nil]);
    assert([fm createFileAtPath:[sub stringByAppendingPathComponent:name] contents:nil attributes:nil]);
    assert([fm createFileAtPath:[sub stringByAppendingPathComponent:second] contents:nil attributes:nil]);
    [prefs setObject:root forKey:MMLastDirectory];

    MMFilePicker *picker = [MMFilePicker new];
    onModal(^{
        NSTextField *field = [picker valueForKey:@"filename"];
        assert([field.stringValue isEqual:second]);
        assert([picker browse:sub]);
        assert([field.stringValue isEqual:@"Drums 3.marrow.kit.json"]);
        [picker goBack:nil];
        assert([field.stringValue isEqual:second]);
        [picker submit:nil];
    });
    assert([[picker run:window kind:8 title:@"Save As" value:name defaults:prefs] isEqual:[root stringByAppendingPathComponent:second]]);

    MMFilePicker *replace = [MMFilePicker new];
    __block BOOL clickedReplace = NO;
    onModal(^{
        NSTextField *field = [replace valueForKey:@"filename"];
        field.stringValue = @"Custom.marrow.kit.json";
        assert([replace browse:sub] && [field.stringValue isEqual:@"Custom.marrow.kit.json"]);
        [replace goBack:nil];
        NSTableView *table = [replace valueForKey:@"table"];
        [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
        assert([field.stringValue isEqual:name]);
        [replace submit:nil];
        onModal(^{
            sendKey(@"\r", 36);
            onModal(^{
                // If Return dismissed the confirmation, request it again.
                if (field.window) [replace submit:nil];
                onModal(^{
                    NSView *prompt = window.contentView.subviews.lastObject.subviews.lastObject;
                    NSButton *button = (NSButton *)[prompt viewWithTag:MMSecondary];
                    assert([button.title isEqual:@"Replace"] && !button.keyEquivalent.length);
                    clickedReplace = YES;
                    [button performClick:nil];
                });
            });
        });
    });
    assert([[replace run:window kind:8 title:@"Save As" value:name defaults:prefs] isEqual:existing]);
    assert(clickedReplace);
    MMFilePicker *normal = [MMFilePicker new];
    sendKey(@"\033", 53);
    assert(![normal run:window kind:3 title:@"Save" value:name defaults:prefs]);
    assert([[[normal valueForKey:@"filename"] stringValue] isEqual:name]);
    [prefs removePersistentDomainForName:suite];
    assert([fm removeItemAtPath:root error:nil]);
}

int main(void) {
    @autoreleasepool {
        mm_window();
        [events removeAllObjects];
        expectResponse(@"z", 6, @"key\tz\t0");
        mm_number(566, 11, 90, 25, "120", 3);
        assert(numberField.currentEditor && numberField.currentEditor.selectedRange.length == 3);
        inlineInput(@"9", 25);
        postKey(NSEventTypeKeyUp, @"z", 6);
        char release[64];
        uint64_t released = mm_event(release, sizeof(release));
        assert([string(release, released) isEqual:@"release\tz\t0"]);
        assert(numberField.currentEditor && [numberField.currentEditor.string isEqual:@"9"]);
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
        sendKey(@"\033", 53);
        assert(mm_dialog(9,"Search",6,"kick",4,out,sizeof(out)) == UINT64_MAX);
        sendKey(@"\r", 36);
        assert(mm_dialog(9,"Search",6,"",0,out,sizeof(out)) == 0);
        sendKey(@"\r", 36);
        n = mm_dialog(4,"Confirm",7,"Test",4,out,sizeof(out));
        assert([string(out,n) isEqual:@"yes"]);
        sendKey(@"\033", 53);
        assert(!mm_dialog(7,"Save?",5,"Test",4,out,sizeof(out)));
        assert(window.contentView.subviews.count == 0);
        pickerLocation();
        pickerPendingPath();
        kitSaveAs();
        mm_quit();
        puts("Inline entry, validation, keyboard focus, picker location and kit Save As passed");
    }
}
