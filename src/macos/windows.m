#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#if !__has_feature(objc_arc)
#error "windows.m keeps its windows, menus and layers with ARC"
#endif

// What several Scratch windows need from AppKit: menus that act in the window
// with the keyboard, screen positions, and the preview under a dragged tab.
// Nothing here knows about notes. Blood hands over numbers and short strings,
// and commands go back through the window's event queue.

extern void *blood_mac_nswindow(uint64_t host);
extern uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b);

enum { kEventKey = 7, kEventMenu = 9 };
enum { kModCmd = 1, kModShift = 2 };

static NSMutableDictionary<NSNumber *, NSWindow *> *windows;
static uint64_t frontHost;
// What the front window allows right now. An item is on when all the bits it
// needs are set. See bui_menu.blood for what they mean.
static uint64_t menuFlags;

// The floating Scratchpad. It isn't one of the windows: no tabs, no place in
// the window order, and nothing in the menu bar acts on it.
static NSWindow *pad;
static uint64_t padHost;
static BOOL padKey(void) { return pad && NSApp.keyWindow == pad; }

static NSString *text(const uint8_t *bytes, size_t length) {
    return [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding] ?: @"";
}

static NSWindow *windowFor(uint64_t host) { return host ? windows[@(host)] : nil; }

static uint64_t hostFor(NSWindow *window) {
    for (NSNumber *host in windows) if (windows[host] == window) return host.unsignedLongLongValue;
    return 0;
}

// Blood normally translates key events directly in its poll loop. A hosted
// first responder routes them through AppKit instead, where the local monitor
// gets the physical key before menu equivalents or IME composition.
@interface ScratchKeyRecorder : NSView
@property(nonatomic, weak) NSResponder *previous;
@end

@implementation ScratchKeyRecorder
- (BOOL)acceptsFirstResponder { return YES; }
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (void)releaseFocus {
    if (self.window.firstResponder == self) [self.window makeFirstResponder:self.previous];
}
@end

void scratch_record_keys(uint64_t host) {
    static uint64_t owner;
    static id monitor;
    static ScratchKeyRecorder *recorder;
    if (owner == host && (!host || recorder.window.firstResponder == recorder)) return;
    if (monitor) [NSEvent removeMonitor:monitor];
    [recorder releaseFocus];
    [recorder removeFromSuperview];
    recorder = nil;
    owner = 0;
    monitor = nil;
    NSWindow *window = windowFor(host);
    if (!window) return;
    ScratchKeyRecorder *view = [[ScratchKeyRecorder alloc] initWithFrame:NSZeroRect];
    view.previous = window.firstResponder;
    [window.contentView addSubview:view];
    if (![window makeFirstResponder:view]) {
        [view removeFromSuperview];
        return;
    }
    recorder = view;
    owner = host;
    monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
        handler:^NSEvent *(NSEvent *e) {
            NSWindow *w = view.window;
            if (!w || e.window != w || w.firstResponder != view || NSApp.modalWindow) return e;
            if (!e.isARepeat && blood_ui_post_event(host, 318, 0, e.keyCode,
                e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl |
                                   NSEventModifierFlagOption | NSEventModifierFlagShift))) {
                [view releaseFocus];
            }
            return nil;
        }];
}

// Stored names refer to physical Carbon positions. Resolve their legends in
// the current input source without invoking dead keys or changing IME state.
void scratch_key_labels(uint32_t *labels) {
    TISInputSourceRef source = TISCopyCurrentKeyboardLayoutInputSource();
    if (!source) return;
    CFDataRef data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData);
    const UCKeyboardLayout *layout = data ? (const UCKeyboardLayout *)CFDataGetBytePtr(data) : NULL;
    UInt32 type = LMGetKbdType();
    for (UInt16 code = 0; layout && code < 51; code++) {
        UInt32 dead = 0;
        UniChar chars[4] = {0};
        UniCharCount count = 0;
        UCKeyTranslate(layout, code, kUCKeyActionDisplay, 0, type, kUCKeyTranslateNoDeadKeysMask,
                       &dead, 4, &count, chars);
        if (count != 1 || chars[0] <= 32 || chars[0] >= 0xd800) continue;
        NSString *upper = [NSString stringWithCharacters:chars length:1].uppercaseString;
        labels[code] = upper.length == 1 ? [upper characterAtIndex:0] : chars[0];
    }
    CFRelease(source);
}

// Carbon allows multiple ordinary registrations. Check the enabled system
// shortcuts separately when the user proposes or enables a combination.
uint32_t scratch_key_reserved(uint32_t code, uint32_t mods) {
    CFArrayRef array = NULL;
    if (CopySymbolicHotKeys(&array) != noErr || !array) return 0;
    NSArray *keys = CFBridgingRelease(array);
    for (NSDictionary *key in keys) {
        if ([key[(__bridge NSString *)kHISymbolicHotKeyEnabled] boolValue] &&
            [key[(__bridge NSString *)kHISymbolicHotKeyCode] unsignedIntValue] == code &&
            [key[(__bridge NSString *)kHISymbolicHotKeyModifiers] unsignedIntValue] == mods) return 1;
    }
    return 0;
}

