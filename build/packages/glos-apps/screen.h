#pragma once
#include "vt.h"
#include <QElapsedTimer>
#include <QFont>
#include <QImage>
#include <QPainter>
#include <QProcess>
#include <QQuickItem>
#include <QSocketNotifier>
#include <QTimer>
#include <memory>
#include <qqmlregistration.h>

// One terminal: runs the person's shell and draws what it says.
class Screen : public QQuickItem {
    Q_OBJECT
    QML_NAMED_ELEMENT(Term)
    Q_PROPERTY(QString folder READ folder WRITE setFolder NOTIFY folderChanged)
    Q_PROPERTY(QString title READ title NOTIFY titleChanged)
    Q_PROPERTY(QString typed READ typed NOTIFY typedChanged) // what stands after the question
    Q_PROPERTY(QString ending READ ending WRITE setEnding NOTIFY endingChanged) // a grey ending after it
    Q_PROPERTY(bool asking READ asking NOTIFY stateChanged)
    Q_PROPERTY(bool atEnd READ atEnd NOTIFY typedChanged)
    Q_PROPERTY(QString running READ running NOTIFY stateChanged) // the program at work, or nothing
    Q_PROPERTY(bool full READ full NOTIFY stateChanged) // a program uses the whole screen
    Q_PROPERTY(qreal letters MEMBER m_size WRITE setLetters NOTIFY lettersChanged)
    Q_PROPERTY(bool light READ light WRITE setLight NOTIFY lightChanged) // dark letters, for light glass
    Q_PROPERTY(QString chosen READ chosen NOTIFY chosenChanged) // the marked words
    Q_PROPERTY(qreal contentY READ contentY WRITE setContentY NOTIFY scrolled)
    Q_PROPERTY(qreal contentHeight READ contentHeight NOTIFY scrolled)
public:
    explicit Screen(QQuickItem *parent = nullptr);
    ~Screen() override;
    QString folder() const { return m_vt.folder.isEmpty() ? m_start : m_vt.folder; }
    void setFolder(const QString &f) { m_start = f; }
    QString title() const { return m_vt.title; }
    QString typed() const { return m_typed; }
    QString ending() const { return m_ending; }
    void setEnding(const QString &e) { if (e != m_ending) { m_ending = e; emit endingChanged(); update(); } }
    bool asking() const { return m_vt.state == Vt::Asking && !m_vt.alt(); }
    bool atEnd() const { return m_vt.typedAtEnd(); }
    QString running() const { return m_running; }
    bool full() const { return m_vt.alt(); }
    void setLetters(qreal s);
    bool light() const { return m_light; }
    void setLight(bool l);
    QString chosen() const;
    qreal contentY() const { return maxScroll() - m_scroll; }
    void setContentY(qreal y);
    qreal contentHeight() const { return maxScroll() + height(); }

    Q_INVOKABLE void start(const QString &command = {}, bool hello = false);
    Q_INVOKABLE void send(const QString &text); // as typed
    Q_INVOKABLE void paste(const QString &text);
    Q_INVOKABLE void pasteHeld();
    Q_INVOKABLE void fill(const QString &line); // puts this after the question instead of what is there
    Q_INVOKABLE void copy();
    Q_INVOKABLE void chooseAll();
    Q_INVOKABLE void wipe();
    Q_INVOKABLE void stop() { send(QStringLiteral("\x03")); }
    Q_INVOKABLE bool busy(); // would closing stop something?
    Q_INVOKABLE QString linkAt(qreal x, qreal y) const;

signals:
    void folderChanged(); void titleChanged(); void typedChanged(); void endingChanged(); void stateChanged();
    void lettersChanged(); void lightChanged(); void chosenChanged(); void scrolled();
    void ended(); // the shell is gone
    void did(const QString &line, int exit); // a command ended
    void menuWanted(qreal x, qreal y);
    void bell();

protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &now, const QRectF &before) override;
    void itemChange(ItemChange change, const ItemChangeData &data) override;
    void keyPressEvent(QKeyEvent *e) override;
    void inputMethodEvent(QInputMethodEvent *e) override;
    QVariant inputMethodQuery(Qt::InputMethodQuery q) const override;
    void mousePressEvent(QMouseEvent *e) override;
    void mouseMoveEvent(QMouseEvent *e) override;
    void mouseReleaseEvent(QMouseEvent *e) override;
    void mouseDoubleClickEvent(QMouseEvent *e) override;
    void hoverMoveEvent(QHoverEvent *e) override;
    void wheelEvent(QWheelEvent *e) override;
    void focusInEvent(QFocusEvent *) override;
    void focusOutEvent(QFocusEvent *) override;

private:
    struct Spot { qint64 line = 0; int col = 0; auto operator<=>(const Spot &) const = default; };
    static constexpr qreal Left = 18, Top = 14, Gap = 9;
    void measure();
    void fit();
    void push(const QByteArray &data);
    void readMore();
    void flush();
    void after(); // what changed, told to the window
    qreal gapOver(int line) const { return !m_vt.alt() && line > 0 && m_vt.lines()[line].prompt ? Gap : 0; }
    int lastLine() const;
    qreal over() const; // how far the end of the text would run below the window
    qreal maxScroll() const;
    QList<QPair<int, qreal>> visibleLines() const; // line and its place
    Spot spotAt(qreal x, qreal y, bool half = false) const;
    void mark(Spot a, Spot b);
    bool tellMouse(QPointF at, int button, bool down, bool move, Qt::KeyboardModifiers mods);
    QByteArray keyBytes(QKeyEvent *e) const;

    Vt m_vt;
    QString m_start, m_typed, m_ending, m_running, m_lastTitle, m_lastFolder;
    int m_master = -1;
    qint64 m_pid = 0;
    bool m_alone = false;
    std::unique_ptr<QSocketNotifier> m_in, m_out;
    QByteArray m_queue;
    qreal m_size = 13.5, m_scroll = 0;
    QFont m_font, m_bold;
    qreal m_cw = 8, m_ch = 21, m_base = 15;
    Spot m_a, m_b, m_first, m_firstEnd;
    bool m_marked = false, m_marking = false, m_blink = true, m_moved = false, m_fontNew = false, m_light = false, m_lastState = false, m_lastAlt = false;
    int m_grain = 0, m_lastButton = -1;
    QPoint m_lastCell;
    qreal m_wheel = 0, m_grow = 0;
    QTimer m_beat, m_drift, m_hold;
    QPointF m_finger;            // where a finger last was
    int m_touch = 0;             // 0 none, 1 down, 2 scrolling, 3 the menu came
    void roll(qreal d, QPointF at, Qt::KeyboardModifiers mods);
    QElapsedTimer m_click;
    QHash<QString, QImage> m_pictures;
};
