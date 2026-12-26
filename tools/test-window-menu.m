// Standalone AppKit checks. No user input, application menus or library needed.
#import "../src/macos/windows.m"

static NSWindow *key, *modal;
static uint64_t delivery, count;

@interface TestApplication : NSApplication
@end
@implementation TestApplication
- (NSWindow *)keyWindow { return key; }
- (NSWindow *)modalWindow { return modal; }
@end

void *blood_mac_nswindow(uint64_t host) { return NULL; }
uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b) {
    count++;
    delivery = host;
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
        check(2001, @(kOwnKey), 13);
        modal = key;
        check(160, nil, 0);
        check(2001, @(kOwnKey), 0);
        check(108, @1, 0);
        modal = key = nil;
        check(119, @3, 0);
        scratch_menu_flags(kParked | 1);
        check(101, @1, 13);
        check(2100, @1, 13);
        check(103, @1, 0);
        check(2200, @1, 0);
        scratch_window_gone(13);
        check(160, nil, 0);
    }
}
