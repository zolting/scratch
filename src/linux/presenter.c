#ifdef __linux__
#include "presenter.h"
#include <gdk/gdkwayland.h>
#include <wayland-client.h>
#include <webgpu/webgpu.h>
#include <string.h>

typedef void (*PostPass)(void *, void *, void *, void *, uint32_t, uint32_t);
extern uint64_t blood_linux_post_next(uint64_t host, PostPass pass, void *ctx);

// Blood's post-pass lends us a device and encoder. Surface creation also
// needs their parent instance and adapter, which WebGPU cannot query back.
// The pinned renderer makes these requests synchronously on the opening
// thread. Borrow the handles only until presenter_open returns.
static _Thread_local WGPUInstance instance;
static _Thread_local WGPUAdapter adapter;

WGPUFuture scratch_request_adapter(WGPUInstance i, const WGPURequestAdapterOptions *opts,
                                   WGPURequestAdapterCallbackInfo cb) {
    instance = i;
    adapter = NULL;
    return wgpuInstanceRequestAdapter(i, opts, cb);
}

WGPUFuture scratch_request_device(WGPUAdapter a, const WGPUDeviceDescriptor *desc,
                                  WGPURequestDeviceCallbackInfo cb) {
    adapter = a;
    return wgpuAdapterRequestDevice(a, desc, cb);
}

struct Presenter {
    uint64_t host;
    GtkWidget *window, *area;
    struct wl_surface *child;
    struct wl_callback *frame;
    GSourceFunc tick;
    gpointer tick_data;
    struct wl_subsurface *sub;
    WGPUSurface surface;
    WGPURenderPipeline pipeline;
    WGPUBindGroupLayout layout;
    WGPUTexture acquired;
    WGPUTextureFormat format;
    WGPUPresentMode mode;
    uint32_t width, height, scale;
    int x, y;
    gboolean encoded, logged;
};

static void global(void *data, struct wl_registry *registry, uint32_t id,
                   const char *name, uint32_t version) {
    (void)version;
    struct wl_subcompositor **sub = data;
    if (!*sub && !strcmp(name, wl_subcompositor_interface.name))
        *sub = wl_registry_bind(registry, id, &wl_subcompositor_interface, 1);
}

static void removed(void *data, struct wl_registry *registry, uint32_t id) {
    (void)data; (void)registry; (void)id;
}

// Use a private queue so discovery cannot dispatch unrelated GTK input.
static struct wl_subcompositor *subcompositor(struct wl_display *display) {
    static const struct wl_registry_listener listener = {global, removed};
    struct wl_subcompositor *sub = NULL;
    struct wl_event_queue *queue = wl_display_create_queue(display);
    if (!queue) return NULL;
    struct wl_registry *registry = wl_display_get_registry(display);
    if (registry) {
        wl_proxy_set_queue((struct wl_proxy *)registry, queue);
        wl_registry_add_listener(registry, &listener, &sub);
        wl_display_roundtrip_queue(display, queue);
        wl_registry_destroy(registry);
    }
    if (sub) wl_proxy_set_queue((struct wl_proxy *)sub, NULL);
    wl_event_queue_destroy(queue);
    return sub;
}

static gboolean setup(Presenter *p) {
    GdkDisplay *gdk = gtk_widget_get_display(p->window);
    if (!GDK_IS_WAYLAND_DISPLAY(gdk) || !instance || !adapter) return FALSE;
    struct wl_display *display = gdk_wayland_display_get_wl_display(gdk);
    struct wl_compositor *comp = gdk_wayland_display_get_wl_compositor(gdk);
    struct wl_surface *parent = gdk_wayland_window_get_wl_surface(gtk_widget_get_window(p->window));
    if (!parent || !comp) return FALSE;
    struct wl_subcompositor *manager = subcompositor(display);
    if (!manager) return FALSE;
    p->child = wl_compositor_create_surface(comp);
    if (p->child) p->sub = wl_subcompositor_get_subsurface(manager, p->child, parent);
    wl_subcompositor_destroy(manager);
    if (!p->sub || wl_surface_get_version(p->child) < WL_SURFACE_SET_BUFFER_SCALE_SINCE_VERSION) return FALSE;
    // GTK owns all input, including the draggable tab strip and resize margins.
    struct wl_region *empty = wl_compositor_create_region(comp);
    if (!empty) return FALSE;
    wl_surface_set_input_region(p->child, empty);
    wl_region_destroy(empty);
    wl_subsurface_set_desync(p->sub);

    WGPUSurfaceSourceWaylandSurface wl = WGPU_SURFACE_SOURCE_WAYLAND_SURFACE_INIT;
    wl.display = display;
    wl.surface = p->child;
    WGPUSurfaceDescriptor desc = WGPU_SURFACE_DESCRIPTOR_INIT;
    desc.nextInChain = &wl.chain;
    p->surface = wgpuInstanceCreateSurface(instance, &desc);
    if (!p->surface) return FALSE;
    WGPUSurfaceCapabilities caps = WGPU_SURFACE_CAPABILITIES_INIT;
    if (wgpuSurfaceGetCapabilities(p->surface, adapter, &caps) != WGPUStatus_Success) return FALSE;
    // A FIFO present can wait for the previous frame's Wayland callback
    // before GTK has mapped its parent. That blocks every window on the
    // same thread. Prefer mailbox and pace animation with wl_surface_frame.
    p->mode = WGPUPresentMode_Fifo;
    for (size_t i=0; i<caps.presentModeCount; i++)
        if (caps.presentModes[i] == WGPUPresentMode_Mailbox) p->mode = WGPUPresentMode_Mailbox;
    gboolean alpha = FALSE;
    for (size_t i=0; i<caps.alphaModeCount; i++)
        if (caps.alphaModes[i] == WGPUCompositeAlphaMode_Premultiplied) alpha = TRUE;
    for (size_t i=0; i<caps.formatCount; i++) {
        WGPUTextureFormat fmt = caps.formats[i];
        if (fmt == WGPUTextureFormat_BGRA8UnormSrgb || fmt == WGPUTextureFormat_RGBA8UnormSrgb) {
            p->format = fmt;
            break;
        }
    }
    wgpuSurfaceCapabilitiesFreeMembers(caps);
    return alpha && p->format != WGPUTextureFormat_Undefined;
}

