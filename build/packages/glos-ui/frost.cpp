#include "frost.h"

#include "ext-background-effect-v1.h"
#include "hyprglass-item-v1.h"
#include "single-pixel-buffer-v1.h"
#include "viewporter.h"

#include <QGuiApplication>
#include <QPlatformSurfaceEvent>
#include <QQuickWindow>
#include <qpa/qplatformnativeinterface.h>
#include <wayland-client.h>

namespace {

// The desktop's Wayland pieces, looked up once.
struct Desktop {
    wl_compositor *compositor = nullptr;
    wl_subcompositor *subcompositor = nullptr;
    wp_viewporter *viewporter = nullptr;
    wp_single_pixel_buffer_manager_v1 *pixels = nullptr;
    ext_background_effect_manager_v1 *effects = nullptr;
    hyprglass_item_manager_v1 *glass = nullptr;

    bool works() const { return compositor && subcompositor && viewporter && pixels && effects; }
};

void capabilities(void *, ext_background_effect_manager_v1 *, uint32_t) {}
void finished(void *, hyprglass_item_manager_v1 *) {}
const ext_background_effect_manager_v1_listener effectsListener{capabilities};
const hyprglass_item_manager_v1_listener glassListener{finished};

void found(void *data, wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
    auto *desktop = static_cast<Desktop *>(data);
    const auto take = [&](auto *&slot, const wl_interface &wanted, uint32_t newest) {
        if (!slot && qstrcmp(interface, wanted.name) == 0)
            slot = static_cast<std::remove_reference_t<decltype(slot)>>(wl_registry_bind(registry, name, &wanted, std::min(version, newest)));
    };
    take(desktop->compositor, wl_compositor_interface, 4);
    take(desktop->subcompositor, wl_subcompositor_interface, 1);
    take(desktop->viewporter, wp_viewporter_interface, 1);
    take(desktop->pixels, wp_single_pixel_buffer_manager_v1_interface, 1);
    take(desktop->effects, ext_background_effect_manager_v1_interface, 1);
    take(desktop->glass, hyprglass_item_manager_v1_interface, 1);
}
void lost(void *, wl_registry *, uint32_t) {}
const wl_registry_listener registryListener{found, lost};

const Desktop &desktop() {
    static const Desktop result = [] {
        Desktop d;
        auto *app = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
        if (!app)
            return d;
        // Asked on a queue of our own, so Qt's messages are not touched meanwhile.
        wl_display *display = app->display();
        wl_event_queue *queue = wl_display_create_queue(display);
        auto *wrapper = static_cast<wl_display *>(wl_proxy_create_wrapper(display));
        wl_proxy_set_queue(reinterpret_cast<wl_proxy *>(wrapper), queue);
        wl_registry *registry = wl_display_get_registry(wrapper);
        wl_proxy_wrapper_destroy(wrapper);
        wl_registry_add_listener(registry, &registryListener, &d);
        wl_display_roundtrip_queue(display, queue);
        if (d.effects)
            ext_background_effect_manager_v1_add_listener(d.effects, &effectsListener, nullptr);
        if (d.glass)
            hyprglass_item_manager_v1_add_listener(d.glass, &glassListener, nullptr);
        for (void *proxy : {static_cast<void *>(d.compositor), static_cast<void *>(d.subcompositor), static_cast<void *>(d.viewporter),
                            static_cast<void *>(d.pixels), static_cast<void *>(d.effects), static_cast<void *>(d.glass)})
            if (proxy)
                wl_proxy_set_queue(static_cast<wl_proxy *>(proxy), nullptr);
        wl_registry_destroy(registry);
        wl_display_roundtrip_queue(display, queue);
        wl_event_queue_destroy(queue);
        return d;
    }();
    return result;
}

} // namespace

Frost::Frost(QQuickItem *parent) : QQuickItem(parent) {
    for (auto signal : {&QQuickItem::xChanged, &QQuickItem::yChanged, &QQuickItem::widthChanged, &QQuickItem::heightChanged, &QQuickItem::visibleChanged})
        connect(this, signal, this, &QQuickItem::polish);
    connect(this, &Frost::radiusChanged, this, &QQuickItem::polish);
    connect(this, &Frost::presetChanged, this, &QQuickItem::polish);
}

