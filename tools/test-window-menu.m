// Standalone AppKit checks. No user input, application menus or library needed.
#import "../src/macos/windows.m"

static NSWindow *key, *modal, *panel;
static uint64_t delivery, count;
static int64_t sent;

@interface TestApplication : NSApplication
@end
@implementation TestApplication
- (NSWindow *)keyWindow { return key; }
- (NSWindow *)modalWindow { return modal; }
@end

void *blood_mac_nswindow(uint64_t host) { return host == 40 ? (__bridge void *)panel : NULL; }
uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b) {
    count++;
    delivery = host;
    sent = a;
    return 1;
}

static NSWindow *fixture(void) {
    return [[NSWindow alloc] initWithContentRect:NSMakeRect(50, 50, 500, 350)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
}

// Simulate the style change without taking over a display or switching Spaces.
@interface FrameWindow : NSWindow
@property BOOL testingFullScreen;
@end
@implementation FrameWindow
- (NSWindowStyleMask)styleMask {
    return super.styleMask | (self.testingFullScreen ? NSWindowStyleMaskFullScreen : 0);
}
@end

static void checkFullScreenFrame(void) {
    FrameWindow *window = [[FrameWindow alloc] initWithContentRect:NSMakeRect(50, 50, 500, 350)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    windows[@14] = window;
    observeFrames();
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    NSRect normal = window.frame;
    [center postNotificationName:NSWindowWillEnterFullScreenNotification object:window];
    [window setFrame:NSMakeRect(0, 0, 800, 600) display:NO];
    window.testingFullScreen = YES;
    [center postNotificationName:NSWindowDidEnterFullScreenNotification object:window];
    [center postNotificationName:NSWindowDidResizeNotification object:window];
    double frame[4];
    scratch_window_frame(14, frame);
    assert(NSEqualRects(normal, NSMakeRect(frame[0], frame[1], frame[2], frame[3])));
    window.testingFullScreen = NO;
    [center postNotificationName:NSWindowDidExitFullScreenNotification object:window];
    assert(!objc_getAssociatedObject(window, &normalFrameKey));
    scratch_window_frame(14, frame);
    assert(NSEqualRects(window.frame, NSMakeRect(frame[0], frame[1], frame[2], frame[3])));
    scratch_window_gone(14);
}

// Exercise dispatch even when validation is bypassed or went stale.
static void check(NSInteger tag, NSNumber *rule, uint64_t expected) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Test" action:@selector(scratchBloodMenu:) keyEquivalent:@""];
    item.tag = tag;
    item.representedObject = rule;
    item.target = menuTarget;
    assert([menuTarget validateMenuItem:item] == (expected != 0));
    count = delivery = 0;
    [menuTarget scratchBloodMenu:item];
    assert(delivery == expected && count == (expected != 0));
}

// Stands in for the menu bar icon, so that none shows up while this runs.
@interface TestStatus : NSObject
@property (strong) NSMenu *menu;
@property (strong) NSButton *button;
@end
@implementation TestStatus
@end

// The floating Scratchpad, never on screen. Window 13 is in front.
static void checkPad(void) {
    panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(90000, 90000, 560, 430)
        styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskFullSizeContentView backing:NSBackingStoreBuffered defer:YES];
    panel.releasedWhenClosed = NO;
    [NSWindow removeFrameUsingName:@"Scratchpad"];
    scratch_pad_add(40);
    assert(pad == panel && !pad.canHide && !pad.hidesOnDeactivate && (pad.styleMask & NSWindowStyleMaskResizable));
    assert(pad.styleMask & NSWindowStyleMaskNonactivatingPanel);
    assert(pad.contentMaxSize.height > 574);
    assert(!hostFor(pad) && scratch_pad_state() == 0);
    scratch_pad_place();
    if (NSScreen.screens.count) {
        BOOL inside = NO;
        for (NSScreen *screen in NSScreen.screens) if (NSContainsRect(screen.visibleFrame, pad.frame)) inside = YES;
        assert(inside);
        NSRect placed = pad.frame;
        scratch_pad_place();
        assert(NSEqualRects(placed, pad.frame));
    }
    // With the keyboard in the pad, the menu bar must not edit the note behind.
    scratch_menu_flags(3);
    key = pad;
    assert(scratch_pad_state() == 2 && scratch_window_key() == 0);
    check(119, @3, 0);
    check(1001, @1, 13); // From the icon's menu it still means the front window.
    check(2028, @1, 13);
    check(108, @1, 40);
    assert(sent == 'w');
    delivery = 0;
    editPaste(pad.contentView, NULL, nil);
    assert(delivery == 40 && sent == 'v');
    key = windowFor(13);
    delivery = 0;
    editPaste(pad.contentView, NULL, nil);
    assert(delivery == 0);
    // The icon: a click is Show Scratchpad and its menu is kept.
    TestStatus *status = [TestStatus new];
    status.button = [NSButton new];
    status.menu = [NSMenu new];
    [status.menu addItemWithTitle:@"Quick Capture" action:nil keyEquivalent:@""];
    NSMenu *menu = status.menu;
    for (int n = 0; n < 2; n++) assert(scratch_status_click((uint64_t)(__bridge void *)status, 2028, (const uint8_t *)"Tip", 3) == (uint64_t)(__bridge void *)menu);
    assert(!status.menu && menu.numberOfItems == 2 && menu.itemArray[0].tag == 2028 && [status.button.toolTip isEqualToString:@"Tip"]);
    delivery = 0;
    [status.button.target performSelector:@selector(click:) withObject:status.button];
    assert(delivery == 13 && sent == 2028);
    [NSWindow removeFrameUsingName:@"Scratchpad"];
}

int main(void) {
    @autoreleasepool {
        [TestApplication sharedApplication];
        scratch_menu_target();
        windows = [@{@12: fixture(), @13: fixture()} mutableCopy];
        checkFullScreenFrame();
        scratch_window_front(12);
        scratch_menu_flags(3);
        key = windowFor(12);
        check(119, @3, 12);
        check(119, @7, 0);
        key = windowFor(13);
        check(119, @3, 0);
        check(2200, @1, 0);
        editCut(windowFor(12).contentView, NULL, nil);
        assert(!count);
        scratch_window_front(13);
        check(119, @3, 0);
        scratch_menu_flags(3);
        check(119, @3, 13);
        key = fixture();
        check(119, @3, 0);
        NSMenuItem *drop = [[NSMenuItem alloc] initWithTitle:@"Delete Block" action:@selector(scratchBloodMenu:) keyEquivalent:@"w"];
        drop.tag = 119;
        setKey(drop, @"w", NSEventModifierFlagCommand);
        assert(!panelInFront(drop));
        keyPass = YES;
        assert(panelInFront(drop) == key);
        keyPass = NO;
        assert(![menuTarget validateMenuItem:drop]);
        check(2001, @(kOwnKey), 13);
        modal = key;
        check(160, nil, 0);
        check(2001, @(kOwnKey), 0);
        check(108, @1, 0);
        modal = key = nil;
        check(119, @3, 0);
        checkPad();
        key = nil;
        scratch_menu_flags(kParked | 1);
        check(101, @1, 13);
        check(2100, @1, 13);
        check(103, @1, 0);
        check(2200, @1, 0);
        scratch_window_gone(13);
        check(160, nil, 0);
    }
}
