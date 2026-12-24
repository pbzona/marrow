// Main-thread AppKit adapter. Blood owns the event loop and all editor state.
#import <AppKit/AppKit.h>

static NSWindow *window;
static NSMutableArray<NSString *> *events;
static NSBitmapImageRep *frame;
static NSGraphicsContext *drawing;

static NSString *string(const char *bytes, size_t n) {
    return n ? [[NSString alloc] initWithBytes:bytes length:n encoding:NSUTF8StringEncoding] : @"";
}

// Slices are not C strings. Never return a partial path, event, or UTF-8 sequence.
static uint64_t output(NSString *s, char *out, size_t cap) {
    NSData *bytes = [s dataUsingEncoding:NSUTF8StringEncoding];
    if (!out || !bytes.length || bytes.length > cap) return 0;
    [bytes getBytes:out length:bytes.length];
    return bytes.length;
}

static int mods(NSEventModifierFlags flags) {
    return (flags & NSEventModifierFlagShift ? 1 : 0) |
           (flags & NSEventModifierFlagCommand ? 2 : 0) |
           (flags & NSEventModifierFlagOption ? 4 : 0);
}

static void pointer(NSString *type, NSPoint location, NSEventModifierFlags flags, NSString *suffix) {
    NSPoint p = [window.contentView convertPoint:location fromView:nil];
    [events addObject:[NSString stringWithFormat:@"%@\t%ld\t%ld\t%d%@", type,
                      (long)MAX(0, p.x), (long)MAX(0, p.y), mods(flags), suffix]];
}

static void key(NSEvent *event) {
    NSString *name = event.charactersIgnoringModifiers.lowercaseString;
    if (!name.length) return;
    switch ([name characterAtIndex:0]) {
        case ' ': name = @"space"; break;
        case NSBackspaceCharacter: case NSDeleteCharacter: case NSDeleteFunctionKey: name = @"delete"; break;
        case NSCarriageReturnCharacter: case NSEnterCharacter: name = @"return"; break;
        case 27: name = @"escape"; break;
        case NSUpArrowFunctionKey: name = @"up"; break;
        case NSDownArrowFunctionKey: name = @"down"; break;
        case NSHomeFunctionKey: name = @"home"; break;
        case NSEndFunctionKey: name = @"end"; break;
        case NSLeftArrowFunctionKey: name = @"left"; break;
        case NSRightArrowFunctionKey: name = @"right"; break;
        case NSTabCharacter: case NSBackTabCharacter: name = @"tab"; break;
    }
    if (event.type == NSEventTypeKeyUp) {
        [events addObject:[NSString stringWithFormat:@"release\t%@\t0", name]];
        return;
    }
    int mask = mods(event.modifierFlags);
    if (mask == 2 && ([name isEqual:@"q"] || [name isEqual:@"w"])) [events addObject:@"close"];
    else [events addObject:[NSString stringWithFormat:@"%@\t%@\t%d", event.isARepeat ? @"repeat" : @"key", name, mask]];
}

@interface MMCanvas : NSView <NSWindowDelegate, NSApplicationDelegate, NSDraggingDestination>
@end