// Menus

// `need` in the low 31 bits of the represented number, the check mark's bit in
// the high ones. Bit 31 marks a command that only the menu knows a key for.
static const uint64_t kOwnKey = 1ull << 31;

// A shortcut shown in a menu also belongs to whatever has the keyboard in the
// window: an editor, a sheet or the chat, which may use it for something else.
// AppKit would run the item first, and swallow the key when the item is off.
// So during a key the item only reports that it matched, and the key goes on
// to the window. See ScratchMenu.
static BOOL keyPass, keyHit;
static BOOL yields(NSMenuItem *item) {
    if (!keyPass || (!hostFor(NSApp.keyWindow) && !padKey())) return NO;
    NSNumber *rule = item.representedObject;
    return ![rule isKindOfClass:NSNumber.class] || !(rule.unsignedLongLongValue & kOwnKey);
}

// About and other panels that AppKit opens. ⌘W closes them, not a tab.
static NSWindow *panelInFront(NSMenuItem *item) {
    NSWindow *key = NSApp.keyWindow;
    if (!key || key == pad || hostFor(key)) return nil;
    // Only a keyboard match can redirect the document's ⌘W to the panel.
    // Clicking Delete Block in the menu must remain disabled here.
    BOOL closeKey = keyPass && item.keyEquivalentModifierMask == NSEventModifierFlagCommand
        && [item.keyEquivalent isEqualToString:@"w"];
    return item.tag == 108 || closeKey ? key : nil;
}

@interface ScratchMenuTarget : NSObject <NSMenuItemValidation>
@end

// An app command can reopen the last workspace. Document commands require
// the same key window that supplied the current menu contents.
static const uint64_t kParked = 1ull << 30;
static BOOL appCommand(NSInteger tag) {
    switch (tag) {
        case 160: case 186: case 187: case 188: // Settings and status item
        case 1000: case 1001:                  // Quick capture
        case 2001: case 2021:                  // New Window, Bring All to Front
        case 2311: case 2312:                  // Open Book, Books
        case 2028:                             // Show Scratchpad
            return YES;
        default: return NO;
    }
}

static uint64_t menuHost(NSMenuItem *item) {
    if (NSApp.modalWindow || !windowFor(frontHost)) return 0;
    NSWindow *key = NSApp.keyWindow;
    uint64_t host = hostFor(key);
    if (host && host != frontHost) return 0;
    NSInteger tag = item.tag;
    if (!host && key && key != pad && tag == 1001) return 0; // Append Clipboard edits a note.
    if (!host && !appCommand(tag)) {
        if (key || !(menuFlags & kParked)) return 0;
        if (tag != 101 && tag != 102 && tag != 2002 && !(tag >= 2100 && tag < 2150)) return 0;
    }
    NSNumber *rule = item.representedObject;
    uint64_t need = [rule isKindOfClass:NSNumber.class] ? rule.unsignedLongLongValue & (kOwnKey - 1) : 0;
    return (menuFlags & need) == need ? frontHost : 0;
}

@implementation ScratchMenuTarget
- (void)scratchBloodMenu:(NSMenuItem *)sender {
    if (NSApp.modalWindow) return;
    if (yields(sender)) { keyHit = YES; return; }
    NSWindow *panel = panelInFront(sender);
    if (panel) { [panel performClose:sender]; return; }
    if (sender.tag == 108 && padKey()) { blood_ui_post_event(padHost, kEventKey, kModCmd, 'w', 13); return; }
    uint64_t host = menuHost(sender);
    if (!host) return;
    // Between queueing and execution a preceding input can change tabs or
    // open a sheet. Carry the document requirements through that boundary.
    NSNumber *rule = sender.representedObject;
    uint64_t need = !appCommand(sender.tag) && [rule isKindOfClass:NSNumber.class]
        ? rule.unsignedLongLongValue & (kOwnKey - 1) : 0;
    blood_ui_post_event(host, kEventMenu, 0, sender.tag, need);
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (NSApp.modalWindow) return NO;
    if (yields(item) || panelInFront(item) || (item.tag == 108 && padKey())) return YES;
    NSNumber *rule = item.representedObject;
    uint64_t check = [rule isKindOfClass:NSNumber.class] ? rule.unsignedLongLongValue >> 32 : 0;
    if (check) item.state = (menuFlags & check) ? NSControlStateValueOn : NSControlStateValueOff;
    return menuHost(item) != 0;
}
@end