Frost::~Frost() {
    if (m_window)
        m_window->removeEventFilter(this);
    drop();
}

void Frost::itemChange(ItemChange change, const ItemChangeData &value) {
    if (change == ItemSceneChange)
        watch(value.window);
    QQuickItem::itemChange(change, value);
}

void Frost::watch(QQuickWindow *window) {
    if (m_window)
        m_window->removeEventFilter(this);
    drop();
    m_window = window;
    if (window) {
        window->installEventFilter(this);
        polish();
    }
}

bool Frost::eventFilter(QObject *object, QEvent *event) {
    // The window's surface goes away when it hides and comes back when it shows.
    if (event->type() == QEvent::PlatformSurface &&
        static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType() == QPlatformSurfaceEvent::SurfaceAboutToBeDestroyed)
        drop();
    else if (event->type() == QEvent::Expose)
        polish();
    return QQuickItem::eventFilter(object, event);
}

void Frost::updatePolish() {
    if (!m_window || !m_window->handle() || !desktop().works())
        return;
    auto *parent = static_cast<wl_surface *>(qGuiApp->platformNativeInterface()->nativeResourceForWindow("surface", m_window));
    if (parent != m_parent)
        drop();
    if (!parent)
        return;

    const QRectF box = mapRectToScene(boundingRect()).toAlignedRect();
    if (!isVisible() || box.width() < 1 || box.height() < 1) {
        drop();
        return;
    }
    if (!m_surface)
        create(parent);

    wl_subsurface_set_position(m_subsurface, int(box.x()), int(box.y()));
    wp_viewport_set_destination(m_viewport, int(box.width()), int(box.height()));
    if (m_glass) {
        const wl_fixed_t r = wl_fixed_from_double(m_radius);
        hyprglass_item_v1_set_preset(m_glass, m_preset.toUtf8().constData());
        hyprglass_item_v1_set_shape(m_glass, 0, 0, wl_fixed_from_double(box.width()), wl_fixed_from_double(box.height()), r, r, r, r);
    }
    // Hyprland takes a new size only together with a picture.
    wl_surface_attach(m_surface, m_clear, 0, 0);
    wl_surface_damage_buffer(m_surface, 0, 0, 1, 1);
    wl_surface_commit(m_surface);
    // It moves together with the window's next frame.
    m_window->update();
}

void Frost::create(wl_surface *parent) {
    const Desktop &d = desktop();
    m_parent = parent;
    m_surface = wl_compositor_create_surface(d.compositor);
    m_subsurface = wl_subcompositor_get_subsurface(d.subcompositor, m_surface, parent);
    wl_subsurface_place_below(m_subsurface, parent);
    m_viewport = wp_viewporter_get_viewport(d.viewporter, m_surface);
    m_effect = ext_background_effect_manager_v1_get_background_effect(d.effects, m_surface);
    // All of it, however large it gets: the desktop cuts this to the panel's own size.
    wl_region *all = wl_compositor_create_region(d.compositor);
    wl_region_add(all, 0, 0, 32767, 32767);
    ext_background_effect_surface_v1_set_blur_region(m_effect, all);
    wl_region_destroy(all);
    if (d.glass)
        m_glass = hyprglass_item_manager_v1_get_item(d.glass, m_surface);
    // The pointer belongs to the window, not to the panel.
    wl_region *none = wl_compositor_create_region(d.compositor);
    wl_surface_set_input_region(m_surface, none);
    wl_region_destroy(none);
    m_clear = wp_single_pixel_buffer_manager_v1_create_u32_rgba_buffer(d.pixels, 0, 0, 0, 0);
}

void Frost::drop() {
    if (!m_surface)
        return;
    if (m_glass)
        hyprglass_item_v1_destroy(m_glass);
    ext_background_effect_surface_v1_destroy(m_effect);
    wp_viewport_destroy(m_viewport);
    wl_subsurface_destroy(m_subsurface);
    wl_surface_destroy(m_surface);
    wl_buffer_destroy(m_clear);
    m_parent = nullptr;
    m_surface = nullptr;
    m_clear = nullptr;
    m_subsurface = nullptr;
    m_viewport = nullptr;
    m_effect = nullptr;
    m_glass = nullptr;
}