// Use the instance index as a constant corner radius in physical pixels.
// textureLoad and an sRGB attachment preserve Blood's color conversion.
static WGPURenderPipeline pipeline(WGPUDevice device, WGPUTextureFormat format) {
    static const char shader[] =
        "struct Vertex { @builtin(position) pos: vec4f, @location(0) radius: f32 };"
        "@vertex fn vs(@builtin(vertex_index) i:u32, @builtin(instance_index) r:u32) -> Vertex {"
        " let xy = array<vec2f,3>(vec2f(-1,-1), vec2f(3,-1), vec2f(-1,3));"
        " return Vertex(vec4f(xy[i],0,1), f32(r)); }"
        "@group(0) @binding(0) var src: texture_2d<f32>;"
        "@fragment fn fs(v:Vertex) -> @location(0) vec4f {"
        " let size = vec2f(textureDimensions(src));"
        " let edge = min(v.pos.xy, size-v.pos.xy);"
        " let d = length(max(vec2f(v.radius)-edge,vec2f(0)));"
        " let a = select(clamp(v.radius+0.5-d,0.,1.),1.,v.radius==0.);"
        " return vec4f(textureLoad(src,vec2i(v.pos.xy),0).rgb*a,a); }";
    WGPUShaderSourceWGSL src = WGPU_SHADER_SOURCE_WGSL_INIT;
    src.code = (WGPUStringView){shader, sizeof(shader)-1};
    WGPUShaderModuleDescriptor md = WGPU_SHADER_MODULE_DESCRIPTOR_INIT;
    md.nextInChain = &src.chain;
    WGPUShaderModule module = wgpuDeviceCreateShaderModule(device, &md);
    if (!module) return NULL;
    WGPUColorTargetState color = WGPU_COLOR_TARGET_STATE_INIT;
    color.format = format;
    WGPUFragmentState frag = WGPU_FRAGMENT_STATE_INIT;
    frag.module = module;
    frag.entryPoint = (WGPUStringView){"fs", 2};
    frag.targetCount = 1;
    frag.targets = &color;
    WGPURenderPipelineDescriptor desc = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT;
    desc.vertex.module = module;
    desc.vertex.entryPoint = (WGPUStringView){"vs", 2};
    desc.fragment = &frag;
    WGPURenderPipeline result = wgpuDeviceCreateRenderPipeline(device, &desc);
    wgpuShaderModuleRelease(module);
    return result;
}

