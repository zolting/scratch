#include <stdint.h>
#ifdef __linux__
#include "presenter.h"
#include <string.h>

// Blood UI 0.0.22's Linux offscreen host. Keep the renderer and event
// queue in Blood UI, and give GTK sole ownership of the desktop surface.
extern uint64_t blood_linux_post_event(uint64_t, uint64_t, uint64_t, int64_t, int64_t);
extern uint64_t blood_linux_read_pixels(uint64_t, uint8_t *, uint64_t);
extern void blood_ui_set_logical_size(uint64_t, uint32_t, uint32_t);
extern uint64_t scratch_default_read(uint64_t, uint8_t *, uint64_t);
extern uint64_t scratch_default_write(uint64_t, const uint8_t *, uint64_t);

enum { TICK=1, RESIZE=2, MOTION, DOWN, UP, SCROLL, KEY, TEXT, QUIT=10, BLUR=12, FOCUS };
typedef struct {
    uint64_t host;
    GtkWidget *window, *area;
    GtkIMContext *im;
    Presenter *presenter;
    cairo_surface_t *surface;
    int width, height;
    float x, y, w, h;
    gboolean posted;
    guint tick;
    gint64 last_tick;
} Frame;

static Frame *active;

static void post(Frame *f, int kind, int mods, int a, int b) {
    if (blood_linux_post_event(f->host, kind, mods, a, b)) f->posted = TRUE;
}

static int modifiers(guint state) {
    return !!(state & GDK_CONTROL_MASK) | (!!(state & GDK_SHIFT_MASK) << 1) |
           (!!(state & GDK_MOD1_MASK) << 2) | (!!(state & GDK_SUPER_MASK) << 3);
}

static void commit(GtkIMContext *im, const char *text, Frame *f) {
    for (; *text; text = g_utf8_next_char(text))
        post(f, TEXT, 0, 0, g_utf8_get_char(text));
}

static int named(guint key) {
    switch (key) {
        case GDK_KEY_Tab: case GDK_KEY_ISO_Left_Tab: return 9;
        case GDK_KEY_KP_Enter: case GDK_KEY_Return: return 13;
        case GDK_KEY_Escape: return 27;
        case GDK_KEY_BackSpace: return 127;
        case GDK_KEY_space: return 32;
        case GDK_KEY_Up: return 0xf700;
        case GDK_KEY_Down: return 0xf701;
        case GDK_KEY_Left: return 0xf702;
        case GDK_KEY_Right: return 0xf703;
        case GDK_KEY_Delete: case GDK_KEY_KP_Delete: return 0xf728;
        case GDK_KEY_Home: case GDK_KEY_KP_Home: return 0xf729;
        case GDK_KEY_End: case GDK_KEY_KP_End: return 0xf72b;
        case GDK_KEY_Page_Up: case GDK_KEY_KP_Page_Up: return 0xf72c;
        case GDK_KEY_Page_Down: case GDK_KEY_KP_Page_Down: return 0xf72d;
        default: return key >= GDK_KEY_F1 && key <= GDK_KEY_F12 ? 0xf704 + key - GDK_KEY_F1 : 0;
    }
}

static gboolean key_event(GtkWidget *widget, GdkEventKey *e, Frame *f) {
    int mods = modifiers(e->state);
    int code = named(e->keyval);
    if (!(mods & 9) && gtk_im_context_filter_keypress(f->im, e)) return TRUE;
    if (e->type == GDK_KEY_RELEASE) return FALSE;
    if (!code && (mods & 9)) code = gdk_keyval_to_unicode(gdk_keyval_to_lower(e->keyval));
    if (code) post(f, KEY, mods, code, 0);
    return code != 0;
}

static void toggle(Frame *f) {
    GtkWindow *w = GTK_WINDOW(f->window);
    if (gtk_window_is_maximized(w)) gtk_window_unmaximize(w);
    else gtk_window_maximize(w);
}

