#include "typist.h"

#include "input-method-unstable-v2.h"
#include "virtual-keyboard-unstable-v1.h"

#include <QElapsedTimer>
#include <QGuiApplication>
#include <QSet>
#include <qpa/qplatformnativeinterface.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>

namespace {

struct Desktop {
    zwp_virtual_keyboard_manager_v1 *boards = nullptr;
    zwp_input_method_manager_v2 *methods = nullptr;
    wl_seat *seat = nullptr;
};

void found(void *data, wl_registry *registry, uint32_t name, const char *interface, uint32_t) {
    auto *d = static_cast<Desktop *>(data);
    if (!d->boards && qstrcmp(interface, zwp_virtual_keyboard_manager_v1_interface.name) == 0)
        d->boards = static_cast<zwp_virtual_keyboard_manager_v1 *>(wl_registry_bind(registry, name, &zwp_virtual_keyboard_manager_v1_interface, 1));
    if (!d->methods && qstrcmp(interface, zwp_input_method_manager_v2_interface.name) == 0)
        d->methods = static_cast<zwp_input_method_manager_v2 *>(wl_registry_bind(registry, name, &zwp_input_method_manager_v2_interface, 1));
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
        for (void *proxy : {static_cast<void *>(d.boards), static_cast<void *>(d.methods)})
            if (proxy)
                wl_proxy_set_queue(static_cast<wl_proxy *>(proxy), nullptr);
        wl_registry_destroy(registry);
        wl_event_queue_destroy(queue);
        d.seat = app->seat();
        return d;
    }();
    return result;
}

Typist *of(void *data) { return static_cast<Typist *>(data); }
const zwp_input_method_v2_listener methodListener{
    [](void *data, zwp_input_method_v2 *) { of(data)->begins(); },
    [](void *data, zwp_input_method_v2 *) { of(data)->ends(); },
    [](void *, zwp_input_method_v2 *, const char *, uint32_t, uint32_t) {}, // what the field holds is not looked at
    [](void *, zwp_input_method_v2 *, uint32_t) {},
    [](void *data, zwp_input_method_v2 *, uint32_t, uint32_t purpose) { of(data)->kind(purpose); },
    [](void *data, zwp_input_method_v2 *) { of(data)->settle(); },
    [](void *data, zwp_input_method_v2 *) { of(data)->refused(); },
};

// Everything on the pages of the keyboard that a layout may not have.
const QString signs = QStringLiteral("0123456789@#&*()'\"%-+=/;:!?,.`~|\\{}[]<>^_$€£₹¥§°•…–—«»");

QString textOf(xkb_keymap *map, int code, int level) {
    const xkb_keysym_t *syms = nullptr;
    if (level >= int(xkb_keymap_num_levels_for_key(map, code + 8, 0)) || xkb_keymap_key_get_syms_by_level(map, code + 8, 0, level, &syms) != 1)
        return {};
    const uint32_t letter = xkb_keysym_to_utf32(syms[0]);
    return letter > 32 && letter != 127 ? QString::fromUcs4(reinterpret_cast<const char32_t *>(&letter), 1) : QString();
}

} // namespace

Typist::Typist(QObject *parent) : QObject(parent), m_layout(QStringLiteral("us")), m_context(xkb_context_new(XKB_CONTEXT_NO_FLAGS)) { read(); }

Typist::~Typist() {
    if (m_method)
        zwp_input_method_v2_destroy(m_method);
    if (m_board)
        zwp_virtual_keyboard_v1_destroy(m_board);
    xkb_context_unref(m_context);
}

void Typist::setLayout(const QString &layout) {
    if (layout == m_layout)
        return;
    m_layout = layout;
    read();
    m_told = false;
    emit layoutChanged();
}