static ScratchMenuTarget *menuTarget;

@interface ScratchMenu : NSMenu
@end
@implementation ScratchMenu
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    // AppKit does the matching, which knows every keyboard layout.
    BOOL previousPass = keyPass, previousHit = keyHit;
    keyPass = YES;
    keyHit = NO;
    BOOL done = [super performKeyEquivalent:event];
    BOOL matched = keyHit;
    keyPass = previousPass;
    keyHit = previousHit;
    return done && !matched;
}
@end

// Menus that Blood UI made get the same behavior. It has no storage of its own.
static NSMenu *adopt(NSMenu *menu) {
    if (menu && object_getClass(menu) == NSMenu.class) object_setClass(menu, ScratchMenu.class);
    return menu;
}

static NSMenu *menuNamed(NSString *title, BOOL make) {
    NSMenu *bar = NSApp.mainMenu;
    for (NSMenuItem *item in bar.itemArray) if (item.submenu && [item.submenu.title isEqualToString:title]) return item.submenu;
    if (!make) return nil;
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
    item.submenu = [[NSMenu alloc] initWithTitle:title];
    // Order: app, File, Edit, View, Block, Window, Help.
    NSInteger at = bar.numberOfItems;
    if ([title isEqualToString:@"File"]) at = MIN(1, at);
    else if (![title isEqualToString:@"Help"]) {
        for (NSInteger i = 0; i < bar.numberOfItems; i++)
            if ([bar itemAtIndex:i].submenu == NSApp.windowsMenu) { at = i; break; }
    }
    [bar insertItem:item atIndex:at];
    if ([title isEqualToString:@"Help"]) NSApp.helpMenu = item.submenu;
    return item.submenu;
}

uint64_t scratch_menu_target(void) {
    [NSApplication sharedApplication];
    if (!menuTarget) menuTarget = [[ScratchMenuTarget alloc] init];
    if (!NSApp.mainMenu) NSApp.mainMenu = [[NSMenu alloc] initWithTitle:@""];
    return (uint64_t)(__bridge void *)menuTarget;
}

static void setKey(NSMenuItem *item, NSString *key, uint64_t mods) {
    if ([key isEqualToString:@"enter"]) key = @"\r";
    else if ([key isEqualToString:@"backspace"]) key = @"\b";
    else if ([key isEqualToString:@"tab"]) key = @"\t";
    else if ([key isEqualToString:@"escape"]) key = @"\e";
    else if ([key isEqualToString:@"up"]) key = [NSString stringWithFormat:@"%C", (unichar)NSUpArrowFunctionKey];
    else if ([key isEqualToString:@"down"]) key = [NSString stringWithFormat:@"%C", (unichar)NSDownArrowFunctionKey];
    else if ([key isEqualToString:@"left"]) key = [NSString stringWithFormat:@"%C", (unichar)NSLeftArrowFunctionKey];
    else if ([key isEqualToString:@"right"]) key = [NSString stringWithFormat:@"%C", (unichar)NSRightArrowFunctionKey];
    item.keyEquivalent = key;
    item.keyEquivalentModifierMask = (NSEventModifierFlags)mods;
}

// Add an item to a menu of the menu bar, making the menu if needed. An empty
// title is a rule, and a tag of 0 a submenu to fill with scratch_menu_list.
// `at` counts from the top, or is -1 for the end.
void scratch_menu_item(const uint8_t *menuName, size_t menuLength, const uint8_t *title, size_t titleLength,
                       const uint8_t *key, size_t keyLength, uint64_t mods, uint64_t tag, uint64_t rule, int64_t at) {
    NSMenu *menu = menuLength ? menuNamed(text(menuName, menuLength), YES) : NSApp.mainMenu.itemArray.firstObject.submenu;
    if (!adopt(menu)) return;
    NSMenuItem *item;
    if (!titleLength) item = NSMenuItem.separatorItem;
    else {
        item = [[NSMenuItem alloc] initWithTitle:text(title, titleLength) action:nil keyEquivalent:@""];
        if (tag) {
            item.tag = (NSInteger)tag;
            item.target = menuTarget;
            item.action = @selector(scratchBloodMenu:);
            item.representedObject = @(rule);
            setKey(item, text(key, keyLength), mods);
        } else {
            item.submenu = [[NSMenu alloc] initWithTitle:item.title];
            item.representedObject = @(rule);
        }
    }
    if (at < 0 || at > menu.numberOfItems) [menu addItem:item];
    else [menu insertItem:item atIndex:at];
}