static gboolean pointer_event(GtkWidget *widget, GdkEvent *event, Frame *f) {
    double x, y;
    guint state;
    if (!gdk_event_get_coords(event, &x, &y) || !gdk_event_get_state(event, &state)) return FALSE;
    int mods = modifiers(state);
    switch (event->type) {
        case GDK_MOTION_NOTIFY: post(f, MOTION, mods, x*16, y*16); break;
        case GDK_BUTTON_PRESS: case GDK_2BUTTON_PRESS: case GDK_BUTTON_RELEASE: {
            GdkEventButton *e = &event->button;
            if (e->button == 1 && x >= f->x && x < f->x+f->w && y >= f->y && y < f->y+f->h) {
                if (e->type == GDK_2BUTTON_PRESS) toggle(f);
                else if (e->type == GDK_BUTTON_PRESS)
                    gtk_window_begin_move_drag(GTK_WINDOW(f->window), 1, e->x_root, e->y_root, e->time);
                if (e->type != GDK_BUTTON_RELEASE) return TRUE;
            }
            if (e->type == GDK_2BUTTON_PRESS || e->button > 3) return FALSE;
            if (e->button == 3) mods |= 1<<16;
            if (e->button == 2) mods |= 2<<16;
            post(f, e->type == GDK_BUTTON_PRESS ? DOWN : UP, mods, x*16, y*16);
            break;
        }
        case GDK_SCROLL: {
            GdkEventScroll *e = &event->scroll;
            double dy = e->direction == GDK_SCROLL_SMOOTH ? -e->delta_y :
                        e->direction == GDK_SCROLL_UP ? 1 : e->direction == GDK_SCROLL_DOWN ? -1 : 0;
            if (dy) post(f, SCROLL, mods, 0, dy*24*16);
            break;
        }
        default: return FALSE;
    }
    return TRUE;
}

static gboolean window_event(GtkWidget *widget, GdkEvent *e, Frame *f) {
    if (e->type == GDK_DELETE) { post(f, QUIT, 0, 0, 0); return TRUE; }
    if (e->type == GDK_FOCUS_CHANGE) {
        if (e->focus_change.in) gtk_im_context_focus_in(f->im);
        else gtk_im_context_focus_out(f->im);
        post(f, e->focus_change.in ? FOCUS : BLUR, 0, 0, 0);
    }
    return FALSE;
}

static void allocate(GtkWidget *widget, GtkAllocation *a, Frame *f) {
    if (a->width == f->width && a->height == f->height) return;
    f->width = a->width;
    f->height = a->height;
    blood_ui_set_logical_size(f->host, f->width, f->height);
    post(f, RESIZE, 0, f->width*16, f->height*16);
}

static gboolean draw(GtkWidget *widget, cairo_t *cr, Frame *f) {
    if (!f->surface) return FALSE;
    int w = f->width, h = f->height;
    if (rounded_window(f->window)) {
        cairo_arc(cr, w-10, 10, 10, -G_PI_2, 0);
        cairo_arc(cr, w-10, h-10, 10, 0, G_PI_2);
        cairo_arc(cr, 10, h-10, 10, G_PI_2, G_PI);
        cairo_arc(cr, 10, 10, 10, G_PI, 3*G_PI_2);
        cairo_clip(cr);
    }
    cairo_scale(cr, (double)w/cairo_image_surface_get_width(f->surface),
                    (double)h/cairo_image_surface_get_height(f->surface));
    cairo_set_source_surface(cr, f->surface, 0, 0);
    cairo_paint(cr);
    return TRUE;
}

static gboolean post_tick(gpointer data) {
    Frame *f = data;
    f->last_tick = g_get_monotonic_time();
    post(f, TICK, 0, 0, 0);
    return G_SOURCE_CONTINUE;
}

static uint64_t present(Frame *f, gboolean animate) {
    if (f->presenter) {
        if (presenter_submit(f->presenter, animate ? post_tick : NULL, f)) return 1;
        presenter_close(f->presenter);
        f->presenter = NULL;
    }
    if (!f->surface) g_message("Scratch presentation: Cairo readback");
    uint64_t size = blood_linux_read_pixels(f->host, NULL, 0);
    int w = size >> 32, h = (uint32_t)size;
    if (w <= 0 || h <= 0) return 0;
    if (!f->surface || cairo_image_surface_get_width(f->surface) != w ||
                       cairo_image_surface_get_height(f->surface) != h) {
        if (f->surface) cairo_surface_destroy(f->surface);
        f->surface = cairo_image_surface_create(CAIRO_FORMAT_RGB24, w, h);
        if (cairo_surface_status(f->surface) != CAIRO_STATUS_SUCCESS) return 0;
    }
    cairo_surface_flush(f->surface);
    if (!blood_linux_read_pixels(f->host, cairo_image_surface_get_data(f->surface), (uint64_t)w*h*4)) return 0;
    cairo_surface_mark_dirty(f->surface);
    gtk_widget_queue_draw(f->area);
    return 1;
}

void scratch_decorate(uint64_t handle, uint64_t decorated) {
    Frame *f = (Frame *)handle;
    GtkStyleContext *style = gtk_widget_get_style_context(f->window);
    if (decorated) gtk_style_context_remove_class(style, "flat-frame");
    else gtk_style_context_add_class(style, "flat-frame");
    gtk_window_set_decorated(GTK_WINDOW(f->window), decorated != 0);
    gtk_widget_queue_draw(f->window);
}

