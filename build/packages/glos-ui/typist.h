#pragma once
#include <QHash>
#include <QObject>
#include <QVariant>
#include <qqmlintegration.h>

struct xkb_context;
struct xkb_keymap;
struct zwp_input_method_v2;
struct zwp_virtual_keyboard_v1;

// The hands behind the keyboard on the screen: they press keys in whatever app is in use, on the person's own layout,
// and know whether a text field is waiting for words. 'rows' also serves the sign-in screen, which types by itself.
class Typist : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString layout MEMBER m_layout WRITE setLayout NOTIFY layoutChanged) // "de", or with a variant, "us:dvorak"
    Q_PROPERTY(bool on MEMBER m_on WRITE setOn NOTIFY onChanged)                     // listens for text fields
    Q_PROPERTY(bool wanted READ wanted NOTIFY wantedChanged)                         // a text field is in use
    Q_PROPERTY(bool numbers READ numbers NOTIFY wantedChanged)                       // and it is for a number
    Q_PROPERTY(QVariantList rows READ rows NOTIFY layoutChanged)                     // rows of { low, high }: the letters

public:
    explicit Typist(QObject *parent = nullptr);
    ~Typist() override;

    void setLayout(const QString &layout);
    void setOn(bool on);
    bool wanted() const { return m_wanted; }
    bool numbers() const { return m_wanted && m_purpose >= 2 && m_purpose <= 4; }
    QVariantList rows() const { return m_rows; }

    // Types one character, or presses a key by its number, such as 28 for Enter.
    Q_INVOKABLE void write(const QString &character, bool ctrl = false, bool alt = false);
    Q_INVOKABLE void press(int key, bool shift = false, bool ctrl = false, bool alt = false);

    // The field went away with its window, which the desktop does not tell.
    Q_INVOKABLE void lost() { m_nextWanted = false; settle(); }

    // What the desktop tells.
    void begins() { m_nextWanted = true; m_nextPurpose = 0; }
    void ends() { m_nextWanted = false; }
    void kind(uint purpose) { m_nextPurpose = purpose; }
    void settle();
    void refused();

signals:
    void layoutChanged();
    void onChanged();
    void wantedChanged();

private:
    struct Key { int code = 0; uint mods = 0; };
    void read();
    bool ready();
    void send(int code, uint mods);

    QString m_layout;
    QVariantList m_rows;
    QHash<QString, Key> m_keys;
    QByteArray m_map;
    uint m_shift = 0, m_ctrl = 0, m_alt = 0;
    bool m_on = false, m_wanted = false, m_nextWanted = false, m_told = false;
    uint m_purpose = 0, m_nextPurpose = 0;
    xkb_context *m_context = nullptr;
    zwp_input_method_v2 *m_method = nullptr;
    zwp_virtual_keyboard_v1 *m_board = nullptr;
};
