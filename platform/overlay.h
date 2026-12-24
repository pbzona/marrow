#pragma once
#import <AppKit/AppKit.h>
#import <QuartzCore/CALayer.h>

// Overlay coordinates are in points from the top left, like the editor canvas.
static inline NSColor *MMColor(uint64_t rgb) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0
                                blue:(rgb & 255) / 255.0 alpha:1];
}

static inline void MMStyle(NSView *v, uint64_t rgb, CGFloat radius) {
    v.wantsLayer = YES;
    v.layer.backgroundColor = MMColor(rgb).CGColor;
    v.layer.cornerRadius = radius;
}

static inline NSTextField *MMLabel(NSRect frame, NSString *text, CGFloat size, uint64_t rgb) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = frame;
    label.font = [NSFont systemFontOfSize:size];
    label.textColor = MMColor(rgb);
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

static inline void MMStyleField(NSTextField *field) {
    field.bezeled = NO;
    field.bordered = NO;
    field.drawsBackground = NO;
    MMStyle(field, 0x110e12, 4);
    field.focusRingType = NSFocusRingTypeNone;
    field.usesSingleLineMode = YES;
    field.font = [NSFont systemFontOfSize:15];
    field.textColor = MMColor(0xfff6f4);
}

NSView *MMCard(CGFloat width, CGFloat height);
NSButton *MMButton(NSRect frame, NSString *title, BOOL primary, id target, SEL action);
NSModalResponse MMRunOverlay(NSWindow *host, NSView *card, NSView *focus);
enum { MMPrimary = 1000, MMSecondary, MMThird };
// Primary (Return), secondary, optional third. Escape always chooses Cancel.
NSModalResponse MMPrompt(NSWindow *host, NSString *title, NSString *detail, NSTextField *field,
                         NSPopUpButton *menu, NSString *primary, NSString *secondary, NSString *third);

// The discovery test compiles search.m alone, without the editor window.
#if defined(MM_OVERLAY_IMPLEMENTATION) || defined(MM_DISCOVERY_TEST)
@interface MMOverlayView : NSView
@end

@implementation MMOverlayView
- (BOOL)isFlipped { return YES; }
- (void)mouseDown:(NSEvent *)e {}
- (void)mouseDragged:(NSEvent *)e {}
- (void)mouseUp:(NSEvent *)e {}
- (void)rightMouseDown:(NSEvent *)e {}
- (void)scrollWheel:(NSEvent *)e {}
- (void)magnifyWithEvent:(NSEvent *)e {}
- (void)choose:(NSControl *)sender { [NSApp stopModalWithCode:sender.tag]; }
@end

NSView *MMCard(CGFloat width, CGFloat height) {
    NSView *card = [[MMOverlayView alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
    MMStyle(card, 0x201a20, 14);
    card.layer.borderWidth = 1;
    card.layer.borderColor = MMColor(0x57404b).CGColor;
    return card;
}

@interface MMOverlayButton : NSButton
@property(nonatomic) BOOL primary;
@end

@implementation MMOverlayButton
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    // A destructive confirmation can have Cancel as its Return default too.
    if (self.enabled && [self.title isEqual:@"Cancel"] && [event.charactersIgnoringModifiers isEqual:@"\033"]) {
        [self performClick:nil];
        return YES;
    }
    return [super performKeyEquivalent:event];
}
- (void)drawRect:(NSRect)dirty {
    BOOL down = self.highlighted;
    [MMColor(self.primary ? (down ? 0x901225 : 0xb4102b) : (down ? 0x503a43 : 0x342c33)) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:6 yRadius:6] fill];
    NSDictionary *attrs = @{NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium],
                            NSForegroundColorAttributeName:MMColor(self.enabled ? 0xfff6f4 : 0xbaaeb6)};
    NSSize size = [self.title sizeWithAttributes:attrs];
    [self.title drawAtPoint:NSMakePoint(round(NSMidX(self.bounds)-size.width/2),
                                       round(NSMidY(self.bounds)-size.height/2)) withAttributes:attrs];
}
@end

NSButton *MMButton(NSRect frame, NSString *title, BOOL primary, id target, SEL action) {
    MMOverlayButton *button = [[MMOverlayButton alloc] initWithFrame:frame];
    button.bordered = NO;
    button.primary = primary;
    button.title = title;
    button.target = target;
    button.action = action;
    return button;
}