uint64_t scratch_open(uint64_t host, uint64_t width, uint64_t height, uint64_t decorated) {
    Frame *f = g_new0(Frame, 1);
    f->host = host;
    f->window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    GtkWindow *win = GTK_WINDOW(f->window);
    gtk_window_set_title(win, "Scratch");
    gtk_window_set_icon_name(win, "scratch-blood");
    gtk_window_set_default_size(win, width, height);
    // An empty title widget opts into GTK's CSD resize margins and shadow.
    GtkWidget *title = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_no_show_all(title, TRUE);
    gtk_window_set_titlebar(win, title);
    GdkScreen *screen = gtk_widget_get_screen(f->window);
    GdkVisual *visual = gdk_screen_get_rgba_visual(screen);
    if (visual) gtk_widget_set_visual(f->window, visual);
    GtkCssProvider *css = gtk_css_provider_new();
    gtk_css_provider_load_from_data(css,
        "window.scratch { background: transparent; }"
        "window.scratch decoration { border-radius: 10px; box-shadow: 0 5px 18px rgba(0,0,0,0.38), 0 0 0 1px rgba(0,0,0,0.6); }"
        "window.scratch.flat-frame decoration { padding: 0; margin: 0; border: none; border-radius: 0; box-shadow: none; }"
        "window.scratch.maximized decoration, window.scratch.tiled decoration { border-radius: 0; box-shadow: none; }", -1, NULL);
    gtk_style_context_add_class(gtk_widget_get_style_context(f->window), "scratch");
    gtk_style_context_add_provider_for_screen(screen, GTK_STYLE_PROVIDER(css), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    g_object_unref(css);
    f->area = gtk_drawing_area_new();
    gtk_widget_set_size_request(f->area, 480, 320);
    gtk_container_add(GTK_CONTAINER(win), f->area);
    gtk_widget_add_events(f->area, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK |
        GDK_POINTER_MOTION_MASK | GDK_SCROLL_MASK | GDK_SMOOTH_SCROLL_MASK);
    f->im = gtk_im_multicontext_new();
    gtk_im_context_set_use_preedit(f->im, FALSE);
    g_signal_connect(f->im, "commit", G_CALLBACK(commit), f);
    g_signal_connect(win, "event", G_CALLBACK(window_event), f);
    g_signal_connect(win, "key-press-event", G_CALLBACK(key_event), f);
    g_signal_connect(win, "key-release-event", G_CALLBACK(key_event), f);
    g_signal_connect(f->area, "event", G_CALLBACK(pointer_event), f);
    g_signal_connect(f->area, "size-allocate", G_CALLBACK(allocate), f);
    g_signal_connect(f->area, "draw", G_CALLBACK(draw), f);
    scratch_decorate((uint64_t)f, decorated);
    gtk_widget_realize(f->window);
    gtk_im_context_set_client_window(f->im, gtk_widget_get_window(f->window));
    gtk_widget_show_all(f->window);
    f->presenter = presenter_open(host, f->window, f->area);
    post(f, FOCUS, 0, 0, 0);
    active = f;
    return (uint64_t)f;
}

static gboolean timeout(gpointer done) {
    *(gboolean *)done = TRUE;
    return G_SOURCE_REMOVE;
}

// Cairo paints the GTK widget itself, so use GTK's own frame clock.
static gboolean frame_tick(GtkWidget *area, GdkFrameClock *clock, gpointer data) {
    return post_tick(data);
}

void scratch_pump(uint64_t handle, uint64_t wait_ms, uint64_t animate) {
    Frame *f = (Frame *)handle;
    if (!f) return;
    if (!animate) {
        if (f->presenter) presenter_stop(f->presenter);
        f->last_tick = 0;
    } else if (!f->last_tick) f->last_tick = g_get_monotonic_time();
    if (animate && !f->presenter && !f->tick) {
        f->tick = gtk_widget_add_tick_callback(f->area, frame_tick, f, NULL);
    }
    if (!animate && f->tick) {
        gtk_widget_remove_tick_callback(f->area, f->tick);
        f->tick = 0;
    }
    if (wait_ms && !f->posted && !g_main_context_pending(NULL)) {
        gboolean done = FALSE;
        guint id = g_timeout_add(wait_ms, timeout, &done);
        g_main_context_iteration(NULL, TRUE);
        if (!done) g_source_remove(id);
    }
    for (int i=0; i<32 && !f->posted && g_main_context_iteration(NULL, FALSE); i++) {}
    // Wayland can suspend callbacks for an occluded surface. Let pending
    // springs finish instead of leaving the app in its fast poll forever.
    if (animate && g_get_monotonic_time() - f->last_tick >= 50000)
        post_tick(f);
    f->posted = FALSE;
}

void scratch_drag_region(uint64_t handle, float x, float y, float w, float h) {
    Frame *f = (Frame *)handle;
    f->x = x; f->y = y; f->w = w; f->h = h;
}

uint64_t scratch_scale(void) {
    if (!g_get_prgname()) g_set_prgname("scratch-blood");
    if (!gtk_init_check(NULL, NULL)) return 0;
    GdkMonitor *monitor = gdk_display_get_monitor(gdk_display_get_default(), 0);
    return monitor ? gdk_monitor_get_scale_factor(monitor) : 1;
}

uint64_t scratch_recovery(const char *title, uint64_t tn, const char *detail, uint64_t dn, uint64_t restore) {
    if (!scratch_scale()) return 0;
    GtkWidget *dialog = gtk_message_dialog_new(NULL, GTK_DIALOG_MODAL, GTK_MESSAGE_WARNING,
        restore ? GTK_BUTTONS_CANCEL : GTK_BUTTONS_CLOSE, "%.*s", (int)tn, title);
    gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dialog), "%.*s", (int)dn, detail);
    if (restore) gtk_dialog_add_button(GTK_DIALOG(dialog), "Restore and Keep Original", GTK_RESPONSE_ACCEPT);
    int response = gtk_dialog_run(GTK_DIALOG(dialog));
    gtk_widget_destroy(dialog);
    return restore && response == GTK_RESPONSE_ACCEPT;
}