@implementation MMCanvas
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)drawRect:(NSRect)dirty {
    [frame drawInRect:self.bounds fromRect:NSZeroRect operation:NSCompositingOperationCopy
             fraction:1 respectFlipped:YES hints:nil];
}
- (void)mouseDown:(NSEvent *)e { pointer(e.clickCount == 2 ? @"double" : @"down", e.locationInWindow, e.modifierFlags, @""); }
- (void)rightMouseDown:(NSEvent *)e { pointer(@"right", e.locationInWindow, e.modifierFlags, @""); }
- (void)applicationDidResignActive:(NSNotification *)note { [events addObject:@"blur"]; }
- (void)mouseDragged:(NSEvent *)e { pointer(@"drag", e.locationInWindow, e.modifierFlags, @""); }
- (void)mouseUp:(NSEvent *)e { pointer(@"up", e.locationInWindow, e.modifierFlags, @""); }
- (void)magnifyWithEvent:(NSEvent *)e {
    pointer(@"pinch", e.locationInWindow, e.modifierFlags,
            [NSString stringWithFormat:@"\t%.8f", e.magnification]);
}
- (void)scrollWheel:(NSEvent *)e {
    double scale = e.hasPreciseScrollingDeltas ? 1 : 10;
    NSString *delta = [NSString stringWithFormat:@"\t%ld\t%ld", lround(e.scrollingDeltaX * scale),
                       lround(e.scrollingDeltaY * scale)];
    pointer(@"scroll", e.locationInWindow, e.modifierFlags, delta);
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return sender.draggingSourceOperationMask & NSDragOperationCopy;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSArray *urls = [sender.draggingPasteboard readObjectsForClasses:@[NSURL.class]
                      options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    for (NSURL *url in urls) {
        pointer(@"drop", sender.draggingLocation, NSEvent.modifierFlags, [@"\t" stringByAppendingString:url.path]);
    }
    return urls.count > 0;
}
- (void)windowDidResize:(NSNotification *)note {
    if (![events.lastObject isEqual:@"resize"]) [events addObject:@"resize"];
}
- (void)windowDidChangeBackingProperties:(NSNotification *)note { [self windowDidResize:note]; }
- (BOOL)windowShouldClose:(NSWindow *)sender {
    [events addObject:@"close"];
    return NO;
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    [events addObject:@"close"];
    return NSTerminateCancel;
}
@end

void mm_window(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        // The field editor in modal panels needs a native Edit menu for shortcuts.
        NSMenu *bar = [NSMenu new];
        NSMenu *app = [[NSMenu alloc] initWithTitle:@"Marrow"];
        [app addItemWithTitle:@"Quit Marrow" action:@selector(terminate:) keyEquivalent:@"q"];
        [bar addItemWithTitle:@"Marrow" action:nil keyEquivalent:@""].submenu = app;
        NSMenu *edit = [[NSMenu alloc] initWithTitle:@"Edit"];
        [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
        [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
        [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
        [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
        [bar addItemWithTitle:@"Edit" action:nil keyEquivalent:@""].submenu = edit;
        NSApp.mainMenu = bar;
        [NSApp finishLaunching];

        events = [NSMutableArray new];
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                  NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable;
        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1360, 820)
                                            styleMask:style backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.title = @"Marrow";
        window.contentMinSize = NSMakeSize(1100, 680);
        [window center];
        [window setFrameAutosaveName:@"MarrowEditor"];
        MMCanvas *canvas = [[MMCanvas alloc] initWithFrame:window.contentView.bounds];
        [canvas registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
        window.contentView = canvas;
        window.delegate = canvas;
        NSApp.delegate = canvas;
        [window makeKeyAndOrderFront:nil];
        [NSApp activate];
    }
}

uint64_t mm_event(char *out, size_t cap) {
    @autoreleasepool {
        if (!events.count) {
            NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.001]
                                              inMode:NSDefaultRunLoopMode dequeue:YES];
            // Peek at the queue head, not a drag-only mask: never skip a key or mouse-up.
            while (e.type == NSEventTypeLeftMouseDragged && e.window == window) {
                NSEvent *next = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil
                                                      inMode:NSDefaultRunLoopMode dequeue:NO];
                if (next.type != NSEventTypeLeftMouseDragged || next.window != window ||
                    next.modifierFlags != e.modifierFlags) break;
                NSEvent *taken = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil
                                                       inMode:NSDefaultRunLoopMode dequeue:YES];
                if (!taken) break;
                // Peek and dequeue can return distinct wrappers for the same event.
                if (taken.type != NSEventTypeLeftMouseDragged || taken.window != window ||
                    taken.modifierFlags != e.modifierFlags) [NSApp sendEvent:e];
                e = taken;
            }
            if ((e.type == NSEventTypeKeyDown || e.type == NSEventTypeKeyUp) && e.window == window) key(e);
            else if (e) [NSApp sendEvent:e];
            [NSApp updateWindows];
        }
        if (!events.count) return 0;
        uint64_t length = output(events.firstObject, out, cap);
        [events removeObjectAtIndex:0];
        return length;
    }
}

uint64_t mm_width(void) { return window.contentView.bounds.size.width; }
uint64_t mm_height(void) { return window.contentView.bounds.size.height; }

