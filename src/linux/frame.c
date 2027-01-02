#include <stdint.h>
#ifdef __linux__
#include "presenter.h"
#include <math.h>
#include <string.h>
#include <gdk/gdkwayland.h>

// Blood UI's Linux offscreen host. Keep the renderer and event
// queue in Blood UI, and give GTK sole ownership of the desktop surface.
extern uint64_t blood_linux_post_event(uint64_t, uint64_t, uint64_t, int64_t, int64_t);
extern uint64_t blood_linux_read_pixels(uint64_t, uint8_t *, uint64_t);
extern void blood_ui_set_logical_size(uint64_t, uint32_t, uint32_t);
extern uint64_t scratch_default_read(uint64_t, uint8_t *, uint64_t);
extern uint64_t scratch_default_write(uint64_t, const uint8_t *, uint64_t);

enum { TICK=1, RESIZE=2, MOTION, DOWN, UP, SCROLL, KEY, TEXT, MENU, QUIT=10, BLUR=12, FOCUS };
typedef struct {
    uint64_t host;
    GtkWidget *window, *area;
    GtkIMContext *im;
    Presenter *presenter;
    cairo_surface_t *surface;
    int width, height;
    float bar_top, bar_bottom;
    GArray *header_hits;
    GtkEventController *scroll;
    int scroll_mods;
    double unit_x, unit_y;
    double scroll_x, scroll_y;
    int normal_w, normal_h;
    GdkEvent *motion, *trigger;
    GtkWidget *menu;
    guint tick;
    gint64 last_tick;
} Frame;

// GTK has one main context. A callback can wake any host, including
// one other than the window currently being drawn.
static GSList *frames;
static gboolean posted, continuous_pending;
static uint64_t revision;

// AppKit clipboard and print actions are only offered on macOS.
uint64_t scratch_books(uint64_t host, uint64_t base, uint64_t action, uint64_t arg, uint64_t ticket) {
    (void)host; (void)base; (void)action; (void)arg; (void)ticket;
    return 0;
}

uint64_t scratch_markdown_share(uint64_t kind, uint64_t title, uint64_t body, uint64_t html, uint64_t path, uint64_t board) {
    (void)kind; (void)title; (void)body; (void)html; (void)path; (void)board;
    return 0;
}

static Frame *lookup(uint64_t host) {
    for (GSList *it = frames; it; it = it->next) {
        Frame *f = it->data;
        if (f->host == host) return f;
    }
    return NULL;
}

void scratch_record_keys(uint64_t host) { (void)host; }
void scratch_key_labels(uint32_t *labels) { (void)labels; }
uint32_t scratch_key_reserved(uint32_t code, uint32_t mods) { (void)code; (void)mods; return 0; }

uint64_t scratch_window_key(void) {
    for (GSList *it = frames; it; it = it->next) {
        Frame *f = it->data;
        if (gtk_window_is_active(GTK_WINDOW(f->window))) return f->host;
    }
    return 0;
}

uint64_t scratch_window_revision(void) { return revision; }

uint64_t scratch_window_shown(uint64_t host) {
    Frame *f = lookup(host);
    if (!f || !gtk_widget_get_visible(f->window)) return 0;
    return gdk_window_get_state(gtk_widget_get_window(f->window)) & GDK_WINDOW_STATE_ICONIFIED ? 3 : 1;
}

void scratch_window_restore(uint64_t host) {
    Frame *f = lookup(host);
    if (f) gtk_window_present(GTK_WINDOW(f->window));
}

// Persist logical sizes. Only X11 has a global coordinate space. On
// Wayland the compositor decides where each top-level belongs.
void scratch_window_frame(uint64_t host, double *out) {
    Frame *f = lookup(host);
    if (!f) return;
    int x = 0, y = 0;
    if (!GDK_IS_WAYLAND_DISPLAY(gtk_widget_get_display(f->window)))
        gtk_window_get_position(GTK_WINDOW(f->window), &x, &y);
    out[0] = x; out[1] = y; out[2] = f->normal_w; out[3] = f->normal_h;
}

void scratch_window_place(uint64_t host, double x, double y, double w, double h) {
    Frame *f = lookup(host);
    if (!f) return;
    gtk_window_resize(GTK_WINDOW(f->window), CLAMP(w,480,16384), CLAMP(h,320,16384));
    if (!GDK_IS_WAYLAND_DISPLAY(gtk_widget_get_display(f->window)))
        gtk_window_move(GTK_WINDOW(f->window), CLAMP(x,-65536,65536), CLAMP(y,-65536,65536));
}