void scratch_control(uint64_t handle, uint64_t action) {
    Frame *f = (Frame *)handle;
    if (action == 1) gtk_window_iconify(GTK_WINDOW(f->window));
    if (action == 2) toggle(f);
}

uint64_t scratch_present(uint64_t handle, uint64_t elapsed_us, uint64_t animate) {
    Frame *f = (Frame *)handle;
    // Blood returns zero if the command buffer was not submitted. Discard
    // any acquired image and ask for a fresh draw without the post-pass.
    if (!elapsed_us && f->presenter) {
        presenter_close(f->presenter);
        f->presenter = NULL;
        return 2;
    }
    return present(f, animate != 0);
}

void scratch_close(uint64_t handle) {
    Frame *f = (Frame *)handle;
    if (f->presenter) presenter_close(f->presenter);
    gtk_im_context_set_client_window(f->im, NULL);
    gtk_widget_destroy(f->window);
    g_object_unref(f->im);
    if (f->surface) cairo_surface_destroy(f->surface);
    g_free(f);
    active = NULL;
}

void scratch_cursor(uint64_t handle, uint64_t kind) {
    Frame *f = (Frame *)handle;
    const char *names[] = {"default", "pointer", "text", "ew-resize", "ns-resize"};
    if (kind >= G_N_ELEMENTS(names)) return;
    GdkCursor *cursor = gdk_cursor_new_from_name(gdk_display_get_default(), names[kind]);
    gdk_window_set_cursor(gtk_widget_get_window(f->area), cursor);
    if (cursor) g_object_unref(cursor);
}

uint64_t blood_ui_clipboard_read(uint64_t host, uint8_t *out, uint64_t cap) {
    if (!active || active->host != host) return scratch_default_read(host, out, cap);
    char *text = gtk_clipboard_wait_for_text(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD));
    if (!text) return 0;
    size_t len = strlen(text);
    if (out && cap >= len) memcpy(out, text, len);
    g_free(text);
    return len;
}

uint64_t blood_ui_clipboard_write(uint64_t host, const uint8_t *text, uint64_t len) {
    if (!active || active->host != host) return scratch_default_write(host, text, len);
    if (len > 4*1024*1024 || !text || !g_utf8_validate((const char *)text, len, NULL)) return 0;
    gtk_clipboard_set_text(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), (const char *)text, len);
    return 1;
}
#else
void scratch_drag_region(uint64_t handle, float x, float y, float w, float h) {}
void scratch_pump(uint64_t handle, uint64_t wait_ms, uint64_t animate) {}
uint64_t scratch_scale(void) { return 0; }
uint64_t scratch_open(uint64_t host, uint64_t width, uint64_t height, uint64_t decorated) { return 0; }
void scratch_decorate(uint64_t handle, uint64_t decorated) {}
void scratch_close(uint64_t handle) {}
void scratch_control(uint64_t handle, uint64_t action) {}
void scratch_cursor(uint64_t handle, uint64_t kind) {}
uint64_t scratch_present(uint64_t handle, uint64_t elapsed_us, uint64_t animate) { return 0; }
uint64_t scratch_recovery(const char *title, uint64_t tn, const char *detail, uint64_t dn, uint64_t restore) { return 0; }
#endif
