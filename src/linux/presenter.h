#pragma once
#include <gtk/gtk.h>
#include <stdint.h>

typedef struct Presenter Presenter;
Presenter *presenter_open(uint64_t host, GtkWidget *window, GtkWidget *area);
gboolean presenter_submit(Presenter *p, GSourceFunc tick, gpointer data);
void presenter_stop(Presenter *p);
void presenter_close(Presenter *p);

static inline gboolean rounded_window(GtkWidget *window) {
    if (!gtk_window_get_decorated(GTK_WINDOW(window))) return FALSE;
    GdkWindowState state = gdk_window_get_state(gtk_widget_get_window(window));
    return !(state & (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN | GDK_WINDOW_STATE_TILED));
}