void scratch_gtk_title(uint64_t handle, const char *title, uint64_t n) {
    Frame *f = (Frame *)handle;
    char *str = g_strndup(title, n);
    gtk_window_set_title(GTK_WINDOW(f->window), str);
    g_free(str);
}

static void post(Frame *f, int kind, int mods, int a, int b) {
    if (!blood_linux_post_event(f->host, kind, mods, a, b)) return;
    if (kind == SCROLL || kind == TICK || kind == MOTION) continuous_pending = TRUE;
    else posted = TRUE;
}

// One drag per application. GTK negotiates a private target, but we never
// supply selection data. Blood owns the tab until it consumes the release.
enum { OUTSIDE, HOVER, DROP, DETACH, CANCEL };
static struct {
    uint64_t source, target;
    int state, x, y;
    GdkDragContext *context;
} tab;
static GtkTargetEntry tab_target = {"application/x-scratch-tab", GTK_TARGET_SAME_APP, 0};

static gboolean drag_motion(GtkWidget *area, GdkDragContext *ctx, int x, int y, guint time, Frame *f) {
    Frame *source = lookup(tab.source);
    if (!source || tab.state > HOVER || gtk_drag_get_source_widget(ctx) != source->area ||
        gtk_drag_dest_find_target(area, ctx, NULL) == GDK_NONE) return FALSE;
    tab.target = f->host;
    tab.x = x;
    tab.y = y;
    tab.state = HOVER;
    gdk_drag_status(ctx, GDK_ACTION_MOVE, time);
    posted = TRUE;
    return TRUE;
}

static void drag_leave(GtkWidget *area, GdkDragContext *ctx, guint time, Frame *f) {
    if (tab.state == HOVER && tab.target == f->host) {
        tab.state = OUTSIDE;
        posted = TRUE;
    }
}

static gboolean drag_drop(GtkWidget *area, GdkDragContext *ctx, int x, int y, guint time, Frame *f) {
    if (!drag_motion(area, ctx, x, y, time, f)) return FALSE;
    tab.state = DROP;
    gtk_drag_finish(ctx, TRUE, FALSE, time);
    return TRUE;
}

static gboolean drag_failed(GtkWidget *area, GdkDragContext *ctx, GtkDragResult result, Frame *f) {
    if (tab.source != f->host) return FALSE;
    if (tab.state <= HOVER) tab.state = result == GTK_DRAG_RESULT_NO_TARGET ? DETACH : CANCEL;
    posted = TRUE;
    return TRUE;
}

static void drag_end(GtkWidget *area, GdkDragContext *ctx, Frame *f) {
    if (tab.source != f->host) return;
    if (tab.state <= HOVER) tab.state = CANCEL;
    tab.context = NULL;
    posted = TRUE;
}

uint64_t scratch_tab_drag(uint64_t host, const char *title, uint64_t len, double grab) {
    Frame *f = lookup(host);
    if (!f || !f->motion || tab.source) return 0;
    GtkTargetList *targets = gtk_target_list_new(&tab_target, 1);
    tab.source = host;
    tab.context = gtk_drag_begin_with_coordinates(f->area, targets, GDK_ACTION_MOVE, 1, f->motion, -1, -1);
    gtk_target_list_unref(targets);
    g_clear_pointer(&f->motion, gdk_event_free);
    if (!tab.context) { tab.source = 0; return 0; }
    char *text = g_strndup(title, len);
    GtkWidget *icon = gtk_label_new(text);
    g_free(text);
    gtk_label_set_ellipsize(GTK_LABEL(icon), PANGO_ELLIPSIZE_END);
    gtk_label_set_max_width_chars(GTK_LABEL(icon), 24);
    gtk_label_set_width_chars(GTK_LABEL(icon), 12);
    gtk_widget_set_size_request(icon, -1, 32);
    gtk_style_context_add_class(gtk_widget_get_style_context(icon), "scratch-tab");
    gtk_widget_show(icon);
    gtk_drag_set_icon_widget(tab.context, icon, CLAMP((int)grab, 0, 128), 16);
    return 1;
}

uint64_t scratch_tab_drop(uint64_t host, uint64_t *out) {
    if (tab.source != host) return CANCEL;
    int state = tab.state;
    out[0] = tab.target;
    out[1] = MAX(0, tab.x);
    out[2] = MAX(0, tab.y);
    if (state > HOVER) memset(&tab, 0, sizeof(tab));
    return state;
}