void mm_begin(void) {
    @autoreleasepool {
        NSSize size = window.contentView.bounds.size;
        CGFloat scale = window.backingScaleFactor;
        NSInteger w = ceil(size.width * scale), h = ceil(size.height * scale);
        if (frame.pixelsWide != w || frame.pixelsHigh != h) {
            frame = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:h
                        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                        colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:32];
        }
        // AppKit scales points to bitmap pixels via frame.size; only flip the Y axis.
        frame.size = size;
        NSGraphicsContext *bitmap = [NSGraphicsContext graphicsContextWithBitmapImageRep:frame];
        CGContextRef ctx = bitmap.CGContext;
        CGContextTranslateCTM(ctx, 0, size.height);
        CGContextScaleCTM(ctx, 1, -1);
        CGContextClearRect(ctx, (CGRect){CGPointZero, size});
        drawing = [NSGraphicsContext graphicsContextWithCGContext:ctx flipped:YES];
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext = drawing;
    }
}

void mm_end(void) {
    @autoreleasepool {
        [NSGraphicsContext restoreGraphicsState];
        drawing = nil;
        [window.contentView display];
    }
}

static NSColor *color(uint64_t rgb) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0
                                blue:(rgb & 255) / 255.0 alpha:1];
}

void mm_rect(double x, double y, double w, double h, uint64_t rgb, double radius) {
    if (w <= 0 || h <= 0) return;
    @autoreleasepool {
        NSRect rect = NSMakeRect(x, y, w, h);
        [color(rgb) setFill];
        if (radius > 0) [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius] fill];
        else NSRectFill(rect);
    }
}

// count is the Blood slice length in floats, not the number of columns.
void mm_wave(double x, double y, double h, uint64_t rgb, const float *ranges, size_t count) {
    if (h <= 0 || count < 2) return;
    @autoreleasepool {
        CGContextRef ctx = drawing.CGContext;
        [color(rgb) setFill];
        // Align edges to backing pixels to avoid blending every column boundary.
        double scale = window.backingScaleFactor;
        x = round(x * scale) / scale;
        double center = (y + h * 0.5) * scale, amplitude = h * 0.5 * scale;
        double last = round((y + fmax(0, h - 1)) * scale);
        enum { batch = 256 };
        CGRect columns[batch];
        for (size_t i = 0; i < count / 2;) {
            size_t n = MIN(batch, count / 2 - i);
            for (size_t j = 0; j < n; j++, i++) {
                double low = ranges[2 * i], high = ranges[2 * i + 1];
                double top = fmin(last, round(center - high * amplitude));
                double bottom = round(center - low * amplitude);
                columns[j] = CGRectMake(x + i, top / scale, 1, fmax(1, (bottom - top) / scale));
            }
            CGContextFillRects(ctx, columns, n);
        }
    }
}

void mm_text(double x, double y, double width, double size, uint64_t rgb, const char *s, size_t n) {
    if (!n || width <= 0 || size <= 0) return;
    @autoreleasepool {
        NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
        style.lineBreakMode = NSLineBreakByTruncatingTail;
        [string(s, n) drawInRect:NSMakeRect(x, y, width, ceil(size * 1.5))
                  withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:size],
                                   NSForegroundColorAttributeName: color(rgb), NSParagraphStyleAttributeName: style}];
    }
}