// The parts of the app menu and of Close that AppKit defines.
void scratch_menu_system(void) {
    NSMenu *app = NSApp.mainMenu.itemArray.firstObject.submenu;
    if (app && !NSApp.servicesMenu) {
        NSMenuItem *about = [[NSMenuItem alloc] initWithTitle:@"About Scratch" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
        [app insertItem:about atIndex:0];
        [app insertItem:NSMenuItem.separatorItem atIndex:1];
        // Settings goes to 2, see bui_menu.blood.
        NSMenuItem *services = [[NSMenuItem alloc] initWithTitle:@"Services" action:nil keyEquivalent:@""];
        services.submenu = [[NSMenu alloc] initWithTitle:@"Services"];
        [app insertItem:services atIndex:2];
        [app insertItem:NSMenuItem.separatorItem atIndex:3];
        NSApp.servicesMenu = services.submenu;
    }
    // Blood UI owns this item and moves its shortcut between ⌘W and ⇧⌘W, so
    // take the same one to the File menu instead of adding a second.
    NSMenu *file = menuNamed(@"File", NO);
    for (NSMenuItem *item in NSApp.windowsMenu.itemArray) {
        if (item.action != @selector(performClose:) || !file) continue;
        NSInteger at = [file indexOfItemWithTag:2003];
        [NSApp.windowsMenu removeItem:item];
        if (at >= 0) { [file removeItemAtIndex:at]; [file insertItem:item atIndex:at]; }
        else [file addItem:item];
        break;
    }
}

static NSMenuItem *itemWithTag(NSMenu *menu, NSInteger tag) {
    for (NSMenuItem *item in menu.itemArray) {
        if (item.target == menuTarget && item.tag == tag) return item;
        NSMenuItem *found = item.submenu ? itemWithTag(item.submenu, tag) : nil;
        if (found) return found;
    }
    return nil;
}

void scratch_menu_key(uint64_t tag, const uint8_t *key, size_t length, uint64_t mods) {
    NSMenuItem *item = itemWithTag(NSApp.mainMenu, (NSInteger)tag);
    if (item) setKey(item, text(key, length), mods);
}

// Refill a submenu. One title per line, with tags from `tag` up.
void scratch_menu_list(const uint8_t *name, size_t nameLength, const uint8_t *lines, size_t length, uint64_t tag, uint64_t rule) {
    NSString *title = text(name, nameLength);
    for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
        for (NSMenuItem *item in top.submenu.itemArray) {
            if (!item.submenu || ![item.title isEqualToString:title]) continue;
            [item.submenu removeAllItems];
            if (length) for (NSString *line in [text(lines, length) componentsSeparatedByString:@"\n"]) {
                NSMenuItem *entry = [item.submenu addItemWithTitle:line action:@selector(scratchBloodMenu:) keyEquivalent:@""];
                entry.target = menuTarget;
                entry.tag = (NSInteger)tag++;
                entry.representedObject = @(rule);
            }
            item.enabled = length > 0;
            return;
        }
    }
}

void scratch_menu_flags(uint64_t flags) { menuFlags = flags; }

// Edit menu. Its shortcuts reach the focused field as keys, and AppKit never
// sees them. A click has to find a responder, so answer for the surface and
// send the key the shortcut would have been.

static BOOL editHost(NSView *view) {
    return !NSApp.modalWindow && view.window && view.window == NSApp.keyWindow && (windowFor(frontHost) == view.window || padKey());
}

static void sendKey(NSView *view, unichar key, uint32_t mods, int64_t code) {
    if (!editHost(view)) return;
    if (keyPass) { keyHit = YES; return; }
    uint64_t host = padKey() ? padHost : hostFor(view.window);
    if (host) blood_ui_post_event(host, kEventKey, mods, key, code);
}
static void editUndo(NSView *view, SEL cmd, id sender) { sendKey(view, 'z', kModCmd, 6); }
static void editRedo(NSView *view, SEL cmd, id sender) { sendKey(view, 'z', kModCmd | kModShift, 6); }
static void editCut(NSView *view, SEL cmd, id sender) { sendKey(view, 'x', kModCmd, 7); }
static void editCopy(NSView *view, SEL cmd, id sender) { sendKey(view, 'c', kModCmd, 8); }
static void editPaste(NSView *view, SEL cmd, id sender) { sendKey(view, 'v', kModCmd, 9); }
static void editAll(NSView *view, SEL cmd, id sender) { sendKey(view, 'a', kModCmd, 0); }
static BOOL editReady(NSView *view, SEL cmd, NSMenuItem *item) {
    SEL action = item.action;
    if (action != @selector(undo:) && action != @selector(redo:) && action != @selector(cut:) &&
        action != @selector(copy:) && action != @selector(paste:) && action != @selector(selectAll:)) return NO;
    if (!editHost(view)) return NO;
    if (keyPass) return YES;
    if (padKey()) return YES;
    // Bits 0 and 1: no panel, and the note has the keyboard. A text field in a
    // panel keeps its own history, which only the field knows.
    if ((menuFlags & 3) != 3) return YES;
    if (item.action == @selector(undo:)) return (menuFlags & 4) != 0;
    if (item.action == @selector(redo:)) return (menuFlags & 8) != 0;
    return YES;
}