static void menu_action(GtkMenuItem *item, Frame *f) {
    int tag = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(item), "command"));
    int flags = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(item), "need"));
    post(f, MENU, 0, tag, flags);
}

void scratch_popup_row(uint64_t handle, const char *title, uint64_t tn, const char *key, uint64_t kn,
                       uint64_t tag, uint64_t need, uint64_t enabled) {
    Frame *f = (Frame *)handle;
    if (!f->menu) {
        f->menu = gtk_menu_new();
        gtk_menu_attach_to_widget(GTK_MENU(f->menu), f->area, NULL);
        g_signal_connect(f->menu, "destroy", G_CALLBACK(gtk_widget_destroyed), &f->menu);
        g_signal_connect(f->menu, "selection-done", G_CALLBACK(gtk_widget_destroy), NULL);
    }
    GtkWidget *row = tag ? gtk_menu_item_new() : gtk_separator_menu_item_new();
    if (tag) {
        GtkWidget *box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 36);
        GtkWidget *label = gtk_label_new(NULL);
        char *name = g_strndup(title, tn);
        gtk_label_set_text(GTK_LABEL(label), name);
        g_free(name);
        gtk_box_pack_start(GTK_BOX(box), label, FALSE, FALSE, 0);
        if (kn) {
            char *keys = g_strndup(key, kn);
            GtkWidget *hint = gtk_label_new(keys);
            g_free(keys);
            gtk_style_context_add_class(gtk_widget_get_style_context(hint), "dim-label");
            gtk_box_pack_end(GTK_BOX(box), hint, FALSE, FALSE, 0);
        }
        gtk_container_add(GTK_CONTAINER(row), box);
        gtk_widget_set_sensitive(row, enabled);
        g_object_set_data(G_OBJECT(row), "command", GINT_TO_POINTER((int)tag));
        g_object_set_data(G_OBJECT(row), "need", GINT_TO_POINTER((int)need));
        g_signal_connect(row, "activate", G_CALLBACK(menu_action), f);
    }
    gtk_menu_shell_append(GTK_MENU_SHELL(f->menu), row);
}

void scratch_popup(uint64_t handle, float x, float y) {
    Frame *f = (Frame *)handle;
    if (!f->menu) return;
    GdkRectangle rect = {x, y, 1, 1};
    gtk_widget_show_all(f->menu);
    gtk_menu_popup_at_rect(GTK_MENU(f->menu), gtk_widget_get_window(f->area), &rect,
                           GDK_GRAVITY_SOUTH_EAST, GDK_GRAVITY_NORTH_EAST, f->trigger);
    if (f->trigger && f->trigger->type == GDK_KEY_PRESS && f->menu)
        gtk_menu_shell_select_first(GTK_MENU_SHELL(f->menu), TRUE);
    g_clear_pointer(&f->trigger, gdk_event_free);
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
    // The input method has first refusal on Alt (including composition).
    // Forward unconsumed Alt chords for the Emacs word commands.
    if (!code && (mods & 13)) code = gdk_keyval_to_unicode(gdk_keyval_to_lower(e->keyval));
    if (code) post(f, KEY, mods, code, 0);
    return code != 0;
}

static void toggle(Frame *f) {
    GtkWindow *w = GTK_WINDOW(f->window);
    if (gtk_window_is_maximized(w)) gtk_window_unmaximize(w);
    else gtk_window_maximize(w);
}

static gboolean draggable(Frame *f, double x, double y) {
    if (y < f->bar_top || y >= f->bar_bottom) return FALSE;
    const float *hits = (const float *)f->header_hits->data;
    for (guint i = 0; i + 3 < f->header_hits->len; i += 4) {
        if (x >= hits[i] && y >= hits[i+1] && x < hits[i+2] && y < hits[i+3]) return FALSE;
    }
    return TRUE;
}

// Blood UI wheel flags from ui_host_abi.h. Only a real touchpad release
// starts a coast. A high-resolution mouse can also send smooth deltas.
enum { PRECISE = 1 << 22, TOUCH_CHANGED = 3 << 16, MOMENTUM_BEGAN = 2 << 19 };

// Same gain as Firefox on Ubuntu. A touchpad gesture should travel the
// same distance regardless of the window size.
static const double pan_unit = 40.0;

