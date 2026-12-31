#pragma once

#include <QPointer>
#include <QQuickItem>
#include <QtQml/qqmlregistration.h>

struct wl_buffer;
struct wl_surface;
struct wl_subsurface;
struct wp_viewport;
struct ext_background_effect_surface_v1;
struct hyprglass_item_v1;

// A panel of glass inside a window, under the window's own contents.
// It is an empty surface placed right below the window; the desktop fills it with glass.
class Frost : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal radius MEMBER m_radius NOTIFY radiusChanged)
    Q_PROPERTY(QString preset MEMBER m_preset NOTIFY presetChanged)

public:
    explicit Frost(QQuickItem *parent = nullptr);
    ~Frost() override;

signals:
    void radiusChanged();
    void presetChanged();

protected:
    void itemChange(ItemChange change, const ItemChangeData &value) override;
    void updatePolish() override;
    bool eventFilter(QObject *object, QEvent *event) override;

private:
    void watch(QQuickWindow *window);
    void create(wl_surface *parent);
    void drop();

    qreal m_radius = 0;
    QString m_preset;
    QPointer<QQuickWindow> m_window;
    QRectF m_placed;
    wl_surface *m_parent = nullptr;
    wl_surface *m_surface = nullptr;
    wl_buffer *m_clear = nullptr;
    wl_subsurface *m_subsurface = nullptr;
    wp_viewport *m_viewport = nullptr;
    ext_background_effect_surface_v1 *m_effect = nullptr;
    hyprglass_item_v1 *m_glass = nullptr;
};
