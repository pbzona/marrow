// Included by window.m. Only the active value uses a field editor. AppKit
// handles selection, paste and keyboard layout while the audio loop keeps running.
#import "overlay.h"

@interface MMNumberField : NSTextField <NSTextFieldDelegate>
@end
static MMNumberField *numberField;

void mm_end_number(void) {
    @autoreleasepool {
        if (!numberField) return;
        MMNumberField *old = numberField;
        numberField = nil;
        old.delegate = nil;
        [old abortEditing];
        [old removeFromSuperview];
        [window makeFirstResponder:nil];
    }
}

@implementation MMNumberField
- (BOOL)control:(NSControl *)control textView:(NSTextView *)view doCommandBySelector:(SEL)selector {
    if (selector == @selector(cancelOperation:)) {
        [events addObject:@"key\tescape\t0"];
        return YES;
    }
    if (selector == @selector(insertNewline:) || selector == @selector(insertTab:) || selector == @selector(insertBacktab:)) {
        NSString *text = [view.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [events addObject:[@"number\t" stringByAppendingString:(text.length <= 64 ? text : @"")]];
        return YES;
    }
    return NO;
}
- (void)controlTextDidChange:(NSNotification *)note {
    self.layer.borderColor = MMColor(0xff6471).CGColor;
}
@end

void mm_number(double x, double y, double width, double height, const char *bytes, size_t length) {
    @autoreleasepool {
        mm_end_number();
        width = MAX(88, width);
        x = MIN(x, window.contentView.bounds.size.width - width - 4);
        numberField = [[MMNumberField alloc] initWithFrame:NSMakeRect(x, y, width, MAX(24,height))];
        MMStyleField(numberField);
        MMStyle(numberField, 0x110e12, 5);
        numberField.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightMedium];
        numberField.alignment = NSTextAlignmentCenter;
        numberField.layer.borderColor = MMColor(0xff6471).CGColor;
        numberField.layer.borderWidth = 1;
        numberField.stringValue = string(bytes,length);
        numberField.delegate = numberField;
        [window.contentView addSubview:numberField];
        [numberField selectText:nil];
    }
}

void mm_invalid_number(void) {
    @autoreleasepool {
        numberField.layer.borderColor = MMColor(0xffba70).CGColor;
        [numberField selectText:nil];
    }
}

// A click elsewhere cancels without activating a control behind the field.
static BOOL MMNumberEvent(NSEvent *e) {
    if (!numberField || e.window != window) return NO;
    if (e.type == NSEventTypeLeftMouseDown || e.type == NSEventTypeRightMouseDown) {
        NSPoint point = [window.contentView convertPoint:e.locationInWindow fromView:nil];
        if (!NSPointInRect(point, numberField.frame)) {
            [events addObject:@"key\tescape\t0"];
            return YES;
        }
    }
    // Key-up must still reach key() for kit pads held before editing began.
    if (e.type == NSEventTypeKeyDown) {
        [NSApp sendEvent:e];
        return YES;
    }
    return NO;
}