uint64_t mm_dialog(uint64_t kind, const char *title, size_t n, const char *initial, size_t m,
                   char *out, size_t cap) {
    @autoreleasepool {
        NSString *message = string(title, n), *value = string(initial, m);
        if (kind == 5) {
            NSAlert *panel = [NSAlert new];
            panel.messageText = @"Import YouTube audio";
            panel.informativeText = @"Only import public recordings you have permission to download. One video, up to 20 minutes. Saved in Music/Marrow/YouTube.";
            NSView *options = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 405, 71)];
            NSTextField *url = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 43, 405, 26)];
            url.placeholderString = @"Paste a YouTube link or video ID";
            url.stringValue = value;
            [options addSubview:url];
            NSPopUpButton *format = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 3, 405, 28) pullsDown:NO];
            [format addItemsWithTitles:@[@"WAV — best audio, uncompressed", @"FLAC — best audio, lossless encoding",
                                          @"M4A — prefer original AAC", @"MP3 — 320 kbps", @"MP3 — 192 kbps"]];
            NSInteger last = [NSUserDefaults.standardUserDefaults integerForKey:@"MarrowDownloadPreset"];
            if (last >= 0 && last < format.numberOfItems) [format selectItemAtIndex:last];
            [options addSubview:format];
            panel.accessoryView = options;
            panel.window.initialFirstResponder = url;
            [panel addButtonWithTitle:@"Download & Import"];
            [panel addButtonWithTitle:@"Cancel"];
            if ([panel runModal] != NSAlertFirstButtonReturn) return 0;
            [NSUserDefaults.standardUserDefaults setInteger:format.indexOfSelectedItem forKey:@"MarrowDownloadPreset"];
            return output([NSString stringWithFormat:@"%ld\t%@",(long)format.indexOfSelectedItem,url.stringValue],out,cap);
        }
        if (kind == 7) {
            NSAlert *alert = [NSAlert new];
            alert.messageText = message;
            alert.informativeText = value;
            [alert addButtonWithTitle:@"Save Kit…"];
            [alert addButtonWithTitle:@"Cancel"].keyEquivalent = @"\033";
            [alert addButtonWithTitle:@"Don’t Save"];
            NSModalResponse choice = [alert runModal];
            if (choice == NSAlertFirstButtonReturn) return output(@"save", out, cap);
            if (choice == NSAlertThirdButtonReturn) return output(@"skip", out, cap);
            return 0;
        }
        if (kind == 0 || kind == 4) {
            NSAlert *alert = [NSAlert new];
            alert.messageText = message;
            [alert addButtonWithTitle:kind == 0 ? @"OK" : @"Yes"];
            [alert addButtonWithTitle:@"Cancel"];
            NSTextField *field = nil;
            if (kind == 0) {
                field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 360, 24)];
                field.stringValue = value;
                alert.accessoryView = field;
                alert.window.initialFirstResponder = field;
            } else alert.informativeText = value;
            if ([alert runModal] != NSAlertFirstButtonReturn) return 0;
            return output(field ? field.stringValue : @"yes", out, cap);
        }
        if (kind == 3) {
            NSSavePanel *panel = NSSavePanel.savePanel;
            panel.title = message;
            panel.nameFieldStringValue = value.lastPathComponent;
            if (value.isAbsolutePath) panel.directoryURL = [NSURL fileURLWithPath:value.stringByDeletingLastPathComponent];
            if ([panel runModal] != NSModalResponseOK) return 0;
            return output(panel.URL.path, out, cap);
        }
        if (kind != 1 && kind != 2 && kind != 6) return 0;
        NSOpenPanel *panel = NSOpenPanel.openPanel;
        panel.title = message;
        panel.canChooseDirectories = kind == 1 || kind == 6;
        panel.canChooseFiles = kind != 6;
        panel.canCreateDirectories = kind == 6;
        panel.allowsMultipleSelection = kind == 1;
        if (value.isAbsolutePath) panel.directoryURL = [NSURL fileURLWithPath:value];
        if ([panel runModal] != NSModalResponseOK) return 0;
        NSMutableArray *paths = [NSMutableArray new];
        for (NSURL *url in panel.URLs) [paths addObject:url.path];
        return output([paths componentsJoinedByString:@"\n"], out, cap);
    }
}

void mm_pref(uint64_t value) {
    @autoreleasepool { [NSUserDefaults.standardUserDefaults setObject:@(value) forKey:@"MarrowPreference"]; }
}

uint64_t mm_getpref(void) {
    @autoreleasepool { return [[NSUserDefaults.standardUserDefaults objectForKey:@"MarrowPreference"] unsignedLongLongValue]; }
}

void mm_quit(void) {
    @autoreleasepool {
        NSApp.delegate = nil;
        window.delegate = nil;
        [window saveFrameUsingName:@"MarrowEditor"];
        [window close];
        window = nil;
        events = nil;
        frame = nil;
    }
}