// The person's layout, and one more key for each sign that it lacks.
void Typist::read() {
    const QByteArray layout = m_layout.section(u':', 0, 0).toUtf8(), variant = m_layout.section(u':', 1).toUtf8();
    const xkb_rule_names names{"evdev", "pc105", layout.isEmpty() ? "us" : layout.constData(), variant.constData(), nullptr};
    xkb_keymap *map = xkb_keymap_new_from_names(m_context, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    if (!map) {
        const xkb_rule_names plain{"evdev", "pc105", "us", "", nullptr};
        map = xkb_keymap_new_from_names(m_context, &plain, XKB_KEYMAP_COMPILE_NO_FLAGS);
    }
    if (!map)
        return;

    const auto learn = [&] {
        m_keys.clear();
        for (int level = 0; level < 4; ++level)
            for (int code = 2; code < 248; ++code) {
                if (code == 55 || (code >= 71 && code <= 83) || code == 96 || code == 98)
                    continue; // the number block depends on Num Lock
                const QString text = textOf(map, code, level);
                xkb_mod_mask_t masks[4];
                if (text.isEmpty() || m_keys.contains(text))
                    continue;
                const size_t ways = xkb_keymap_key_get_mods_for_level(map, code + 8, 0, level, masks, 4);
                for (size_t i = 0; i < ways; ++i)
                    if (!(masks[i] & (1u << xkb_keymap_mod_get_index(map, XKB_MOD_NAME_CAPS)))) {
                        m_keys.insert(text, {code, masks[i]});
                        break;
                    }
            }
    };
    learn();
    QByteArray more;
    int spare = 247;
    for (const uint letter : signs.toUcs4()) {
        if (m_keys.contains(QString::fromUcs4(reinterpret_cast<const char32_t *>(&letter), 1)))
            continue;
        const char *name = nullptr;
        while (spare > 100 && (xkb_keymap_num_layouts_for_key(map, spare + 8) > 0 || !(name = xkb_keymap_key_get_name(map, spare + 8))))
            --spare;
        if (spare <= 100)
            break;
        more += QByteArray("    key <") + name + "> { [ U" + QByteArray::number(letter, 16).toUpper().rightJustified(4, '0') + " ] };\n";
        --spare;
    }
    char *text = xkb_keymap_get_as_string(map, XKB_KEYMAP_FORMAT_TEXT_V1);
    m_map = text;
    free(text);
    if (!more.isEmpty()) {
        QByteArray grown = m_map;
        const qsizetype end = grown.lastIndexOf("};"), at = end > 0 ? grown.lastIndexOf("};", end - 1) : -1;
        if (at > 0) {
            grown.insert(at, more);
            if (xkb_keymap *larger = xkb_keymap_new_from_string(m_context, grown.constData(), XKB_KEYMAP_FORMAT_TEXT_V1, XKB_KEYMAP_COMPILE_NO_FLAGS)) {
                xkb_keymap_unref(map);
                map = larger;
                m_map = grown;
                learn();
            }
        }
    }
    m_shift = 1u << xkb_keymap_mod_get_index(map, XKB_MOD_NAME_SHIFT);
    m_ctrl = 1u << xkb_keymap_mod_get_index(map, XKB_MOD_NAME_CTRL);
    m_alt = 1u << xkb_keymap_mod_get_index(map, XKB_MOD_NAME_ALT);

    // The letters lie as on the real keyboard. Letters outside the usual places, as in French, get a row above.
    const auto isLetter = [](const QString &s) { return !s.isEmpty() && (QChar::isLetter(s.toUcs4()[0]) || QChar::isMark(s.toUcs4()[0])); };
    const auto row = [&](int first, int last, int sure) {
        QVariantList keys;
        for (int code = first; code <= last; ++code) {
            const QString low = textOf(map, code, 0), high = textOf(map, code, 1);
            if (low.isEmpty() || (code > sure && !isLetter(low)))
                continue;
            keys.append(QVariantMap{{"low", low}, {"high", high.isEmpty() ? low.toUpper() : high}});
        }
        return keys;
    };
    QVariantList above = row(2, 13, 0) + row(41, 41, 0), top = row(16, 27, 25);
    if (above.size() == 1)
        top += std::exchange(above, {});
    m_rows.clear();
    if (!above.isEmpty())
        m_rows.append(QVariant(above));
    m_rows.append(QVariant(top));
    m_rows.append(QVariant(row(30, 40, 38)));
    m_rows.append(QVariant(row(44, 53, 50)));
    xkb_keymap_unref(map);
}

void Typist::setOn(bool on) {
    if (on == m_on)
        return;
    m_on = on;
    const Desktop &d = desktop();
    if (on && d.methods && d.seat) {
        m_method = zwp_input_method_manager_v2_get_input_method(d.methods, d.seat);
        zwp_input_method_v2_add_listener(m_method, &methodListener, this);
    } else if (m_method) {
        zwp_input_method_v2_destroy(std::exchange(m_method, nullptr));
        m_nextWanted = false;
        settle();
    }
    emit onChanged();
}

void Typist::settle() {
    if (m_nextWanted == m_wanted && m_nextPurpose == m_purpose)
        return;
    m_wanted = m_nextWanted;
    m_purpose = m_nextPurpose;
    emit wantedChanged();
}

// Another program writes for the person, such as one for Chinese. Then the keyboard only comes when asked for.
void Typist::refused() {
    zwp_input_method_v2_destroy(std::exchange(m_method, nullptr));
    m_nextWanted = false;
    settle();
}

bool Typist::ready() {
    const Desktop &d = desktop();
    if (!d.boards || !d.seat || m_map.isEmpty())
        return false;
    if (!m_board)
        m_board = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(d.boards, d.seat);
    if (!m_told) {
        const size_t size = m_map.size() + 1;
        const int file = memfd_create("glos-keys", MFD_CLOEXEC);
        if (file < 0)
            return false;
        const bool whole = ::write(file, m_map.constData(), size) == ssize_t(size);
        if (whole)
            zwp_virtual_keyboard_v1_keymap(m_board, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, file, size);
        ::close(file);
        m_told = whole;
    }
    return m_told;
}

void Typist::send(int code, uint mods) {
    if (!ready())
        return;
    static QElapsedTimer clock;
    if (!clock.isValid())
        clock.start();
    const uint32_t now = clock.elapsed();
    zwp_virtual_keyboard_v1_modifiers(m_board, mods, 0, 0, 0);
    zwp_virtual_keyboard_v1_key(m_board, now, code, WL_KEYBOARD_KEY_STATE_PRESSED);
    zwp_virtual_keyboard_v1_key(m_board, now + 1, code, WL_KEYBOARD_KEY_STATE_RELEASED);
    zwp_virtual_keyboard_v1_modifiers(m_board, 0, 0, 0, 0);
}

void Typist::write(const QString &character, bool ctrl, bool alt) {
    const auto key = m_keys.constFind(character);
    if (key != m_keys.cend())
        send(key->code, key->mods | (ctrl ? m_ctrl : 0) | (alt ? m_alt : 0));
}

void Typist::press(int key, bool shift, bool ctrl, bool alt) { send(key, (shift ? m_shift : 0) | (ctrl ? m_ctrl : 0) | (alt ? m_alt : 0)); }