static void teachEdit(NSView *surface) {
    static BOOL done;
    if (done || !surface) return;
    done = YES;
    Class cls = object_getClass(surface);
    class_addMethod(cls, @selector(undo:), (IMP)editUndo, "v@:@");
    class_addMethod(cls, @selector(redo:), (IMP)editRedo, "v@:@");
    class_addMethod(cls, @selector(cut:), (IMP)editCut, "v@:@");
    class_addMethod(cls, @selector(copy:), (IMP)editCopy, "v@:@");
    class_addMethod(cls, @selector(paste:), (IMP)editPaste, "v@:@");
    class_addMethod(cls, @selector(selectAll:), (IMP)editAll, "v@:@");
    class_addMethod(cls, @selector(validateMenuItem:), (IMP)editReady, "c@:@");
}

// Windows

// Callbacks only record geometry. The Blood loop coalesces changes and writes
// the layout outside AppKit tracking. Preserve the normal frame in full screen.
static uint64_t geometryRevision;
static char normalFrameKey;

static void observeFrames(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:NSTextInputContextKeyboardSelectionDidChangeNotification
                        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        for (NSNumber *host in windows) blood_ui_post_event(host.unsignedLongLongValue, 319, 0, 0, 0);
    }];
    for (NSNotificationName name in @[NSWindowDidMoveNotification, NSWindowDidResizeNotification,
                                     NSWindowWillEnterFullScreenNotification, NSWindowDidExitFullScreenNotification,
                                     NSWindowDidEnterFullScreenNotification]) {
        [center addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
            NSWindow *window = note.object;
            if (!hostFor(window)) return;
            if ([note.name isEqual:NSWindowWillEnterFullScreenNotification]) {
                objc_setAssociatedObject(window, &normalFrameKey, [NSValue valueWithRect:window.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if ([note.name isEqual:NSWindowDidExitFullScreenNotification]) {
                objc_setAssociatedObject(window, &normalFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            geometryRevision++;
        }];
    }
}

uint64_t scratch_window_revision(void) { return geometryRevision; }

void scratch_window_add(uint64_t host) {
    NSWindow *window = (__bridge NSWindow *)blood_mac_nswindow(host);
    if (!window) return;
    if (!windows) { windows = [NSMutableDictionary dictionary]; observeFrames(); }
    windows[@(host)] = window;
    window.tabbingMode = NSWindowTabbingModeDisallowed;
    teachEdit(window.contentView.subviews.lastObject);
}

void scratch_window_gone(uint64_t host) {
    [windows removeObjectForKey:@(host)];
    if (frontHost == host) frontHost = 0;
}

void scratch_window_front(uint64_t host) {
    if (host != frontHost) menuFlags = 0;
    frontHost = host;
}

uint64_t scratch_window_key(void) { return hostFor(NSApp.keyWindow); }

void scratch_window_restore(uint64_t host) {
    NSWindow *window = windowFor(host);
    if (window.isMiniaturized) [window deminiaturize:nil];
}

// Show a window without taking the keyboard from the front one.
void scratch_window_back(uint64_t host) {
    NSWindow *window = windowFor(host), *front = windowFor(frontHost);
    if (front.isVisible && front != window) [window orderWindow:NSWindowBelow relativeTo:front.windowNumber];
    else [window orderFront:nil];
}

void scratch_windows_front(void) { [NSApp arrangeInFront:nil]; }

void scratch_app_hide(uint64_t hide) {
    if (hide) [NSApp hide:nil];
    else if (NSApp.hidden) [NSApp unhide:nil];
}

uint64_t scratch_window_shown(uint64_t host) {
    NSWindow *window = windowFor(host);
    // Hidden, visible, covered, or unavailable to normal window cycling.
    if (window.isMiniaturized || (window.isVisible && !window.onActiveSpace)) return 3;
    if (!window.isVisible) return 0;
    return (window.occlusionState & NSWindowOcclusionStateVisible) ? 1 : 2;
}

void scratch_window_frame(uint64_t host, double *out) {
    NSWindow *window = windowFor(host);
    NSValue *normal = objc_getAssociatedObject(window, &normalFrameKey);
    NSRect r = normal && (window.styleMask & NSWindowStyleMaskFullScreen) ? normal.rectValue : window.frame;
    out[0] = r.origin.x; out[1] = r.origin.y; out[2] = r.size.width; out[3] = r.size.height;
}

static NSScreen *screenForRect(NSRect r) {
    NSScreen *best = nil;
    CGFloat most = 0;
    for (NSScreen *screen in NSScreen.screens) {
        NSRect part = NSIntersectionRect(screen.visibleFrame, r);
        CGFloat area = part.size.width * part.size.height;
        if (area > most) { most = area; best = screen; }
    }
    return best;
}

// Screens can have changed since a position was saved. Keep the title bar
// where it can be reached.
void scratch_window_place(uint64_t host, double x, double y, double w, double h) {
    NSWindow *window = windowFor(host);
    if (!window) return;
    NSRect r = NSMakeRect(x, y, w > 0 ? w : window.frame.size.width, h > 0 ? h : window.frame.size.height);
    NSScreen *best = screenForRect(r);
    NSRect area = (best ?: NSScreen.mainScreen).visibleFrame;
    r.size.width = MIN(r.size.width, area.size.width);
    r.size.height = MIN(r.size.height, area.size.height);
    if (!best) r.origin = NSMakePoint(NSMidX(area) - r.size.width / 2, NSMidY(area) - r.size.height / 2);
    r.origin.x = MIN(MAX(r.origin.x, NSMinX(area) - r.size.width + 160), NSMaxX(area) - 160);
    r.origin.y = MIN(MAX(r.origin.y, NSMinY(area) - r.size.height + 60), NSMaxY(area) - r.size.height);
    [window setFrame:r display:NO];
}

void scratch_window_cascade(uint64_t host, uint64_t like) {
    NSWindow *window = windowFor(host), *other = windowFor(like);
    if (!window || !other) return;
    NSRect r = other.frame;
    // Use AppKit's offset and screen wrapping, including its title bar height.
    NSPoint top = [window cascadeTopLeftFromPoint:NSMakePoint(NSMinX(r), NSMaxY(r))];
    [window cascadeTopLeftFromPoint:top];
}

// Between points in a window, from its top left, and points on the screens.
void scratch_window_point(uint64_t host, double x, double y, double *out) {
    NSWindow *window = windowFor(host);
    NSPoint p = [window convertPointToScreen:NSMakePoint(x, window.contentView.frame.size.height - y)];
    out[0] = p.x; out[1] = p.y;
}
void scratch_window_local(uint64_t host, double x, double y, double *out) {
    NSWindow *window = windowFor(host);
    NSPoint p = [window convertPointFromScreen:NSMakePoint(x, y)];
    out[0] = p.x; out[1] = window.contentView.frame.size.height - p.y;
}

uint64_t scratch_mouse_down(void) { return NSEvent.pressedMouseButtons & 1; }

// Tab preview

static const CGFloat kPreviewWidth = 260, kPreviewHeight = 176, kPillHeight = 28, kEdge = 14;
static NSPanel *preview;
static CALayer *previewCard, *previewPill;
static CATextLayer *previewText, *previewTitle;
static BOOL previewCompact;
static CGFloat previewGrab;

static CGColorRef color(uint64_t rgb, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:alpha].CGColor;
}

static void makePreview(void) {
    // Its size never changes. Shadow, card and tab are layers inside it, so a
    // move is only a new origin.
    preview = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, kPreviewWidth + 2 * kEdge, kPreviewHeight + 2 * kEdge)
                                         styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                           backing:NSBackingStoreBuffered defer:NO];
    preview.releasedWhenClosed = NO;
    preview.opaque = NO;
    preview.backgroundColor = NSColor.clearColor;
    preview.hasShadow = NO;
    preview.ignoresMouseEvents = YES;
    preview.level = NSPopUpMenuWindowLevel;
    preview.hidesOnDeactivate = NO;
    preview.animationBehavior = NSWindowAnimationBehaviorNone;
    preview.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;
    preview.accessibilityElement = NO;
    NSView *view = preview.contentView;
    view.wantsLayer = YES;
    previewCard = [CALayer layer];
    previewCard.frame = CGRectMake(kEdge, kEdge, kPreviewWidth, kPreviewHeight - kPillHeight - 6);
    previewCard.cornerRadius = 10;
    previewCard.borderWidth = 1;
    previewText = [CATextLayer layer];
    previewText.frame = CGRectMake(14, 10, kPreviewWidth - 28, kPreviewHeight - kPillHeight - 6 - 20);
    previewText.wrapped = YES;
    previewText.fontSize = 9;
    [previewCard addSublayer:previewText];
    previewPill = [CALayer layer];
    previewPill.cornerRadius = kPillHeight / 2;
    previewPill.borderWidth = 1;
    previewTitle = [CATextLayer layer];
    previewTitle.fontSize = 13;
    previewTitle.truncationMode = kCATruncationEnd;
    [previewPill addSublayer:previewTitle];
    for (CALayer *layer in @[previewCard, previewPill]) {
        layer.shadowColor = NSColor.blackColor.CGColor;
        layer.shadowOpacity = 0.28;
        layer.shadowRadius = 9;
        layer.shadowOffset = CGSizeMake(0, -3);
        [view.layer addSublayer:layer];
    }
}