static void encode(void *ctx, void *device, void *encoder, void *target, uint32_t w, uint32_t h) {
    Presenter *p = ctx;
    if (p->acquired || !target || !w || !h) return;
    if (!p->pipeline) {
        p->pipeline = pipeline(device, p->format);
        if (!p->pipeline) return;
        p->layout = wgpuRenderPipelineGetBindGroupLayout(p->pipeline, 0);
        if (!p->layout) return;
    }
    GtkAllocation alloc;
    gtk_widget_get_allocation(p->area, &alloc);
    // Blood selects its backing scale at open. Preserve logical coordinates
    // even when GTK later moves to a monitor with a different scale.
    if (alloc.width <= 0 || alloc.height <= 0) return;
    uint32_t scale = w / alloc.width;
    if (!scale || w != scale * alloc.width || h != scale * alloc.height) return;
    if (p->x != alloc.x || p->y != alloc.y) {
        p->x = alloc.x;
        p->y = alloc.y;
        wl_subsurface_set_position(p->sub, p->x, p->y);
        gtk_widget_queue_draw(p->window);
    }
    if (p->width != w || p->height != h || p->scale != scale) {
        p->scale = scale;
        wl_surface_set_buffer_scale(p->child, scale);
        WGPUSurfaceConfiguration config = WGPU_SURFACE_CONFIGURATION_INIT;
        config.device = device;
        config.format = p->format;
        config.width = w;
        config.height = h;
        config.usage = WGPUTextureUsage_RenderAttachment;
        config.alphaMode = WGPUCompositeAlphaMode_Premultiplied;
        config.presentMode = p->mode;
        wgpuSurfaceConfigure(p->surface, &config);
        p->width = w;
        p->height = h;
    }
    WGPUSurfaceTexture next = WGPU_SURFACE_TEXTURE_INIT;
    wgpuSurfaceGetCurrentTexture(p->surface, &next);
    p->acquired = next.texture;
    if (!next.texture || (next.status != WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal &&
                          next.status != WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal)) return;
    WGPUTextureView input = wgpuTextureCreateView(target, NULL);
    WGPUTextureView output = wgpuTextureCreateView(next.texture, NULL);
    WGPUBindGroupEntry entry = WGPU_BIND_GROUP_ENTRY_INIT;
    entry.textureView = input;
    WGPUBindGroupDescriptor bg = WGPU_BIND_GROUP_DESCRIPTOR_INIT;
    bg.layout = p->layout;
    bg.entryCount = 1;
    bg.entries = &entry;
    WGPUBindGroup group = input && output ? wgpuDeviceCreateBindGroup(device, &bg) : NULL;
    if (group) {
        WGPURenderPassColorAttachment color = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT;
        color.view = output;
        color.loadOp = WGPULoadOp_Clear;
        color.storeOp = WGPUStoreOp_Store;
        color.clearValue = (WGPUColor){0};
        WGPURenderPassDescriptor desc = WGPU_RENDER_PASS_DESCRIPTOR_INIT;
        desc.colorAttachmentCount = 1;
        desc.colorAttachments = &color;
        WGPURenderPassEncoder pass = wgpuCommandEncoderBeginRenderPass(encoder, &desc);
        if (pass) {
            wgpuRenderPassEncoderSetPipeline(pass, p->pipeline);
            wgpuRenderPassEncoderSetBindGroup(pass, 0, group, 0, NULL);
            wgpuRenderPassEncoderDraw(pass, 3, 1, 0, rounded_window(p->window) ? 10*scale : 0);
            wgpuRenderPassEncoderEnd(pass);
            wgpuRenderPassEncoderRelease(pass);
            p->encoded = TRUE;
        }
        wgpuBindGroupRelease(group);
    }
    if (output) wgpuTextureViewRelease(output);
    if (input) wgpuTextureViewRelease(input);
}

Presenter *presenter_open(uint64_t host, GtkWidget *window, GtkWidget *area) {
    Presenter *p = g_new0(Presenter, 1);
    p->host = host;
    p->window = window;
    p->area = area;
    gboolean ready = g_strcmp0(g_getenv("SCRATCH_PRESENT"), "cairo") != 0 && setup(p);
    instance = NULL;
    adapter = NULL;
    if (!ready || !blood_linux_post_next(host, encode, p)) {
        presenter_close(p);
        return NULL;
    }
    return p;
}

void presenter_stop(Presenter *p) {
    if (p->frame) wl_callback_destroy(p->frame);
    p->frame = NULL;
}

static void frame_done(void *data, struct wl_callback *callback, uint32_t time) {
    Presenter *p = data;
    presenter_stop(p);
    p->tick(p->tick_data);
}

gboolean presenter_submit(Presenter *p, GSourceFunc tick, gpointer data) {
    if (!p->encoded) return FALSE;
    // Vulkan commits the desynchronized child, so ask that surface for
    // the next refresh before presenting. Keep at most one callback alive.
    if (!tick) presenter_stop(p);
    else if (!p->frame) {
        static const struct wl_callback_listener listener = {frame_done};
        p->tick = tick;
        p->tick_data = data;
        p->frame = wl_surface_frame(p->child);
        if (p->frame && wl_callback_add_listener(p->frame, &listener, p) < 0)
            presenter_stop(p);
    }
    WGPUStatus status = wgpuSurfacePresent(p->surface);
    wgpuTextureRelease(p->acquired);
    p->acquired = NULL;
    p->encoded = FALSE;
    if (status != WGPUStatus_Success) return FALSE;
    if (!p->logged) {
        g_message("Scratch presentation: Wayland Vulkan, %ux%u, %s", p->width, p->height,
                  p->mode == WGPUPresentMode_Mailbox ? "mailbox" : "FIFO");
        p->logged = TRUE;
    }
    return blood_linux_post_next(p->host, encode, p);
}

void presenter_close(Presenter *p) {
    presenter_stop(p);
    blood_linux_post_next(p->host, NULL, NULL);
    if (p->acquired) wgpuTextureRelease(p->acquired);
    if (p->layout) wgpuBindGroupLayoutRelease(p->layout);
    if (p->pipeline) wgpuRenderPipelineRelease(p->pipeline);
    if (p->width) wgpuSurfaceUnconfigure(p->surface);
    if (p->surface) wgpuSurfaceRelease(p->surface);
    if (p->sub) wl_subsurface_destroy(p->sub);
    if (p->child) wl_surface_destroy(p->child);
    g_free(p);
}
#endif
