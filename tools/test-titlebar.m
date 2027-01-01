// Standalone AppKit test. See docs/macos-windows.md for the build command.
// The system can start a drag without ever sending mouseUp to the initiating view.
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#import "../src/macos/titlebar.m"

static NSWindow *window;
static NSEvent *originalPress;
static int handoffs, presses, zooms, originWrites;

void *blood_mac_nswindow(uint64_t host) { return (__bridge void *)window; }

uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b) {
    assert(host == 1 && kind == 4);
    presses++;
    return 0;
}

@interface TestSurface : NSView
@end
@implementation TestSurface
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)isFlipped { return YES; }
@end

@interface TestWindow : NSWindow
@end
@implementation TestWindow
- (void)performWindowDragWithEvent:(NSEvent *)event {
    assert(event == originalPress && self.isMovable);
    handoffs++;
}
- (void)setFrameOrigin:(NSPoint)origin {
    originWrites++;
    [super setFrameOrigin:origin];
}
- (void)performZoom:(id)sender { zooms++; }
@end

// Only replace these in the test process. Never sample or move the real mouse.
static NSUInteger held(id obj, SEL cmd) { return 1; }
static NSPoint cursor(id obj, SEL cmd) { return NSMakePoint(700, 740); }

static NSEvent *mouse(NSEventType type, CGFloat x, NSInteger clicks, NSEventModifierFlags flags) {
    NSPoint p = NSMakePoint(x, window.frame.size.height - 15);
    return [NSEvent mouseEventWithType:type location:p modifierFlags:flags timestamp:1
                         windowNumber:window.windowNumber context:nil eventNumber:11 clickCount:clicks pressure:1];
}

static void checkButtons(ScratchTitleBar *bar, NSRect original[3]) {
    NSView *frame = window.contentView.superview;
    for (int i = 0; i < 3; i++) {
        NSButton *button = [window standardWindowButton:i];
        NSRect r = [button convertRect:button.bounds toView:bar];
        assert(NSMinX(r) == NSMinX(original[i]) && NSEqualSizes(r.size, original[i].size));
        // This stub has no Blood host. The drag overlay must leave the
        // system frames alone. bui_window_tests checks host positioning.
        assert(fabs(NSMidY(r) - NSMidY(original[i])) < 0.01);
        assert(NSContainsRect(button.superview.bounds, button.frame));
        NSPoint center = [bar convertPoint:NSMakePoint(NSMidX(r), NSMidY(r)) toView:nil];
        assert([frame hitTest:center] == button);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView;
        window = [[TestWindow alloc] initWithContentRect:NSMakeRect(100, 300, 800, 500)
                                              styleMask:style backing:NSBackingStoreBuffered defer:NO];
        window.titlebarAppearsTransparent = YES;
        window.titleVisibility = NSWindowTitleHidden;
        window.toolbarStyle = NSWindowToolbarStyleUnifiedCompact;
        NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:@"blood.unified"];
        toolbar.displayMode = NSToolbarDisplayModeIconOnly;
        window.toolbar = toolbar;
        TestSurface *surface = [[TestSurface alloc] initWithFrame:window.contentView.bounds];
        surface.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [window.contentView addSubview:surface];
        NSRect original[3];
        for (int i = 0; i < 3; i++) {
            NSButton *button = [window standardWindowButton:i];
            original[i] = [button convertRect:button.bounds toView:surface];
        }
        void *handle = scratch_titlebar(1, 44);
        ScratchTitleBar *bar = (__bridge ScratchTitleBar *)handle;
        checkButtons(bar, original);
        assert([window makeFirstResponder:bar.superview]);
        assert(NSEqualRects(bar.leftControls.frame, bar.bounds));
        scratch_titlebar_region((uint64_t)handle, 450, 0, 200, 44);
        assert(NSMaxX(bar.leftControls.frame) == 450 && NSMinX(bar.rightControls.frame) == 650);
        assert([bar hitTest:NSMakePoint(140, 15)] == bar);
        method_setImplementation(class_getClassMethod(NSEvent.class, @selector(mouseLocation)), (IMP)cursor);
        method_setImplementation(class_getClassMethod(NSEvent.class, @selector(pressedMouseButtons)), (IMP)held);
        [NSUserDefaults.standardUserDefaults setVolatileDomain:@{@"AppleActionOnDoubleClick": @"Maximize"}
                                                       forName:NSArgumentDomain];

        originalPress = mouse(NSEventTypeLeftMouseDown, 500, 1, 0);
        [bar mouseDown:originalPress];
        assert(handoffs == 1 && window.isMovable && presses == 0);
        NSEvent *queued = mouse(NSEventTypeLeftMouseDragged, 530, 1, 0);
        originWrites = 0;
        for (int i = 0; i < 1200; i++) {
            // Simulate a frame already placed by WindowServer, then deliver a late event.
            NSRect frame = NSMakeRect(120 + round(55 * sin(i / 5.0)), 280 + round(70 * cos(i / 9.0)), 800, 500);
            [window setFrame:frame display:NO];
            [bar mouseDragged:queued];
        }
        assert(originWrites == 0);

        // The next tab must work even without an intervening release.
        window.alphaValue = 0;
        window.tabbingMode = NSWindowTabbingModeDisallowed;
        [window orderBack:nil];
        [window displayIfNeeded];
        checkButtons(bar, original);
        for (NSInteger i = 0; i < 16; i++) {
            [window setFrame:NSMakeRect(100, 300, 480 + i * 60, 400 + i * 8) display:YES];
            window.title = [NSString stringWithFormat:@"Note %ld", (long)i];
            window.appearance = [NSAppearance appearanceNamed:i % 2 ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
            [window.contentView.superview layoutSubtreeIfNeeded];
            [window update];
            [window displayIfNeeded];
            checkButtons(bar, original);
        }
        [window setFrame:NSMakeRect(100, 300, 800, 500) display:YES];
        scratch_titlebar_region((uint64_t)handle, 450, 0, 200, 44);
        checkButtons(bar, original);
        [window sendEvent:mouse(NSEventTypeLeftMouseDown, 140, 1, 0)];
        [bar mouseDragged:queued];
        [bar mouseDown:mouse(NSEventTypeLeftMouseDown, 500, 1, NSEventModifierFlagControl)];
        [bar mouseDown:mouse(NSEventTypeLeftMouseDown, 500, 2, 0)];
        assert(window.isMovable && presses == 2 && handoffs == 1 && zooms == 1 && originWrites == 0);
        assert(window.firstResponder == bar.superview);
        [bar setFrameSize:NSMakeSize(600, 44)];
        assert(NSIsEmptyRect(bar.dragArea) && NSEqualRects(bar.leftControls.frame, bar.bounds));
        scratch_titlebar_region((uint64_t)handle, 350.5, 0, 150, 44);
        assert(NSMaxX(bar.leftControls.frame) == 351 && NSMinX(bar.rightControls.frame) == 500);
        scratch_titlebar_region((uint64_t)handle, 0, 0, 0, 0);
        assert(NSEqualRects(bar.leftControls.frame, bar.bounds));
    }
}