// Prepare the preview of a tab. `excerpt` is the start of its note.
void scratch_preview_show(const uint8_t *title, size_t titleLength, const uint8_t *excerpt, size_t length,
                          uint64_t back, uint64_t ink, uint64_t rule, double width, double grab) {
    if (!preview) makePreview();
    [CATransaction begin];
    CATransaction.disableActions = YES;
    CGFloat scale = NSScreen.mainScreen.backingScaleFactor;
    for (NSScreen *screen in NSScreen.screens) scale = MAX(scale, screen.backingScaleFactor);
    previewText.contentsScale = previewTitle.contentsScale = scale;
    previewText.font = (__bridge CFTypeRef)[NSFont monospacedSystemFontOfSize:9 weight:NSFontWeightRegular];
    previewTitle.font = (__bridge CFTypeRef)[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    previewText.string = text(excerpt, length);
    previewTitle.string = text(title, titleLength);
    CGFloat w = MIN(MAX(width, 100), kPreviewWidth);
    // Hold it where the pointer took the tab, so that it doesn't jump.
    previewGrab = MIN(MAX(grab, 0), w);
    previewPill.frame = CGRectMake(kEdge, kEdge + kPreviewHeight - kPillHeight, w, kPillHeight);
    previewTitle.frame = CGRectMake(14, 5, w - 28, 18);
    previewCard.backgroundColor = previewPill.backgroundColor = color(back, 1);
    previewCard.borderColor = previewPill.borderColor = color(rule, 1);
    previewText.foregroundColor = color(ink, 0.82);
    previewTitle.foregroundColor = color(ink, 1);
    for (CALayer *layer in @[previewCard, previewPill]) {
        CGPathRef path = CGPathCreateWithRoundedRect(layer.bounds, layer.cornerRadius, layer.cornerRadius, NULL);
        layer.shadowPath = path;
        CGPathRelease(path);
    }
    [previewCard removeAllAnimations];
    previewCard.opacity = 0;
    [CATransaction commit];
    previewCompact = YES;
}

// Follow the pointer, in screen points. Over a tab strip the preview is only
// the tab. `fade` is off when motion is.
void scratch_preview_move(double x, double y, uint64_t compact, uint64_t fade) {
    if (!preview) return;
    [preview setFrameOrigin:NSMakePoint(round(x - previewGrab - kEdge), round(y - kEdge - kPreviewHeight + kPillHeight / 2))];
    if (!preview.isVisible) [preview orderFrontRegardless];
    if (![(NSString *)previewText.string length] || previewCompact == (compact != 0)) return;
    previewCompact = compact != 0;
    [CATransaction begin];
    CATransaction.disableActions = !fade;
    CATransaction.animationDuration = 0.14;
    previewCard.opacity = previewCompact ? 0 : 1;
    [CATransaction commit];
}

void scratch_preview_hide(void) { [preview orderOut:nil]; }

// The Scratch window a drop at this point would hit, looking past the preview.
// 0 for the desktop and for windows of other apps in front.
uint64_t scratch_window_hit(double x, double y) {
    NSInteger number = [NSWindow windowNumberAtPoint:NSMakePoint(x, y) belowWindowWithWindowNumber:preview.isVisible ? preview.windowNumber : 0];
    for (NSNumber *host in windows) if (windows[host].windowNumber == number) return host.unsignedLongLongValue;
    return 0;
}

// The floating Scratchpad

// Where the keyboard was before the pad took it. While another app is active
// the pad only borrows it, and macOS gives it back by itself.
static __weak NSWindow *padFrom;
static NSRunningApplication *padApp;
static BOOL padPlaced;

// Set up a panel that Blood UI opened, before it is shown.
void scratch_pad_add(uint64_t host) {
    NSWindow *window = (__bridge NSWindow *)blood_mac_nswindow(host);
    if (!window) return;
    pad = window;
    padHost = host;
    window.styleMask |= NSWindowStyleMaskResizable;
    window.canHide = NO; // It can come up while Scratch's windows are hidden.
    window.hidesOnDeactivate = NO;
    window.tabbingMode = NSWindowTabbingModeDisallowed;
    window.animationBehavior = NSWindowAnimationBehaviorNone;
    window.accessibilityTitle = @"Scratchpad";
    window.opaque = NO;
    window.backgroundColor = NSColor.clearColor;
    window.hasShadow = YES;
    NSView *view = window.contentView;
    view.wantsLayer = YES;
    view.layer.cornerRadius = 14;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.layer.masksToBounds = YES;
    teachEdit(view.subviews.lastObject);
    padPlaced = [window setFrameUsingName:@"Scratchpad"];
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        padFrom = nil;
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidBecomeKeyNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        // A click into a Scratch window while the pad is open.
        if (!pad.isVisible || !hostFor(note.object)) return;
        padFrom = note.object;
        padApp = nil;
    }];
}

