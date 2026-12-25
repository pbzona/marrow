// Included by window.m. Keep actual paths separate from labels and field editors.
#import "overlay.h"

static BOOL MMValidPath(NSString *path) {
    // Import uses one path per line; never silently split a selected filename.
    return path.length && [path rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location == NSNotFound &&
           [path rangeOfString:@"\0"].location == NSNotFound;
}

static BOOL MMValidName(NSString *name) {
    return MMValidPath(name) && ![name containsString:@"/"] && ![name isEqual:@"."] && ![name isEqual:@".."];
}

// Keep the whole kit extension after the copy number, including for dotted kit names.
static NSString *MMFreshKitName(NSString *directory, NSString *name) {
    if (!MMValidName(name)) return name;
    NSString *suffix = @".marrow.kit.json";
    NSString *base = [name hasSuffix:suffix] ? [name substringToIndex:name.length - suffix.length] : name.stringByDeletingPathExtension;
    suffix = [name substringFromIndex:base.length];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *candidate = name;
    for (NSUInteger n = 2; ; n++) {
        NSString *path = [directory stringByAppendingPathComponent:candidate];
        if (![fm fileExistsAtPath:path] && ![fm destinationOfSymbolicLinkAtPath:path error:nil]) return candidate;
        candidate = [NSString stringWithFormat:@"%@ %lu%@", base, (unsigned long)n, suffix];
    }
}

static NSString *const MMLastDirectory = @"MarrowLastDirectory";

enum { MMCreateFolder = 101, MMConfirmOverwrite };

@interface MMFilePicker : NSObject <NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate> {
    uint64_t kind;
    NSString *directory, *result;
    NSString *kitName, *suggestion;
    NSView *card;
    NSArray<NSString *> *places;
    NSMutableArray<NSString *> *history;
    NSArray<NSURL *> *items;
    NSTableView *table;
    NSTextField *location, *filename, *status;
    NSButton *back, *up, *accept;
}
@end

@implementation MMFilePicker
- (NSInteger)numberOfRowsInTableView:(NSTableView *)sender { return items.count; }

- (BOOL)tableView:(NSTableView *)sender shouldSelectRow:(NSInteger)row {
    return kind != 6 || items[row].hasDirectoryPath;
}

- (NSString *)tableView:(NSTableView *)sender typeSelectStringForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return items[row].lastPathComponent;
}

// URL enumeration can resolve aliases such as /var → /private/var. Preserve
// the location the user entered when navigating or returning a selection.
- (NSString *)pathAt:(NSInteger)row {
    return [directory stringByAppendingPathComponent:items[row].lastPathComponent];
}

- (BOOL)browse:(NSString *)path {
    if (!MMValidPath(path) || !path.isAbsolutePath) {
        status.stringValue = @"Enter a valid folder path.";
        return NO;
    }
    NSError *error = nil;
    NSArray<NSURL *> *urls = [NSFileManager.defaultManager contentsOfDirectoryAtURL:[NSURL fileURLWithPath:path isDirectory:YES]
        includingPropertiesForKeys:@[NSURLIsDirectoryKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:&error];
    if (!urls) {
        status.stringValue = error.localizedDescription ?: @"Cannot open this folder.";
        return NO;
    }
    if (directory && ![directory isEqual:path]) [history addObject:directory];
    directory = path;
    // Recompute from the original on navigation, but don't undo an explicit name.
    if (kitName && (!suggestion || [filename.stringValue isEqual:suggestion])) {
        suggestion = MMFreshKitName(directory, kitName);
        filename.stringValue = suggestion;
    }
    location.stringValue = directory;
    back.enabled = history.count > 0;
    up.enabled = ![directory isEqual:@"/"];
    items = [urls sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        if (a.hasDirectoryPath != b.hasDirectoryPath) return a.hasDirectoryPath ? NSOrderedAscending : NSOrderedDescending;
        return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
    }];
    [table deselectAll:nil];
    [table reloadData];
    if (items.count) [table scrollRowToVisible:0];
    [table.window makeFirstResponder:table];
    [self updateSelection];
    return YES;
}

- (void)goBack:(id)sender {
    NSString *previous = history.lastObject;
    if (previous && [self browse:previous]) {
        // Discard both the visited entry and the location just added by browse:.
        [history removeLastObject];
        [history removeLastObject];
        back.enabled = history.count > 0;
    }
}

- (void)goUp:(id)sender { [self browse:directory.stringByDeletingLastPathComponent]; }
- (void)visit:(NSButton *)sender { [self browse:places[sender.tag]]; }