NSModalResponse MMRunOverlay(NSWindow *host, NSView *card, NSView *focus) {
    // Standalone credential management also works before the editor opens.
    BOOL standalone = !host;
    if (standalone) {
        host = [[NSWindow alloc] initWithContentRect:NSInsetRect(card.bounds, -24, -24)
                                          styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        host.releasedWhenClosed = NO;
        host.title = @"Marrow";
        [host center];
    }
    NSView *root = host.contentView;
    NSView *shade = [[MMOverlayView alloc] initWithFrame:root.bounds];
    shade.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    shade.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    shade.wantsLayer = YES;
    shade.layer.backgroundColor = [MMColor(0x080508) colorWithAlphaComponent:0.74].CGColor;
    card.autoresizingMask = NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin | NSViewMaxYMargin;
    card.frameOrigin = NSMakePoint(round(NSMidX(shade.bounds)-NSWidth(card.frame)/2),
                                   round(NSMidY(shade.bounds)-NSHeight(card.frame)/2));
    [shade addSubview:card];
    [root addSubview:shade];
    NSView *initial = host.initialFirstResponder;
    NSResponder *previous = host.firstResponder;
    host.initialFirstResponder = focus;
    [host makeFirstResponder:focus];
    if ([focus isKindOfClass:NSTextField.class]) [(NSTextField *)focus selectText:nil];
    [host displayIfNeeded];
    NSModalResponse result = [NSApp runModalForWindow:host];
    [host makeFirstResponder:nil];
    host.initialFirstResponder = initial;
    [shade removeFromSuperview];
    [host makeFirstResponder:previous];
    if (standalone) [host close];
    return result;
}

NSModalResponse MMPrompt(NSWindow *host, NSString *title, NSString *detail, NSTextField *field,
                         NSPopUpButton *menu, NSString *primary, NSString *secondary, NSString *third) {
    const CGFloat width = 520, inset = 26, inner = width - 2*inset;
    NSTextField *heading = [NSTextField wrappingLabelWithString:title];
    heading.font = [NSFont systemFontOfSize:20 weight:NSFontWeightSemibold];
    heading.textColor = MMColor(0xfff6f4);
    NSTextField *body = [NSTextField wrappingLabelWithString:detail ?: @""];
    body.font = [NSFont systemFontOfSize:14];
    body.textColor = MMColor(0xbaaeb6);
    CGFloat y = 46;
    for (NSTextField *label in @[heading, body]) {
        if (!label.stringValue.length) continue;
        label.maximumNumberOfLines = label == heading ? 3 : 6;
        NSSize size = [label.cell cellSizeForBounds:NSMakeRect(0, 0, inner, CGFLOAT_MAX)];
        label.frame = NSMakeRect(inset, y, inner, ceil(size.height));
        y = NSMaxY(label.frame) + 9;
    }
    y += 9;
    CGFloat fieldY = y;
    if (field) y += 42;
    if (menu) y += 42;
    y += 17;
    NSView *card = MMCard(width, y + 58);
    NSView *mark = [[NSView alloc] initWithFrame:NSMakeRect(inset, 23, 19, 4)];
    MMStyle(mark, 0xed354b, 2);
    [card addSubview:mark];
    NSTextField *brand = MMLabel(NSMakeRect(inset+27, 18, 120, 16), @"MARROW", 11, 0xff6471);
    brand.font = [NSFont systemFontOfSize:11 weight:NSFontWeightBold];
    [card addSubview:brand];
    [card addSubview:heading];
    if (detail.length) [card addSubview:body];
    if (field) {
        NSView *well = [[NSView alloc] initWithFrame:NSMakeRect(inset, fieldY, inner, 42)];
        MMStyle(well, 0x110e12, 7);
        well.layer.borderWidth = 1;
        well.layer.borderColor = MMColor(0xd04a5c).CGColor;
        [card addSubview:well];
        MMStyleField(field);
        field.frame = NSMakeRect(inset+11, fieldY+11, inner-22, 21);
        field.target = card;
        field.action = @selector(choose:);
        field.tag = MMPrimary;
        [card addSubview:field];
    }
    if (menu) {
        menu.frame = NSMakeRect(inset-2, y-45, inner+4, 29);
        [card addSubview:menu];
    }
    CGFloat right = width-inset;
    NSArray *titles = @[primary, secondary, third ?: @""];
    for (NSInteger i = 0; i < 3; i++) {
        NSString *name = titles[i];
        if (!name.length) continue;
        CGFloat w = MAX(90, ceil([name sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium]}].width)+34);
        NSButton *b = MMButton(NSMakeRect(i == 2 ? inset : right-w, y, w, 34), name, !i, card, @selector(choose:));
        b.tag = MMPrimary + i;
        if ([name isEqual:@"Cancel"]) b.keyEquivalent = @"\033";
        else if (!i) b.keyEquivalent = @"\r";
        [card addSubview:b];
        right -= w+9;
    }
    return MMRunOverlay(host, card, field);
}
#endif