// Before the pad comes up: remember where the keyboard is, and keep the whole
// pad on a screen that is still there.
uint64_t scratch_pad_place(void) {
    if (!pad) return 0;
    padFrom = NSApp.isActive && hostFor(NSApp.keyWindow) ? NSApp.keyWindow : nil;
    padApp = NSApp.isActive ? nil : NSWorkspace.sharedWorkspace.frontmostApplication;
    NSRect r = pad.frame;
    NSScreen *best = padPlaced ? screenForRect(r) : nil;
    BOOL fresh = !best;
    if (fresh) for (NSScreen *screen in NSScreen.screens) if (NSMouseInRect(NSEvent.mouseLocation, screen.frame, NO)) best = screen;
    if (!best) best = NSScreen.mainScreen;
    if (!best) return 0;
    NSRect area = best.visibleFrame;
    r.size.width = MIN(r.size.width, area.size.width);
    r.size.height = MIN(r.size.height, area.size.height);
    if (fresh) r.origin = NSMakePoint(round(NSMidX(area) - r.size.width / 2), round(NSMaxY(area) - area.size.height * 0.18 - r.size.height));
    r.origin.x = MIN(MAX(r.origin.x, NSMinX(area)), NSMaxX(area) - r.size.width);
    r.origin.y = MIN(MAX(r.origin.y, NSMinY(area)), NSMaxY(area) - r.size.height);
    if (!NSEqualRects(r, pad.frame)) [pad setFrame:r display:NO];
    padPlaced = YES;
    NSSize size = pad.contentView.bounds.size;
    return ((uint64_t)llround(size.width * 16) << 32) | (uint32_t)llround(size.height * 16);
}