- (void)tableViewSelectionDidChange:(NSNotification *)note { [self updateSelection]; }
- (void)updateSelection {
    NSInteger row = table.selectedRow;
    NSURL *item = row < 0 ? nil : items[row];
    // A row belongs to the displayed folder, not an unsubmitted path edit.
    if (item) location.stringValue = directory;
    if (kind == 3 && item && !item.hasDirectoryPath) filename.stringValue = item.lastPathComponent;
    BOOL enter = item.hasDirectoryPath && (kind == 2 || kind == 3);
    accept.title = enter ? @"Open" : kind == 1 ? @"Import" : kind == 3 ? @"Save" : kind == 6 ? @"Choose" : @"Open";
    accept.enabled = item || kind == 3 || kind == 6;
    if (!items.count) status.stringValue = @"Empty folder";
    else if (kind == 1 && item) status.stringValue = [NSString stringWithFormat:@"%ld selected", (long)table.numberOfSelectedRows];
    else if (kind == 1) status.stringValue = @"⌘-click or Shift-click to select multiple files and folders.";
    else if (kind == 6 && !item) status.stringValue = @"Choose this folder or select a subfolder.";
    else status.stringValue = @"Double-click a folder to enter it.";
}

- (NSView *)tableView:(NSTableView *)sender viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSTableCellView *cell = [sender makeViewWithIdentifier:@"entry" owner:self];
    if (!cell) {
        cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, column.width, 24)];
        cell.identifier = @"entry";
        NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(6, 4, 16, 16)];
        NSTextField *label = MMLabel(NSMakeRect(30, 3, column.width - 36, 18), @"", 12, 0xfff6f4);
        label.autoresizingMask = NSViewWidthSizable;
        label.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [cell addSubview:icon];
        [cell addSubview:label];
        cell.imageView = icon;
        cell.textField = label;
    }
    NSURL *url = items[row];
    BOOL folder = url.hasDirectoryPath;
    cell.imageView.image = [NSImage imageWithSystemSymbolName:folder ? @"folder.fill" : @"doc" accessibilityDescription:folder ? @"Folder" : @"File"];
    cell.imageView.contentTintColor = MMColor(folder ? 0xff6471 : 0xbaaeb6);
    cell.textField.textColor = MMColor(!folder && kind == 6 ? 0x887d85 : 0xfff6f4);
    cell.textField.stringValue = url.lastPathComponent;
    cell.toolTip = [self pathAt:row];
    return cell;
}

- (void)finish:(id)sender { [NSApp stopModalWithCode:NSModalResponseOK]; }
- (void)cancel:(id)sender { [NSApp stopModalWithCode:NSModalResponseCancel]; }

- (NSTextField *)fieldIn:(NSView *)parent frame:(NSRect)rect text:(NSString *)text {
    NSView *well = [[NSView alloc] initWithFrame:rect];
    MMStyle(well, 0x110e12, 5);
    [parent addSubview:well];
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSInsetRect(rect, 8, 5)];
    MMStyleField(field);
    field.stringValue = text;
    field.font = [NSFont systemFontOfSize:13];
    field.delegate = self;
    field.target = self;
    field.action = @selector(submit:);
    [parent addSubview:field];
    return field;
}

- (NSString *)enteredPath {
    NSString *path = location.stringValue;
    if (!MMValidPath(path)) { status.stringValue = @"Enter a valid path."; return nil; }
    path = path.stringByExpandingTildeInPath;
    return path.isAbsolutePath ? path : [directory stringByAppendingPathComponent:path];
}

- (void)newFolder:(id)sender {
    NSString *path = [self enteredPath];
    if (!path || (![path isEqual:directory] && ![self browse:path])) return;
    [NSApp stopModalWithCode:MMCreateFolder];
}

- (void)createFolder:(NSWindow *)host {
    NSTextField *input = [NSTextField new];
    input.stringValue = @"Untitled folder";
    NSString *hint = directory;
    while (MMPrompt(host, @"New folder", hint, input, nil, @"Create", @"Cancel", nil) == MMPrimary) {
        if (!MMValidName(input.stringValue)) {
            hint = @"Enter one folder name without slashes or line breaks.";
            continue;
        }
        NSError *error = nil;
        NSString *path = [directory stringByAppendingPathComponent:input.stringValue];
        if ([NSFileManager.defaultManager createDirectoryAtPath:path withIntermediateDirectories:NO attributes:nil error:&error]) {
            [self browse:path];
            return;
        }
        hint = error.localizedDescription ?: @"Cannot create folder.";
    }
}