static void scroll_delta(Frame *f, int mods, double dx, double dy) {
    // Carry fractional sixteenths across samples, even near zero.
    f->scroll_x -= dx * 16;
    f->scroll_y -= dy * 16;
    int a = (int)f->scroll_x, b = (int)f->scroll_y;
    f->scroll_x -= a;
    f->scroll_y -= b;
    if (a || b) post(f, SCROLL, mods, a, b);
}

static void pan(GtkEventController *controller, double dx, double dy, Frame *f) {
    scroll_delta(f, f->scroll_mods | PRECISE | TOUCH_CHANGED, dx*pan_unit, dy*pan_unit);
}

static gboolean animations(Frame *f) {
    gboolean enabled = TRUE;
    g_object_get(gtk_widget_get_settings(f->area), "gtk-enable-animations", &enabled, NULL);
    return enabled;
}

static void coast(GtkEventController *controller, double vx, double vy, Frame *f) {
    if (!animations(f) || !isfinite(vx) || !isfinite(vy)) return;
    // GTK 3 reports GDK units per second. At GTK's friction of 4/s, the
    // integral of the release velocity is v/4. Bound timestamp outliers.
    double x = CLAMP(-vx * pan_unit / 4, -2*f->width, 2*f->width);
    double y = CLAMP(-vy * pan_unit / 4, -2*f->height, 2*f->height);
    if (fabs(x) >= 4 || fabs(y) >= 4)
        post(f, SCROLL, f->scroll_mods | PRECISE | MOMENTUM_BEGAN, x*16, y*16);
}