// Bit 0: on screen. Bit 1: has the keyboard.
uint64_t scratch_pad_state(void) { return (pad.isVisible ? 1 : 0) | (padKey() ? 2 : 0); }

// After the pad went away. `key` is set if it had the keyboard until then. If
// not, the user is somewhere else already and stays there.
void scratch_pad_done(uint64_t key) {
    [pad saveFrameUsingName:@"Scratchpad"];
    NSWindow *from = padFrom;
    NSRunningApplication *app = padApp;
    padFrom = nil;
    padApp = nil;
    if (!key || !NSApp.isActive) return;
    if (from) { if (from.isVisible && !from.isMiniaturized) [from makeKeyWindow]; }
    else if (app && !app.terminated && ![app isEqual:NSRunningApplication.currentApplication]) [app activateWithOptions:0];
}

// The menu bar icon: a click shows the Scratchpad, the right button or Control
// opens the menu that the icon came with.
static NSMenu *statusMenu;
static __weak NSStatusItem *statusItem;

@interface ScratchStatus : NSObject
@end
@implementation ScratchStatus
- (void)click:(NSStatusBarButton *)sender {
    NSEvent *event = NSApp.currentEvent;
    BOOL menu = event.type == NSEventTypeRightMouseDown || (event.type == NSEventTypeLeftMouseUp && (event.modifierFlags & NSEventModifierFlagControl));
    if (menu) {
        // With a menu set, a click tracks it and returns when it closes.
        statusItem.menu = statusMenu;
        [sender performClick:nil];
        statusItem.menu = nil;
    } else if (!NSApp.modalWindow && windowFor(frontHost)) blood_ui_post_event(frontHost, kEventMenu, 0, sender.tag, 0);
}
@end

// Returns the icon's menu, which AppKit no longer has.
uint64_t scratch_status_click(uint64_t handle, uint64_t tag, const uint8_t *tip, size_t length) {
    static ScratchStatus *target;
    if (!target) target = [[ScratchStatus alloc] init];
    NSStatusItem *item = (__bridge NSStatusItem *)(void *)handle;
    if (item.menu) {
        statusMenu = item.menu;
        item.menu = nil;
        NSMenuItem *show = [statusMenu insertItemWithTitle:@"Show Scratchpad" action:@selector(scratchBloodMenu:) keyEquivalent:@"" atIndex:0];
        show.tag = (NSInteger)tag;
        show.target = menuTarget;
    }
    statusItem = item;
    item.button.tag = (NSInteger)tag;
    item.button.target = target;
    item.button.action = @selector(click:);
    [item.button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseDown];
    item.button.toolTip = text(tip, length);
    return (uint64_t)(__bridge void *)statusMenu;
}

// Resolve the weak origin at send time. A closed note may have released its host.
BOOL scratch_book_event(NSWindow *origin, int64_t kind, int64_t ticket) {
    uint64_t host=origin ? hostFor(origin) : 0;
    return host && blood_ui_post_event(host,kind,0,ticket,0);
}