- (void)save {
    NSString *name = filename.stringValue;
    if (!MMValidName(name)) {
        status.stringValue = @"Enter one filename without slashes or line breaks.";
        return;
    }
    NSString *path = [directory stringByAppendingPathComponent:name];
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL folder = NO;
    if ([fm fileExistsAtPath:path isDirectory:&folder]) {
        if (folder || ![fm isWritableFileAtPath:path]) {
            status.stringValue = folder ? @"A folder has that name." : @"This file is read-only.";
            return;
        }
        result = path;
        [NSApp stopModalWithCode:MMConfirmOverwrite];
        return;
    } else if (![fm isWritableFileAtPath:directory] || [fm destinationOfSymbolicLinkAtPath:path error:nil]) {
        status.stringValue = @"Cannot write to this location.";
        return;
    }
    result = path;
    [self finish:nil];
}

- (void)choose:(NSArray<NSString *> *)paths {
    if (!paths.count) return;
    for (NSString *path in paths) {
        BOOL folder = NO;
        NSFileManager *fm = NSFileManager.defaultManager;
        if (!MMValidPath(path) || ![fm fileExistsAtPath:path isDirectory:&folder] || ![fm isReadableFileAtPath:path] ||
            (kind == 6 && !folder) || (kind == 2 && folder)) {
            status.stringValue = @"Selection is unavailable or contains line breaks.";
            return;
        }
    }
    NSString *selection = [paths componentsJoinedByString:@"\n"];
    if ([selection lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 65536) {
        status.stringValue = @"Too many paths. Import fewer items at a time.";
        return;
    }
    result = selection;
    [self finish:nil];
}

- (void)go:(id)sender {
    NSString *path = [self enteredPath];
    if (!path) return;
    BOOL folder = NO;
    BOOL exists = [NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&folder];
    if (exists && !folder && (kind == 1 || kind == 2)) [self choose:@[path]];
    else if (!folder && kind == 3 && MMValidName(path.lastPathComponent)) {
        if ([self browse:path.stringByDeletingLastPathComponent]) {
            filename.stringValue = path.lastPathComponent;
            [filename selectText:nil];
        }
    } else [self browse:path];
}

- (void)controlTextDidChange:(NSNotification *)note {
    [table deselectAll:nil];
    if (note.object == location) {
        accept.enabled = YES;
        accept.title = @"Go";
    }
}

- (void)submit:(id)sender {
    if (sender == location || ![location.stringValue isEqual:directory]) { [self go:nil]; return; }
    NSInteger row = table.selectedRow;
    NSURL *item = row < 0 ? nil : items[row];
    if (item.hasDirectoryPath && (kind == 2 || kind == 3)) [self browse:[self pathAt:row]];
    else if (kind == 3) [self save];
    else if (kind == 6) [self choose:@[item ? [self pathAt:row] : directory]];
    else {
        NSMutableArray *paths = [NSMutableArray new];
        [table.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) {
            [paths addObject:[self pathAt:idx]];
        }];
        [self choose:paths];
    }
}

- (void)doubleClick:(id)sender {
    NSInteger row = table.clickedRow;
    if (row < 0) return;
    NSURL *url = items[row];
    if (url.hasDirectoryPath) [self browse:[self pathAt:row]];
    else if (kind != 6) [self submit:sender];
}

