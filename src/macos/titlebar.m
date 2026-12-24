#import <Cocoa/Cocoa.h>

// Native window and event queue from Blood UI's macOS host.
extern void *blood_mac_nswindow(uint64_t host);
extern uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b);

// The transparent Metal surface extends under the system title bar. Give
// AppKit a non-draggable hit target there, then hand it only empty presses.
@interface ScratchTitleBar : NSView
@property(nonatomic) uint64_t host;
@property(nonatomic) NSRect dragArea;
@property(nonatomic) BOOL movingWindow;
@property(nonatomic) NSPoint grab;
@end

@implementation ScratchTitleBar
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)mouseDown:(NSEvent *)event {
    self.movingWindow = NO;
    NSPoint pt = [self.superview convertPoint:event.locationInWindow fromView:nil];
    NSEventModifierFlags flags = event.modifierFlags;
    if (NSPointInRect(pt, self.dragArea) && !(flags & NSEventModifierFlagControl)) {
        if (self.window.styleMask & NSWindowStyleMaskFullScreen) return;
        if (event.clickCount == 1) {
            self.grab = event.locationInWindow;
            self.movingWindow = YES;
            [self.window performWindowDragWithEvent:event];
        } else if (event.clickCount == 2) {
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            NSString *action = [defaults stringForKey:@"AppleActionOnDoubleClick"];
            if ([action isEqualToString:@"None"]) return;
            if ([action isEqualToString:@"Minimize"] || (!action && [defaults boolForKey:@"AppleMiniaturizeOnDoubleClick"]))
                [self.window performMiniaturize:nil];
            else
                [self.window performZoom:nil];
        }
        return;
    }

    // Forward just the press. The host already queues drags and releases.
    // Calling super here would also let AppKit start moving the window.
    uint32_t mods = 0;
    if (flags & NSEventModifierFlagCommand) mods |= 1;
    if (flags & NSEventModifierFlagShift) mods |= 2;
    if (flags & NSEventModifierFlagOption) mods |= 4;
    if (flags & NSEventModifierFlagControl) mods |= 8;
    blood_ui_post_event(self.host, 4 /* EV_DOWN */, mods, lround(pt.x * 16), lround(pt.y * 16));
}

// WindowServer normally takes over the gesture. If it leaves the drag
// with the view, keep the original point under the pointer ourselves.
- (void)mouseDragged:(NSEvent *)event {
    if (!self.movingWindow) return;
    NSPoint cursor = [self.window convertPointToScreen:event.locationInWindow];
    [self.window setFrameOrigin:NSMakePoint(cursor.x - self.grab.x, cursor.y - self.grab.y)];
}

- (void)mouseUp:(NSEvent *)event {
    self.movingWindow = NO;
}
@end

// Install once before the first presentation. The surface owns the view for
// its lifetime. Keeping it inside the surface preserves Blood's drag routing.
void *scratch_titlebar(uint64_t host, float height) {
    NSWindow *window = (__bridge NSWindow *)blood_mac_nswindow(host);
    NSView *surface = window.contentView.subviews.lastObject;
    if (!surface.isFlipped) return NULL;
    // A transparent full-size title bar is draggable by WindowServer before
    // mouseDown: runs. Opt out on the window itself.
    // Only the empty region above calls performWindowDragWithEvent:.
    window.movable = NO;
    ScratchTitleBar *bar = [[ScratchTitleBar alloc] initWithFrame:NSMakeRect(0, 0, surface.bounds.size.width, height)];
    bar.host = host;
    bar.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    [surface addSubview:bar];
    return (__bridge void *)bar;
}

void scratch_titlebar_region(uint64_t handle, float x, float y, float w, float h) {
    ScratchTitleBar *bar = (__bridge ScratchTitleBar *)(void *)handle;
    bar.dragArea = NSMakeRect(x, y, MAX(0, w), h);
}
