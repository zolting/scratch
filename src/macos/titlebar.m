#import <Cocoa/Cocoa.h>

// Native window and event queue from Blood UI's macOS host.
extern void *blood_mac_nswindow(uint64_t host);
extern uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b);

// AppKit excludes interactive views in a transparent title bar from native
// window drags. Let the bar receive the actual clicks so the editor keeps
// first responder, including while composing text.
@interface ScratchTitleControls : NSView
@end
@implementation ScratchTitleControls
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (void)mouseDown:(NSEvent *)event { [self.superview mouseDown:event]; }
@end

@interface ScratchTitleBar : NSView
@property(nonatomic) uint64_t host;
@property(nonatomic) NSRect dragArea;
@property(nonatomic) ScratchTitleControls *leftControls, *rightControls;
@end

@implementation ScratchTitleBar
- (BOOL)isFlipped { return YES; }

- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _leftControls = [[ScratchTitleControls alloc] initWithFrame:self.bounds];
        _rightControls = [[ScratchTitleControls alloc] initWithFrame:NSZeroRect];
        [self addSubview:_leftControls];
        [self addSubview:_rightControls];
    }
    return self;
}

// AppKit lays the traffic lights out in its own shorter title bar. Move
// only their vertical centers, keeping the system buttons and hit targets.
- (void)alignWindowButtons:(NSNotification *)note {
    NSWindow *window = self.window;
    if (!window || (window.styleMask & NSWindowStyleMaskFullScreen)) return;
    for (NSWindowButton kind = NSWindowCloseButton; kind <= NSWindowZoomButton; kind++) {
        NSButton *button = [window standardWindowButton:kind];
        NSView *parent = button.superview;
        if (!parent || button.window != window) continue;
        NSRect frame = button.frame;
        CGFloat center = [self convertPoint:NSMakePoint(0, NSMidY(self.bounds)) toView:parent].y;
        if (fabs(center - NSMidY(frame)) < 0.01) continue;
        frame.origin.y = center - NSHeight(frame) / 2;
        if (NSContainsRect(parent.bounds, frame)) [button setFrameOrigin:frame.origin];
    }
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSNotificationName name in @[NSWindowDidResizeNotification, NSWindowDidUpdateNotification,
                                     NSWindowDidExitFullScreenNotification]) {
        [center removeObserver:self name:name object:nil];
        if (self.window) [center addObserver:self selector:@selector(alignWindowButtons:) name:name object:self.window];
    }
    [self alignWindowButtons:nil];
}

- (void)resizeSubviewsWithOldSize:(NSSize)size {
    // A resized tab strip is interactive until its new layout arrives.
    _dragArea = NSZeroRect;
    self.leftControls.frame = self.bounds;
    self.rightControls.frame = NSZeroRect;
}

- (void)setDragArea:(NSRect)area {
    area = NSIntersectionRect(area, self.bounds);
    if (NSEqualRects(_dragArea, area)) return;
    _dragArea = area;
    CGFloat width = NSWidth(self.bounds), height = NSHeight(self.bounds);
    CGFloat left = width, right = width;
    if (NSHeight(area) == height) {
        left = ceil(NSMinX(area));
        right = MAX(left, floor(NSMaxX(area)));
    }
    self.leftControls.frame = NSMakeRect(0, 0, left, height);
    self.rightControls.frame = NSMakeRect(right, 0, width - right, height);
}

- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)mouseDown:(NSEvent *)event {
    NSPoint pt = [self.superview convertPoint:event.locationInWindow fromView:nil];
    NSEventModifierFlags flags = event.modifierFlags;
    if (NSPointInRect(pt, self.dragArea) && !(flags & NSEventModifierFlagControl)) {
        if (self.window.styleMask & NSWindowStyleMaskFullScreen) return;
        if (event.clickCount == 1) {
            // Also cover the part of the header below the system title bar.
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
@end

// Install once before the first presentation. The surface owns the view for
// its lifetime. Keeping it inside the surface preserves Blood's drag routing.
void *scratch_titlebar(uint64_t host, float height) {
    NSWindow *window = (__bridge NSWindow *)blood_mac_nswindow(host);
    NSView *surface = window.contentView.subviews.lastObject;
    if (!surface.isFlipped) return NULL;
    // The plain title bar can be too short to fit a button at the header
    // midpoint. Compact toolbar margins still fit the reserved leading space.
    if (window.toolbar) window.toolbarStyle = NSWindowToolbarStyleUnifiedCompact;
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