- (void)build:(NSString *)title {
    card = MMCard(760, 506);
    [card addSubview:MMLabel(NSMakeRect(20, 22, 80, 18), @"MARROW", 12, 0xff6471)];
    NSTextField *heading = MMLabel(NSMakeRect(104, 16, 515, 26), title, 18, 0xfff6f4);
    heading.font = [NSFont systemFontOfSize:18 weight:NSFontWeightSemibold];
    [card addSubview:heading];
    [card addSubview:MMButton(NSMakeRect(632, 15, 108, 28), @"New folder", NO, self, @selector(newFolder:))];
    back = MMButton(NSMakeRect(20, 56, 58, 28), @"Back", NO, self, @selector(goBack:));
    up = MMButton(NSMakeRect(84, 56, 56, 28), @"Up", NO, self, @selector(goUp:));
    [card addSubview:back];
    [card addSubview:up];
    location = [self fieldIn:card frame:NSMakeRect(154, 56, 530, 28) text:@""];
    location.accessibilityLabel = @"Path";
    [card addSubview:MMButton(NSMakeRect(690, 56, 50, 28), @"Go", NO, self, @selector(go:))];

    [card addSubview:MMLabel(NSMakeRect(21, 104, 116, 18), @"PLACES", 11, 0xbaaeb6)];
    NSString *home = NSHomeDirectory();
    places = @[home, [home stringByAppendingPathComponent:@"Music"], [home stringByAppendingPathComponent:@"Downloads"],
               [home stringByAppendingPathComponent:@"Documents"], [home stringByAppendingPathComponent:@"Desktop"], @"/Volumes", @"/"];
    NSArray *names = @[@"Home", @"Music", @"Downloads", @"Documents", @"Desktop", @"Volumes", @"Computer"];
    for (NSInteger i = 0; i < (NSInteger)places.count; ++i) {
        NSButton *button = MMButton(NSMakeRect(20, 128 + i * 34, 120, 28), names[i], NO, self, @selector(visit:));
        button.tag = i;
        [card addSubview:button];
    }

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(154, 98, 586, kind == 3 ? 302 : 344)];
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.backgroundColor = MMColor(0x110e12);
    table = [[NSTableView alloc] initWithFrame:scroll.contentView.bounds];
    table.headerView = nil;
    table.style = NSTableViewStylePlain;
    table.backgroundColor = scroll.backgroundColor;
    table.rowHeight = 24;
    table.intercellSpacing = NSMakeSize(0, 1);
    table.allowsMultipleSelection = kind == 1;
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    column.width = scroll.contentSize.width;
    column.editable = NO;
    [table addTableColumn:column];
    table.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    table.delegate = self;
    table.dataSource = self;
    table.target = self;
    table.doubleAction = @selector(doubleClick:);
    scroll.documentView = table;
    [card addSubview:scroll];
    if (kind == 3) {
        [card addSubview:MMLabel(NSMakeRect(20, 420, 120, 18), @"Save as", 13, 0xbaaeb6)];
        filename = [self fieldIn:card frame:NSMakeRect(154, 414, 586, 28) text:@""];
        filename.accessibilityLabel = @"Save as";
    }
    status = MMLabel(NSMakeRect(20, 462, 510, 20), @"", 12, 0xbaaeb6);
    [card addSubview:status];
    NSButton *cancel = MMButton(NSMakeRect(544, 456, 92, 30), @"Cancel", NO, self, @selector(cancel:));
    accept = MMButton(NSMakeRect(644, 456, 96, 30), @"Open", YES, self, @selector(submit:));
    cancel.keyEquivalent = @"\033";
    accept.keyEquivalent = @"\r";
    [card addSubview:cancel];
    [card addSubview:accept];
}

- (NSString *)run:(NSWindow *)host kind:(uint64_t)mode title:(NSString *)title value:(NSString *)value defaults:(NSUserDefaults *)defaults {
    kind = mode == 8 ? 3 : mode;
    if (mode == 8) kitName = value.lastPathComponent ?: @"";
    history = [NSMutableArray new];
    [self build:title];
    NSString *last = [defaults stringForKey:MMLastDirectory];
    if (last.length) [self browse:last];
    if (!directory && value.isAbsolutePath) {
        BOOL folder = NO;
        [NSFileManager.defaultManager fileExistsAtPath:value isDirectory:&folder];
        [self browse:folder ? value : value.stringByDeletingLastPathComponent];
    }
    if (!directory && ![self browse:NSHomeDirectory()]) return nil;
    if (mode == 3) filename.stringValue = value.lastPathComponent ?: @"";
    // Run secondary prompts sequentially, never two modal loops on the same window.
    for (;;) {
        NSModalResponse response = MMRunOverlay(host, card, filename ?: (NSView *)table);
        if (response == MMCreateFolder) [self createFolder:host];
        else if (response == MMConfirmOverwrite) {
            if (mode == 8) {
                if (MMPrompt(host, @"Replace existing kit preset?", result, nil, nil, @"Cancel", @"Replace", nil) == MMSecondary)
                    break;
            } else if (MMPrompt(host, @"Replace existing file?", result, nil, nil, @"Replace", @"Cancel", nil) == MMPrimary)
                break;
        } else if (response == NSModalResponseOK && result.length) break;
        else return nil;
    }
    // A pasted file path may be outside the folder shown in the browser.
    NSString *first = [result componentsSeparatedByString:@"\n"].firstObject;
    NSString *chosen = mode == 6 ? first : first.stringByDeletingLastPathComponent;
    [defaults setObject:chosen forKey:MMLastDirectory];
    return result;
}
@end

static NSString *MMChooseFile(NSWindow *window, uint64_t kind, NSString *title, NSString *value) {
    if (!window || (kind != 1 && kind != 2 && kind != 3 && kind != 6 && kind != 8)) return nil;
    return [[MMFilePicker new] run:window kind:kind title:title value:value defaults:NSUserDefaults.standardUserDefaults];
}