static gboolean pointer_event(GtkWidget *widget, GdkEvent *event, Frame *f) {
    double x, y;
    guint state;
    if (!gdk_event_get_coords(event, &x, &y) || !gdk_event_get_state(event, &state)) return FALSE;
    int mods = modifiers(state);
    switch (event->type) {
        case GDK_ENTER_NOTIFY: case GDK_LEAVE_NOTIFY:
            // Crossings during a grab must not move a selection or a dragged tab.
            if (tab.source || (state & GDK_BUTTON1_MASK) || event->crossing.mode != GDK_CROSSING_NORMAL)
                return FALSE;
            if (event->type == GDK_LEAVE_NOTIFY) x = y = -1;
            post(f, MOTION, mods, x*16, y*16);
            break;
        case GDK_MOTION_NOTIFY:
            if (tab.source) return TRUE;
            if ((state & GDK_BUTTON1_MASK) && !f->motion) {
                f->motion = gdk_event_copy(event);
            }
            post(f, MOTION, mods, x*16, y*16);
            break;
        case GDK_BUTTON_PRESS: case GDK_2BUTTON_PRESS: case GDK_BUTTON_RELEASE: {
            gtk_event_controller_reset(f->scroll);
            GdkEventButton *e = &event->button;
            if (e->button == 1) {
                g_clear_pointer(&f->motion, gdk_event_free);
                g_clear_pointer(&f->trigger, gdk_event_free);
                if (e->type == GDK_BUTTON_RELEASE) f->trigger = gdk_event_copy(event);
            }
            if (e->button == 1 && draggable(f, x, y)) {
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
            double dx = 0, dy = 0;
            if (gdk_event_get_scroll_deltas(event, &dx, &dy)) {
                GdkDevice *source = gdk_event_get_source_device(event);
                if (source && gdk_device_get_source(source) == GDK_SOURCE_TOUCHPAD) {
                    f->scroll_mods = mods;
                    gtk_event_controller_handle_event(f->scroll, event);
                    break;
                }
                // Wayland also reports wheel notches as smooth events.
                if (!source || gdk_device_get_source(source) != GDK_SOURCE_MOUSE ||
                    (fabs(dy) < 1 && fabs(dx) < 1)) mods |= PRECISE;
            } else {
                dx = (e->direction == GDK_SCROLL_RIGHT) - (e->direction == GDK_SCROLL_LEFT);
                dy = (e->direction == GDK_SCROLL_DOWN) - (e->direction == GDK_SCROLL_UP);
            }
            if (!animations(f)) mods |= PRECISE;
            gtk_event_controller_reset(f->scroll);
            scroll_delta(f, mods, dx*f->unit_x, dy*f->unit_y);
            break;
        }
        default: return FALSE;
    }
    return TRUE;
}

static gboolean window_event(GtkWidget *widget, GdkEvent *e, Frame *f) {
    if (e->type == GDK_CONFIGURE) revision++;
    // GtkWindow can consume F10 before key-press-event to focus a menubar.
    if (e->type == GDK_KEY_PRESS && e->key.keyval == GDK_KEY_F10 && !modifiers(e->key.state)) {
        g_clear_pointer(&f->trigger, gdk_event_free);
        f->trigger = gdk_event_copy(e);
        post(f, KEY, 0, named(e->key.keyval), 0);
        return TRUE;
    }
    if (e->type == GDK_DELETE) { post(f, QUIT, 0, 0, 0); return TRUE; }
    if (e->type == GDK_FOCUS_CHANGE) {
        if (e->focus_change.in) gtk_im_context_focus_in(f->im);
        else { gtk_event_controller_reset(f->scroll); gtk_im_context_focus_out(f->im); }
        post(f, e->focus_change.in ? FOCUS : BLUR, 0, 0, 0);
    }
    return FALSE;
}

static void allocate(GtkWidget *widget, GtkAllocation *a, Frame *f) {
    if (a->width == f->width && a->height == f->height) return;
    f->width = a->width;
    f->height = a->height;
    // GtkScrolledWindow's logical page step, independent of output scale.
    f->unit_x = pow(a->width, 2.0/3.0);
    f->unit_y = pow(a->height, 2.0/3.0);
    GdkWindow *win = gtk_widget_get_window(f->window);
    if (!win || !(gdk_window_get_state(win) & (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN | GDK_WINDOW_STATE_TILED))) {
        f->normal_w = f->width;
        f->normal_h = f->height;
        revision++;
    }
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
    f->header_hits = g_array_new(FALSE, FALSE, sizeof(float));
    f->host = host;
    f->normal_w = width; f->normal_h = height;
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
    gtk_style_context_add_class(gtk_widget_get_style_context(f->window), "scratch");
    if (!g_object_get_data(G_OBJECT(screen), "scratch-css")) {
        GtkCssProvider *css = gtk_css_provider_new();
        gtk_css_provider_load_from_data(css,
            ".scratch-tab { background: @theme_bg_color; color: @theme_fg_color; padding: 0 12px; border-radius: 9px; }"
            "window.scratch { background: transparent; }"
            "window.scratch decoration { border-radius: 10px; box-shadow: 0 5px 18px rgba(0,0,0,0.38), 0 0 0 1px rgba(0,0,0,0.6); }"
            "window.scratch.flat-frame decoration { padding: 0; margin: 0; border: none; border-radius: 0; box-shadow: none; }"
            "window.scratch.maximized decoration, window.scratch.tiled decoration { border-radius: 0; box-shadow: none; }", -1, NULL);
        gtk_style_context_add_provider_for_screen(screen, GTK_STYLE_PROVIDER(css), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
        g_object_set_data(G_OBJECT(screen), "scratch-css", css);
        g_object_unref(css);
    }
    f->area = gtk_drawing_area_new();
    gtk_widget_set_size_request(f->area, 480, 320);
    gtk_drag_dest_set(f->area, 0, &tab_target, 1, GDK_ACTION_MOVE);
    g_signal_connect(f->area, "drag-motion", G_CALLBACK(drag_motion), f);
    g_signal_connect(f->area, "drag-leave", G_CALLBACK(drag_leave), f);
    g_signal_connect(f->area, "drag-drop", G_CALLBACK(drag_drop), f);
    g_signal_connect(f->area, "drag-failed", G_CALLBACK(drag_failed), f);
    g_signal_connect(f->area, "drag-end", G_CALLBACK(drag_end), f);
    gtk_container_add(GTK_CONTAINER(win), f->area);
    gtk_widget_add_events(f->area, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK |
        GDK_POINTER_MOTION_MASK | GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK |
        GDK_SCROLL_MASK | GDK_SMOOTH_SCROLL_MASK);
    f->scroll = gtk_event_controller_scroll_new(f->area,
        GTK_EVENT_CONTROLLER_SCROLL_BOTH_AXES | GTK_EVENT_CONTROLLER_SCROLL_KINETIC);
    // Feed only touchpad samples to GTK's velocity tracker, once per event.
    gtk_event_controller_set_propagation_phase(f->scroll, GTK_PHASE_NONE);
    g_signal_connect(f->scroll, "scroll", G_CALLBACK(pan), f);
    g_signal_connect(f->scroll, "decelerate", G_CALLBACK(coast), f);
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
    frames = g_slist_prepend(frames, f);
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

void scratch_animate(uint64_t handle, uint64_t animate) {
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
    // An occluded Wayland surface can stop getting frame callbacks.
    if (animate && g_get_monotonic_time() - f->last_tick >= 50000) post_tick(f);
}

void scratch_pump(uint64_t wait_ms) {
    if (wait_ms && !posted && !continuous_pending && !g_main_context_pending(NULL)) {
        gboolean done = FALSE;
        guint id = g_timeout_add(wait_ms, timeout, &done);
        g_main_context_iteration(NULL, TRUE);
        if (!done) g_source_remove(id);
    }
    // Drain continuous input together, even when a frame callback arrives
    // between samples. Stop at discrete input so actions still run in order.
    for (int i=0; i<32 && !posted && g_main_context_iteration(NULL, FALSE); i++) {}
    posted = continuous_pending = FALSE;
}

void scratch_drag_region(uint64_t handle, float y, float h, const float *hits, uint64_t count) {
    Frame *f = (Frame *)handle;
    f->bar_top = y;
    f->bar_bottom = y + h;
    g_array_set_size(f->header_hits, 0);
    if (count) g_array_append_vals(f->header_hits, hits, count);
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
    if (tab.source == f->host) {
        if (tab.context) gtk_drag_cancel(tab.context);
        memset(&tab, 0, sizeof(tab));
    } else if (tab.target == f->host) tab.state = CANCEL;
    frames = g_slist_remove(frames, f);
    if (f->menu) gtk_widget_destroy(f->menu);
    g_clear_pointer(&f->trigger, gdk_event_free);
    g_clear_pointer(&f->motion, gdk_event_free);
    if (f->tick) gtk_widget_remove_tick_callback(f->area, f->tick);
    if (f->presenter) presenter_close(f->presenter);
    gtk_im_context_set_client_window(f->im, NULL);
    g_object_unref(f->scroll);
    gtk_widget_destroy(f->window);
    g_object_unref(f->im);
    if (f->surface) cairo_surface_destroy(f->surface);
    g_array_unref(f->header_hits);
    g_free(f);
}

void scratch_window_gone(uint64_t host) {
    Frame *f = lookup(host);
    if (f) scratch_close((uint64_t)f);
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
    if (!lookup(host)) return scratch_default_read(host, out, cap);
    char *text = gtk_clipboard_wait_for_text(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD));
    if (!text) return 0;
    size_t len = strlen(text);
    if (out && cap >= len) memcpy(out, text, len);
    g_free(text);
    return len;
}

uint64_t blood_ui_clipboard_write(uint64_t host, const uint8_t *text, uint64_t len) {
    if (!lookup(host)) return scratch_default_write(host, text, len);
    if (len > 4*1024*1024 || !text || !g_utf8_validate((const char *)text, len, NULL)) return 0;
    gtk_clipboard_set_text(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), (const char *)text, len);
    return 1;
}
#else
void scratch_popup_row(uint64_t handle, const char *title, uint64_t tn, const char *key, uint64_t kn, uint64_t tag, uint64_t need, uint64_t enabled) {}
void scratch_popup(uint64_t handle, float x, float y) {}
uint64_t scratch_tab_drag(uint64_t host, const char *title, uint64_t len, double grab) { return 0; }
uint64_t scratch_tab_drop(uint64_t host, uint64_t *out) { return 0; }
void scratch_drag_region(uint64_t handle, float y, float h, const float *hits, uint64_t count) {}
void scratch_animate(uint64_t handle, uint64_t animate) {}
void scratch_pump(uint64_t wait_ms) {}
void scratch_gtk_title(uint64_t handle, const char *title, uint64_t n) {}
uint64_t scratch_scale(void) { return 0; }
uint64_t scratch_open(uint64_t host, uint64_t width, uint64_t height, uint64_t decorated) { return 0; }
void scratch_decorate(uint64_t handle, uint64_t decorated) {}
void scratch_close(uint64_t handle) {}
void scratch_control(uint64_t handle, uint64_t action) {}
void scratch_cursor(uint64_t handle, uint64_t kind) {}
uint64_t scratch_present(uint64_t handle, uint64_t elapsed_us, uint64_t animate) { return 0; }
uint64_t scratch_recovery(const char *title, uint64_t tn, const char *detail, uint64_t dn, uint64_t restore) { return 0; }
#endif
