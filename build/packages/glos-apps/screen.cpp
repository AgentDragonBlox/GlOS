#include "screen.h"
#include <QClipboard>
#include <QDir>
#include <QFileInfo>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QSGFlatColorMaterial>
#include <QSGImageNode>
#include <QSGRectangleNode>
#include <QSGTextNode>
#include <QSGTransformNode>
#include <QTextLayout>
#include <QThreadPool>
#include <cerrno>
#include <cmath>
#include <fcntl.h>
#include <pty.h>
#include <signal.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace {
constexpr QRgb Ink = 0xffe8f0f5;
constexpr QRgb sixteen[16] = {0xff65778a, 0xffff9fb0, 0xffb4ee9a, 0xffffdb85, 0xff8fcaff, 0xffcdb5ff, 0xff8fe6e4, 0xffd0dae1,
                              0xff90a3b5, 0xffffc2cd, 0xffd0f8bd, 0xffffeab5, 0xffa6e2ff, 0xffe2d3ff, 0xffbdf5f2, 0xffffffff};
// The same on light glass: deep colours for letters, pale ones behind them, so any two of them can be read together.
constexpr QRgb DayInk = 0xff04203a, DayPage = 0xfffafdff, DayGlass = 0xffe4eff7;
constexpr QRgb dayLetters[16] = {0xff3d5166, 0xffa81c2c, 0xff1c6419, 0xff744b00, 0xff0a55a3, 0xff6a32b0, 0xff065f64, 0xff3f5c77,
                                 0xff4f6579, 0xffb0221b, 0xff276713, 0xff7b4e00, 0xff0a5bb0, 0xff7538bd, 0xff07646a, DayInk};
constexpr QRgb dayBehind[16] = {0xffc3d1de, 0xffffc2cb, 0xffbfe8ae, 0xffffe39a, 0xffb5dcff, 0xffdfceff, 0xffb2ebe9, 0xffd4dfe8,
                                0xffb4c4d3, 0xffffadb9, 0xffa9e090, 0xffffd877, 0xff9bd0ff, 0xffd0b6ff, 0xff97e2e0, 0xffffffff};
QColor colour(quint32 v, QRgb usual, const QRgb (&names)[16] = sixteen) {
    if (v == 0) return QColor::fromRgba(usual);
    if (v >> 24 == 2) return QColor::fromRgb(0xff000000 | (v & 0xffffff));
    const int n = v & 0xff;
    if (n < 16) return QColor::fromRgba(names[n]);
    if (n >= 232) { const int g = 8 + (n - 232) * 10; return QColor(g, g, g); }
    const auto part = [](int p) { return p ? 55 + p * 40 : 0; };
    return QColor(part((n - 16) / 36), part((n - 16) / 6 % 6), part((n - 16) % 6));
}
bool exact(quint32 v) { return v >> 24 == 2 || (v && (v & 0xff) >= 16); } // a colour a program mixed itself, most often for a dark window
double bright(const QColor &c) { const auto f = [](double x) { return x <= 0.04045 ? x / 12.92 : std::pow((x + 0.055) / 1.055, 2.4); }; return 0.2126 * f(c.redF()) + 0.7152 * f(c.greenF()) + 0.0722 * f(c.blueF()); }
QColor readable(QColor c, const QColor &behind) { // moves it away from what is behind it until it can be read
    const double b = bright(behind);
    const QColor to = b > 0.18 ? QColor(0, 14, 30) : QColor(Qt::white);
    for (int i = 0; i < 12; ++i) {
        const double a = bright(c);
        if ((qMax(a, b) + 0.05) / (qMin(a, b) + 0.05) >= 4.5) break;
        c = QColor::fromRgbF(c.redF() + (to.redF() - c.redF()) * 0.18f, c.greenF() + (to.greenF() - c.greenF()) * 0.18f, c.blueF() + (to.blueF() - c.blueF()) * 0.18f);
    }
    return c;
}
// Lines and blocks are drawn as shapes, so they meet without gaps. Weight for left, right, up, down: 1 thin, 2 thick, 3 double.
bool boxShape(char32_t c, int (&w)[4]) {
    static const QHash<char32_t, QByteArray> known = [] {
        QHash<char32_t, QByteArray> h;
        const auto add = [&](const char32_t *cs, std::initializer_list<const char *> ws) { for (const char *s : ws) h.insert(*cs++, s); };
        add(U"\u2500\u2501\u2502\u2503\u2504\u2505\u2506\u2507\u2508\u2509\u250A\u250B", {"1100", "2200", "0011", "0022", "1100", "2200", "0011", "0022", "1100", "2200", "0011", "0022"});
        add(U"\u250C\u250F\u2510\u2513\u2514\u2517\u2518\u251B", {"0101", "0202", "1001", "2002", "0110", "0220", "1010", "2020"});
        add(U"\u251C\u2523\u2524\u252B\u252C\u2533\u2534\u253B\u253C\u254B", {"0111", "0222", "1011", "2022", "1101", "2202", "1110", "2220", "1111", "2222"});
        add(U"\u2550\u2551\u2554\u2557\u255A\u255D\u2560\u2563\u2566\u2569\u256C", {"3300", "0033", "0303", "3003", "0330", "3030", "0333", "3033", "3303", "3330", "3333"});
        add(U"\u256D\u256E\u256F\u2570\u2574\u2575\u2576\u2577", {"0101", "1001", "1010", "0110", "1000", "0010", "0100", "0001"});
        return h;
    }();
    const auto it = known.constFind(c);
    if (it == known.cend()) return false;
    for (int i = 0; i < 4; ++i) w[i] = (*it)[i] - '0';
    return true;
}
struct Rows : QSGNode { // the lines that were drawn last time, by their number of change
    QHash<QPair<quint64, qint64>, QSGTransformNode *> known;
};
}

Screen::Screen(QQuickItem *parent) : QQuickItem(parent) {
    setFlag(ItemHasContents);
    setFlag(ItemAcceptsInputMethod);
    setAcceptedMouseButtons(Qt::LeftButton | Qt::RightButton | Qt::MiddleButton);
    setAcceptHoverEvents(true);
    setActiveFocusOnTab(true);
    m_vt.reply = [this](const QByteArray &b) { push(b); };
    m_vt.bell = [this] { emit bell(); };
    m_vt.started = [this] { m_running = m_typed; };
    m_vt.done = [this](int exit) { const QString l = m_running; m_running.clear(); emit did(l, exit); };
    m_beat.setInterval(560);
    connect(&m_beat, &QTimer::timeout, this, [this] { m_blink = !m_blink; update(); });
    m_drift.setInterval(30); // while marking past the edge
    m_hold.setSingleShot(true);
    m_hold.setInterval(500);
    connect(&m_hold, &QTimer::timeout, this, [this] { m_touch = 3; emit menuWanted(m_finger.x(), m_finger.y()); });
    connect(&m_drift, &QTimer::timeout, this, [this] {
        const QPointF p = mapFromGlobal(QCursor::pos());
        setContentY(contentY() + (p.y() < 0 ? -m_ch : p.y() > height() ? m_ch : 0));
    });
    measure();
}
Screen::~Screen() {
    if (m_master >= 0) close(m_master); // the shell hears that its window is gone
    if (m_pid > 0) QThreadPool::globalInstance()->start([pid = m_pid] { for (int i = 0; i < 100; ++i) { if (waitpid(pid, nullptr, WNOHANG) != 0) return; usleep(20000); } });
}

// ---- The shell
void Screen::start(const QString &command, bool hello) {
    if (m_master >= 0) return;
    fit();
    QByteArray shell = qgetenv("SHELL");
    if (shell.isEmpty() || access(shell.constData(), X_OK) != 0) shell = "/bin/bash";
    QList<QByteArray> words{shell};
    if (shell.endsWith("/bash")) words << "--rcfile" << "/usr/share/glos/terminal.bash";
    if (!command.isEmpty()) words = {shell, "-c", command.toUtf8()};
    m_alone = !command.isEmpty();
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(u"TERM"_s, u"xterm-256color"_s);
    env.insert(u"COLORTERM"_s, u"truecolor"_s);
    env.insert(u"TERM_PROGRAM"_s, u"GlOS"_s);
    if (!env.value(u"LC_ALL"_s, env.value(u"LC_CTYPE"_s, env.value(u"LANG"_s))).contains("UTF-8"_L1, Qt::CaseInsensitive)) env.insert(u"LC_CTYPE"_s, u"C.UTF-8"_s);
    env.remove(u"GLOS_HELLO"_s);
    if (hello) env.insert(u"GLOS_HELLO"_s, u"1"_s); // terminal.bash opens with a look around
    for (const auto &k : {u"LINES"_s, u"COLUMNS"_s, u"VTE_VERSION"_s}) env.remove(k);
    QList<QByteArray> pairs;
    for (const auto &k : env.keys()) pairs << (k + u'=' + env.value(k)).toLocal8Bit();
    // Everything is made ready before the split: after it only the simplest calls are safe.
    QList<char *> argv, envp;
    for (auto &w : words) argv << w.data();
    for (auto &p : pairs) envp << p.data();
    argv << nullptr; envp << nullptr;
    const QByteArray dir = QFile::encodeName(QFileInfo(m_start).isDir() ? m_start : QDir::homePath()), home = QFile::encodeName(QDir::homePath());
    winsize size{ushort(m_vt.rows()), ushort(m_vt.cols()), ushort(m_vt.cols() * m_cw), ushort(m_vt.rows() * m_ch)};
    const pid_t pid = forkpty(&m_master, nullptr, nullptr, &size);
    if (pid == 0) {
        for (int s : {SIGPIPE, SIGINT, SIGQUIT, SIGTERM, SIGCHLD, SIGHUP, SIGTSTP}) signal(s, SIG_DFL);
        sigset_t none; sigemptyset(&none); sigprocmask(SIG_SETMASK, &none, nullptr);
        if (chdir(dir.constData()) != 0 && chdir(home.constData()) != 0) {}
        execve(shell.constData(), argv.data(), envp.data());
        _exit(127);
    }
    if (pid < 0) { m_master = -1; emit ended(); return; }
    m_pid = pid;
    fcntl(m_master, F_SETFL, fcntl(m_master, F_GETFL) | O_NONBLOCK);
    fcntl(m_master, F_SETFD, FD_CLOEXEC);
    m_in = std::make_unique<QSocketNotifier>(m_master, QSocketNotifier::Read);
    m_out = std::make_unique<QSocketNotifier>(m_master, QSocketNotifier::Write);
    m_out->setEnabled(false);
    connect(m_in.get(), &QSocketNotifier::activated, this, &Screen::readMore);
    connect(m_out.get(), &QSocketNotifier::activated, this, &Screen::flush);
    m_lastFolder = folder();
}
void Screen::readMore() {
    static thread_local QByteArray room(65536, 0);
    for (int round = 0; round < 8; ++round) { // then the window gets a turn
        const ssize_t n = read(m_master, room.data(), room.size());
        if (n > 0) { m_vt.write(QByteArray::fromRawData(room.constData(), n)); continue; }
        if (n < 0 && errno == EINTR) continue;
        if (n < 0 && errno == EAGAIN) break;
        m_in->setEnabled(false); // the shell has gone
        m_out->setEnabled(false);
        after();
        emit ended();
        return;
    }
    after();
}
void Screen::push(const QByteArray &data) { if (m_master < 0 || data.isEmpty()) return; m_queue += data; flush(); }
void Screen::flush() {
    while (!m_queue.isEmpty()) {
        const ssize_t n = ::write(m_master, m_queue.constData(), m_queue.size());
        if (n > 0) { m_queue.remove(0, n); continue; }
        if (n < 0 && errno == EINTR) continue;
        if (n < 0 && errno != EAGAIN) m_queue.clear();
        break;
    }
    if (m_out) m_out->setEnabled(!m_queue.isEmpty());
}
void Screen::after() {
    const QString typed = m_vt.typed();
    const bool asking = this->asking();
    if (typed != m_typed || !m_ending.isEmpty()) { m_typed = typed; m_ending.clear(); emit typedChanged(); }
    else emit typedChanged(); // the cursor may have moved
    if (asking != m_lastState || m_vt.alt() != m_lastAlt) { m_lastState = asking; m_lastAlt = m_vt.alt(); if (m_vt.alt()) m_scroll = 0; emit stateChanged(); }
    if (m_vt.title != m_lastTitle) { m_lastTitle = m_vt.title; emit titleChanged(); }
    if (folder() != m_lastFolder) { m_lastFolder = folder(); emit folderChanged(); }
    m_scroll = qBound(0.0, m_scroll, maxScroll());
    m_blink = true;
    if (m_beat.isActive()) m_beat.start();
    emit scrolled();
    if (!m_vt.waiting) update();
    else QTimer::singleShot(150, this, [this] { update(); }); // it said it is not ready, but never wait for long
    updateInputMethod(Qt::ImCursorRectangle);
}
bool Screen::busy() {
    if (m_master < 0 || !m_in || !m_in->isEnabled()) return false;
    const pid_t front = tcgetpgrp(m_master);
    return front > 0 && (m_alone || front != m_pid); // a command on its own takes the shell's place
}

// ---- Sizes
void Screen::setLight(bool l) { if (l == m_light) return; m_light = m_vt.light = l; m_fontNew = true; emit lightChanged(); update(); }
void Screen::setLetters(qreal s) { if (qFuzzyCompare(s, m_size)) return; m_size = s; measure(); fit(); emit lettersChanged(); update(); }
void Screen::measure() {
    m_font = QFont(QStringList{u"Adwaita Mono"_s, u"Cascadia Mono"_s, u"FreeMono"_s});
    m_font.setPointSizeF(m_size * 0.75);
    m_font.setStyleHint(QFont::Monospace);
    m_font.setFixedPitch(true);
    m_font.setHintingPreference(QFont::PreferNoHinting);
    m_font.setStyleStrategy(QFont::NoFontMerging);
    m_font.setFeature("calt", 0); // letters stay on their own places
    m_font.setFeature("liga", 0);
    m_bold = m_font;
    m_bold.setWeight(QFont::Bold);
    const QFontMetricsF f(m_font);
    m_cw = f.horizontalAdvance(u'0');
    // whole dots of the screen, so all lines are equally sharp
    const qreal dots = window() ? window()->effectiveDevicePixelRatio() : 1.0;
    m_ch = std::round(m_size * 1.56 * dots) / dots;
    m_base = std::round((m_ch - f.ascent() - f.descent()) / 2 * dots) / dots;
    m_fontNew = true;
}
void Screen::fit() {
    if (width() < 40 || height() < 30) return;
    const int cols = qMax(10, int((width() - 2 * Left) / m_cw)), rows = qMax(2, int((height() - 2 * Top + 4) / m_ch));
    if (cols == m_vt.cols() && rows == m_vt.rows()) return;
    m_marked = false;
    m_vt.resize(cols, rows);
    if (m_master >= 0) { winsize s{ushort(rows), ushort(cols), ushort(cols * m_cw), ushort(rows * m_ch)}; ioctl(m_master, TIOCSWINSZ, &s); }
    emit scrolled();
    update();
}
void Screen::geometryChange(const QRectF &now, const QRectF &before) { QQuickItem::geometryChange(now, before); if (now.size() != before.size()) { fit(); emit scrolled(); update(); } }
void Screen::itemChange(ItemChange change, const ItemChangeData &data) {
    if (change == ItemDevicePixelRatioHasChanged || change == ItemSceneChange) { measure(); fit(); update(); }
    QQuickItem::itemChange(change, data);
}
int Screen::lastLine() const {
    int n = m_vt.lines().size() - 1;
    const int cursor = m_vt.base() + m_vt.row();
    while (n > cursor && m_vt.lines()[n].used() == 0 && m_vt.lines()[n].extras.isEmpty()) --n;
    return n;
}
qreal Screen::over() const {
    if (m_vt.alt()) return 0;
    qreal h = 2 * Top;
    for (int i = m_vt.base(), e = lastLine(); i <= e; ++i) h += m_ch + (i > m_vt.base() ? gapOver(i) : 0);
    return qMax(0.0, h - height());
}
qreal Screen::maxScroll() const {
    if (m_vt.alt()) return 0;
    qreal h = over();
    for (int i = 1, b = m_vt.base(); i <= b; ++i) h += m_ch + gapOver(i);
    return h;
}
void Screen::setContentY(qreal y) {
    const qreal s = qBound(0.0, maxScroll() - y, maxScroll());
    if (s == m_scroll) return;
    m_scroll = s;
    emit scrolled();
    update();
}
QList<QPair<int, qreal>> Screen::visibleLines() const {
    QList<QPair<int, qreal>> l;
    const auto &all = m_vt.lines();
    int i = m_vt.base();
    qreal y = Top - over() + m_scroll;
    while (i > 0 && y > -m_ch && m_scroll > 0) { y -= m_ch + gapOver(i); --i; }
    for (; i < all.size() && y < height(); ++i) {
        if (y > -13 * m_ch) l << qMakePair(i, y); // a picture may be 12 lines tall
        if (i + 1 < all.size()) y += m_ch + gapOver(i + 1);
    }
    return l;
}

// ---- Drawing
QSGNode *Screen::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *root = old;
    if (!root) { root = new QSGNode; root->appendChildNode(new QSGNode); root->appendChildNode(new Rows); root->appendChildNode(new QSGNode); }
    QSGNode *under = root->childAtIndex(0), *top = root->childAtIndex(2);
    auto *rows = static_cast<Rows *>(root->childAtIndex(1));
    const auto clear = [](QSGNode *n) { while (auto *c = n->firstChild()) { n->removeChildNode(c); delete c; } };
    clear(under); clear(top);
    if (m_fontNew) { clear(rows); rows->known.clear(); m_fontNew = false; }
    const qreal dots = window()->effectiveDevicePixelRatio();
    const auto rect = [&](QSGNode *to, QRectF r, QColor c) {
        if (r.width() <= 0 || r.height() <= 0) return;
        auto *n = window()->createRectangleNode();
        n->setRect(r);
        n->setColor(c);
        to->appendChildNode(n);
    };
    const auto words = [&](QSGNode *to, QPointF at, const QString &s, const QFont &f, const QList<QTextLayout::FormatRange> &ranges, QColor c) {
        QTextLayout layout(s, f);
        QTextOption o;
        o.setWrapMode(QTextOption::NoWrap);
        o.setFlags(QTextOption::IncludeTrailingSpaces);
        layout.setTextOption(o);
        layout.setFormats(ranges);
        layout.beginLayout();
        layout.createLine();
        layout.endLayout();
        auto *n = window()->createTextNode();
        n->setColor(c);
        n->setRenderType(window()->textRenderType() == QQuickWindow::NativeTextRendering ? QSGTextNode::NativeRendering : QSGTextNode::QtRendering);
        n->setViewport(QRectF(0, 0, width(), height() + 200));
        n->addTextLayout(at, &layout);
        to->appendChildNode(n);
    };
    const auto snap = [&](qreal v) { return std::round(v * dots) / dots; };
    const auto letter = [this](quint32 v) { return m_light ? colour(v, DayInk, dayLetters) : colour(v, Ink); };
    const auto behind = [this](quint32 v) { return m_light ? colour(v, DayPage, dayBehind) : colour(v, Ink); };

    QHash<QPair<quint64, qint64>, QSGTransformNode *> next;
    const auto seen = visibleLines();
    const auto &all = m_vt.lines();
    for (const auto &[i, y] : seen) {
        const Line &l = all[i];
        const QPair<quint64, qint64> key{l.rev, i + m_vt.dropped()};
        QSGTransformNode *node = rows->known.take(key);
        if (!node) {
            node = new QSGTransformNode;
            const int n = l.used();
            const auto side = [&](int col) { return snap(Left + col * m_cw); };
            // backgrounds
            for (int c = 0; c < l.cells.size();) {
                const Cell &a = l.cells[c];
                int e = c + 1;
                const bool turned = a.attr & Cell::Inverse;
                while (e < l.cells.size() && l.cells[e].bg == a.bg && l.cells[e].fg == a.fg && (l.cells[e].attr & Cell::Inverse) == (a.attr & Cell::Inverse)) ++e;
                if (turned || a.bg) rect(node, QRectF(side(c), 0, side(e) - side(c), m_ch), turned ? letter(a.fg) : behind(a.bg));
                c = e;
            }
            // pictures, bars and dots from 'glos'
            for (const Extra &x : l.extras) {
                const QRectF room(Left + x.col * m_cw, 0, x.cols * m_cw, x.rows * m_ch);
                const auto pill = [&](QRectF r, QColor c) { // rounded, as a picture
                    QImage im(QSizeF(r.size() * dots).toSize().expandedTo({1, 1}), QImage::Format_ARGB32_Premultiplied); im.fill(0);
                    QPainter q(&im); q.setRenderHint(QPainter::Antialiasing); q.setPen(Qt::NoPen); q.setBrush(c); q.drawRoundedRect(im.rect(), im.height() / 2.0, im.height() / 2.0); q.end();
                    auto *t = window()->createImageNode(); t->setTexture(window()->createTextureFromImage(im)); t->setOwnsTexture(true); t->setRect(r); node->appendChildNode(t); };
                if (x.kind == Extra::Picture) {
                    QImage &im = m_pictures[x.name];
                    if (im.isNull()) im = QImage(u"/usr/share/glos/shell/icons/pic-"_s + x.name + u".png"_s);
                    if (im.isNull()) continue;
                    const qreal pad = x.rows > 1 ? 2 : 0;
                    const QSizeF s = QSizeF(im.size()).scaled(x.rows > 1 ? QSizeF(room.width(), room.height() - 2 * pad) : QSizeF(m_ch, m_ch - 1), Qt::KeepAspectRatio);
                    auto *t = window()->createImageNode();
                    t->setTexture(window()->createTextureFromImage(im.scaled((s * dots).toSize(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation)));
                    t->setOwnsTexture(true);
                    t->setRect(QRectF(QPointF(snap(room.x()), snap((room.height() - s.height()) / 2)), s));
                    node->appendChildNode(t);
                } else if (x.kind == Extra::Bar) {
                    pill(QRectF(room.x(), m_ch / 2 - 4.5, room.width(), 9), m_light ? QColor(0, 70, 130, 38) : QColor(255, 255, 255, 33));
                    if (x.share > 0) pill(QRectF(room.x(), m_ch / 2 - 4.5, qMax(9.0, room.width() * x.share), 9), m_light ? QColor(x.name).darker(125) : QColor(x.name));
                } else {
                    pill(QRectF(room.x(), m_ch / 2 - 6.5, 13, 13), m_light ? QColor(x.name).darker(125) : QColor(x.name));
                }
            }
            // letters: together where they stand on even steps, one by one where they do not
            const auto shade = [&](const Cell &a, bool drawn = false) { // 'drawn': part of a picture made of blocks, which keeps its colours
                const bool turned = a.attr & Cell::Inverse;
                QColor c = turned ? (a.bg || m_light ? behind(a.bg) : QColor(16, 22, 30)) : letter(a.fg);
                if (m_light && !drawn && (exact(a.fg) || exact(a.bg))) c = readable(c, turned ? letter(a.fg) : a.bg ? behind(a.bg) : QColor::fromRgba(DayGlass));
                if (a.attr & Cell::Dim) c.setAlphaF(m_light ? 0.74 : 0.62);
                if (a.attr & Cell::Hidden) c.setAlphaF(0);
                return c;
            };
            const auto style = [&](const Cell &a, int from, int len) { QTextLayout::FormatRange r; r.start = from; r.length = len; r.format.setForeground(shade(a)); if (a.attr & Cell::Bold) r.format.setFontWeight(QFont::Bold); r.format.setFontItalic(a.attr & Cell::Italic); r.format.setFontUnderline(a.attr & Cell::Under); r.format.setFontStrikeOut(a.attr & Cell::Strike); return r; };
            QString run;
            QList<QTextLayout::FormatRange> ranges;
            int from = 0, blanks = 0;
            const auto finish = [&] { if (run.size() > blanks || !ranges.isEmpty()) words(node, {Left + from * m_cw, m_base}, run, m_font, ranges, letter(0)); run.clear(); ranges.clear(); blanks = 0; };
            for (int c = 0; c < n; ++c) {
                const Cell &a = l.cells[c];
                if (a.attr & Cell::Tail) { finish(); from = c + 1; continue; }
                int w[4] = {};
                const char32_t ch = a.ch;
                const bool shape = ch >= 0x2500 && ch < 0x25A0 && (boxShape(ch, w) || (ch >= 0x2580 && ch <= 0x259F));
                const bool plain = ch < 0x250 && !(a.attr & Cell::Wide);
                if (plain) {
                    if (run.isEmpty()) from = c;
                    const bool styled = ch && ch != ' ' ? true : a.attr & (Cell::Under | Cell::Strike);
                    if (styled) {
                        if (!ranges.isEmpty() && ranges.last().start + ranges.last().length == run.size() && c > from && l.cells[c - 1].fg == a.fg && l.cells[c - 1].bg == a.bg && l.cells[c - 1].attr == a.attr) ++ranges.last().length;
                        else ranges << style(a, run.size(), 1);
                    }
                    run += ch ? QChar(char16_t(ch)) : u' ';
                    if (!ch) ++blanks;
                    continue;
                }
                finish();
                from = c + 1;
                const QColor ink = shade(a, shape && ch >= 0x2580);
                const qreal x0 = side(c), x1 = side(c + 1), mx = snap((x0 + x1) / 2), my = snap(m_ch / 2), thin = qMax(1.0, std::round(1.1 * dots)) / dots;
                if (shape && ch < 0x2580) {
                    const auto thick = [&](int v) { return v == 2 ? 2 * thin : thin; };
                    const auto level = [&](int v, qreal a0, qreal a1) { if (!v) return; if (v == 3) { rect(node, {a0, my - 1.5 * thin, a1 - a0, thin}, ink); rect(node, {a0, my + 1.5 * thin, a1 - a0, thin}, ink); } else rect(node, {a0, my, a1 - a0, thick(v)}, ink); };
                    const auto up = [&](int v, qreal b0, qreal b1) { if (!v) return; if (v == 3) { rect(node, {mx - 1.5 * thin, b0, thin, b1 - b0}, ink); rect(node, {mx + 1.5 * thin, b0, thin, b1 - b0}, ink); } else rect(node, {mx, b0, thick(v), b1 - b0}, ink); };
                    level(w[0], x0, mx + thin); level(w[1], mx, x1); up(w[2], 0, my + thin); up(w[3], my, m_ch);
                } else if (shape) {
                    const qreal wide = x1 - x0;
                    const int k = ch - 0x2580;
                    if (k == 0) rect(node, {x0, 0, wide, snap(m_ch / 2)}, ink);
                    else if (k <= 8) { const qreal h = snap(m_ch * k / 8); rect(node, {x0, m_ch - h, wide, h}, ink); }
                    else if (k <= 15) rect(node, {x0, 0, wide * (16 - k) / 8, m_ch}, ink);
                    else if (k == 16) rect(node, {mx, 0, x1 - mx, m_ch}, ink);
                    else if (k <= 19) { QColor s = ink; s.setAlphaF(s.alphaF() * (k - 16) * 0.25); rect(node, {x0, 0, wide, m_ch}, s); }
                    else if (k == 20) rect(node, {x0, 0, wide, snap(m_ch / 8)}, ink);
                    else if (k == 21) rect(node, {x1 - wide / 8, 0, wide / 8, m_ch}, ink);
                    else { // quarters: left above, right above, left below, right below
                        static const int q[] = {4, 8, 1, 13, 9, 7, 11, 2, 6, 14};
                        const int b = q[k - 22];
                        if (b & 1) rect(node, {x0, 0, mx - x0, my}, ink);
                        if (b & 2) rect(node, {mx, 0, x1 - mx, my}, ink);
                        if (b & 4) rect(node, {x0, my, mx - x0, m_ch - my}, ink);
                        if (b & 8) rect(node, {mx, my, x1 - mx, m_ch - my}, ink);
                    }
                } else {
                    const QString s = m_vt.text(a);
                    QFont f = m_font;
                    f.setStyleStrategy(QFont::PreferDefault); // others may help with letters this one lacks
                    const qreal room = m_cw * (a.attr & Cell::Wide ? 2 : 1), need = QFontMetricsF(f).horizontalAdvance(s);
                    if (need > room * 1.25) f.setPointSizeF(f.pointSizeF() * room / need * 1.1);
                    words(node, {Left + c * m_cw, m_base}, s, f, {style(a, 0, s.size())}, ink);
                }
            }
            finish();
            rows->appendChildNode(node);
        }
        QMatrix4x4 m;
        m.translate(0, snap(y));
        if (node->matrix() != m) { node->setMatrix(m); node->markDirty(QSGNode::DirtyMatrix); }
        next.insert(key, node);
    }
    for (auto *n : std::as_const(rows->known)) { rows->removeChildNode(n); delete n; }
    rows->known = next;

    // the marked words
    if (m_marked) {
        const Spot a = qMin(m_a, m_b), b = qMax(m_a, m_b);
        for (const auto &[i, y] : seen) {
            const qint64 line = i + m_vt.dropped();
            if (line < a.line || line > b.line) continue;
            const int c0 = line == a.line ? a.col : 0, c1 = line == b.line ? b.col : all[i].wrapped ? m_vt.cols() : qMin(m_vt.cols(), all[i].used() + 1);
            rect(under, {Left + c0 * m_cw, snap(y), (c1 - c0) * m_cw, m_ch}, m_light ? QColor(50, 145, 235, 88) : QColor(90, 180, 245, 105));
        }
    }
    // the cursor and the grey ending
    if (m_vt.showCursor) {
        const int line = m_vt.base() + m_vt.row();
        for (const auto &[i, y] : seen) {
            if (i != line) continue;
            const qreal x = snap(Left + m_vt.col() * m_cw), w = m_cw, yy = snap(y), t = qMax(1.0, std::round(1.4 * dots)) / dots;
            const QColor c = m_light ? QColor(0, 100, 190) : QColor(166, 226, 255);
            const int s = m_vt.cursorShape;
            if (!m_ending.isEmpty() && asking() && atEnd()) {
                const QString fits = m_ending.left(m_vt.cols() - m_vt.col());
                words(top, {Left + m_vt.col() * m_cw, yy + m_base}, fits, m_font, {}, m_light ? QColor(50, 80, 108, 190) : QColor(192, 205, 214, 165));
            }
            const bool alive = hasActiveFocus() && window()->isActive();
            if (!alive) { rect(top, {x, yy + 2, w, t}, c); rect(top, {x, yy + m_ch - 2 - t, w, t}, c); rect(top, {x, yy + 2, t, m_ch - 4}, c); rect(top, {x + w - t, yy + 2, t, m_ch - 4}, c); }
            else if (m_blink || m_scroll > 0) {
                if (s == 3 || s == 4) rect(top, {x, yy + m_ch - 3, w, 2}, c);
                else if (s == 1 || s == 2 || (s == 0 && m_vt.alt())) { QColor half = c; half.setAlphaF(0.55); rect(top, {x, yy + 1, w, m_ch - 2}, half); }
                else rect(top, {x - t / 2, yy + 2, qMax(2.0, t), m_ch - 4}, c);
            }
        }
    }
    return root;
}

// ---- Marking and copying
Screen::Spot Screen::spotAt(qreal x, qreal y, bool half) const {
    const auto seen = visibleLines();
    if (seen.isEmpty()) return {};
    int line = seen.first().first;
    for (const auto &[i, top] : seen) if (y >= top) line = i;
    return {line + m_vt.dropped(), qBound(0, int((x - Left) / m_cw + (half ? 0.5 : 0)), m_vt.cols() - (half ? 0 : 1))};
}
void Screen::mark(Spot a, Spot b) {
    m_a = a; m_b = b;
    m_marked = a != b;
    emit chosenChanged();
    update();
}
QString Screen::chosen() const {
    if (!m_marked) return {};
    const Spot a = qMin(m_a, m_b), b = qMax(m_a, m_b);
    QString s;
    const auto &all = m_vt.lines();
    for (qint64 l = qMax(a.line, m_vt.dropped()); l <= b.line; ++l) {
        const int i = l - m_vt.dropped();
        if (i >= all.size()) break;
        QString t = m_vt.text(i, l == a.line ? a.col : 0, l == b.line ? b.col : -1);
        if (!all[i].wrapped) while (t.endsWith(u' ')) t.chop(1);
        s += t;
        if (l != b.line && !all[i].wrapped) s += u'\n';
    }
    return s;
}
void Screen::copy() { if (const QString s = chosen(); !s.isEmpty()) QGuiApplication::clipboard()->setText(s); }
void Screen::chooseAll() { mark({m_vt.dropped(), 0}, {m_vt.dropped() + lastLine(), m_vt.cols()}); }
void Screen::wipe() {
    if (m_vt.alt()) return;
    m_scroll = 0;
    m_marked = false;
    if (asking()) push("\x0c"); // the shell asks again at the top
    QTimer::singleShot(60, this, [this] { m_vt.clearHistory(); after(); });
}
QString Screen::linkAt(qreal x, qreal y) const {
    const Spot p = spotAt(x, y);
    static const QRegularExpression link(u"https?://[^\\s\"'<>\u201c\u201d]+[^\\s\"'<>\u201c\u201d.,;:!?)\\]]"_s);
    // letters and places are the same on lines without wide letters, which is where links are
    const auto t = m_vt.text(p.line - m_vt.dropped());
    for (auto it = link.globalMatch(t); it.hasNext();) { const auto m = it.next(); if (p.col >= m.capturedStart() && p.col < m.capturedEnd()) return m.captured(); }
    return {};
}

// ---- The mouse
bool Screen::tellMouse(QPointF at, int button, bool down, bool move, Qt::KeyboardModifiers mods) {
    if (!m_vt.mouse || mods & Qt::ShiftModifier || m_scroll > 0) return false;
    if (move && (m_vt.mouse == 1000 || (m_vt.mouse == 1002 && button == 3))) return true;
    const int row = qBound(0, int((at.y() - Top + over()) / m_ch), m_vt.rows() - 1), col = qBound(0, int((at.x() - Left) / m_cw), m_vt.cols() - 1);
    if (move && QPoint(col, row) == m_lastCell) return true;
    m_lastCell = {col, row};
    const int code = button + (move ? 32 : 0) + (mods & Qt::AltModifier ? 8 : 0) + (mods & Qt::ControlModifier ? 16 : 0);
    if (m_vt.mouseSgr) push("\x1b[<" + QByteArray::number(code) + ';' + QByteArray::number(col + 1) + ';' + QByteArray::number(row + 1) + (down ? 'M' : 'm'));
    else if (col < 223 && row < 223) push("\x1b[M" + QByteArray(1, char(32 + (down ? code : (code & ~3) | 3))) + char(33 + col) + char(33 + row));
    return true;
}
static int numberOf(Qt::MouseButton b) { return b == Qt::LeftButton ? 0 : b == Qt::MiddleButton ? 1 : 2; }
// A finger scrolls; held down it is the right button.
static bool finger(const QMouseEvent *e) { return e->device() && e->device()->type() == QInputDevice::DeviceType::TouchScreen; }
void Screen::mousePressEvent(QMouseEvent *e) {
    forceActiveFocus(Qt::MouseFocusReason);
    e->accept();
    if (finger(e)) { m_finger = e->position(); m_touch = 1; m_wheel = 0; setKeepMouseGrab(true); m_hold.start(); return; }
    if (tellMouse(e->position(), numberOf(e->button()), true, false, e->modifiers())) { m_lastButton = numberOf(e->button()); return; }
    if (e->button() == Qt::RightButton) { emit menuWanted(e->position().x(), e->position().y()); return; }
    if (e->button() == Qt::MiddleButton) { paste(QGuiApplication::clipboard()->text(QClipboard::Selection)); return; }
    if (e->modifiers() & Qt::ControlModifier) if (const QString l = linkAt(e->position().x(), e->position().y()); !l.isEmpty()) { QProcess::startDetached(u"xdg-open"_s, {l}); return; }
    const bool third = m_grain == 1 && m_click.isValid() && m_click.elapsed() < 350;
    m_grain = third ? 2 : 0;
    m_marking = true;
    const Spot p = spotAt(e->position().x(), e->position().y(), !third);
    if (third) { m_first = {p.line, 0}; m_firstEnd = {p.line, m_vt.cols()}; mark(m_first, m_firstEnd); }
    else if (e->modifiers() & Qt::ShiftModifier && m_marked) mark(m_a, p);
    else { m_first = m_firstEnd = p; mark(p, p); }
}
void Screen::mouseDoubleClickEvent(QMouseEvent *e) {
    if (finger(e) || e->button() != Qt::LeftButton || (m_vt.mouse && !(e->modifiers() & Qt::ShiftModifier))) { mousePressEvent(e); return; }
    e->accept();
    m_grain = 1;
    m_marking = true;
    m_click.start();
    const Spot p = spotAt(e->position().x(), e->position().y());
    const auto &cells = m_vt.lines()[p.line - m_vt.dropped()].cells;
    const auto word = [&](int c) { const char32_t ch = cells[c].ch; return cells[c].attr & Cell::Tail || (ch && (ch >= 0x80 || QChar(char16_t(ch)).isLetterOrNumber() || u"-_./~+@%#=:"_s.contains(QChar(char16_t(ch))))); };
    int a = p.col, b = p.col + 1;
    if (word(p.col)) { while (a > 0 && word(a - 1)) --a; while (b < cells.size() && word(b)) ++b; }
    m_first = {p.line, a}; m_firstEnd = {p.line, b};
    mark(m_first, m_firstEnd);
}
void Screen::mouseMoveEvent(QMouseEvent *e) {
    if (m_touch) {
        const qreal d = e->position().y() - m_finger.y();
        if (m_touch == 3 || (m_touch == 1 && (e->position() - m_finger).manhattanLength() < 9)) return;
        m_hold.stop();
        m_touch = 2;
        m_finger = e->position();
        roll(d, m_finger, e->modifiers());
        return;
    }
    if (m_lastButton >= 0) { tellMouse(e->position(), m_lastButton, true, true, e->modifiers()); return; }
    if (!m_marking) return;
    const Spot p = spotAt(e->position().x(), e->position().y(), m_grain == 0);
    if (m_grain == 0) mark(m_first, p);
    else if (m_grain == 2) p.line >= m_first.line ? mark(m_first, {p.line, m_vt.cols()}) : mark({p.line, 0}, m_firstEnd);
    else p < m_first ? mark(p, m_firstEnd) : mark(m_first, qMax(m_firstEnd, Spot{p.line, p.col + 1}));
    const bool out = e->position().y() < 0 || e->position().y() > height();
    if (out != m_drift.isActive()) out ? m_drift.start() : m_drift.stop();
}
void Screen::mouseReleaseEvent(QMouseEvent *e) {
    if (m_touch) {
        m_hold.stop();
        setKeepMouseGrab(false);
        if (m_touch == 1) { if (tellMouse(m_finger, 0, true, false, e->modifiers())) tellMouse(m_finger, 0, false, false, e->modifiers()); else mark({}, {}); }
        m_touch = 0;
        return;
    }
    if (m_lastButton >= 0) { tellMouse(e->position(), m_lastButton, false, false, e->modifiers()); m_lastButton = -1; return; }
    m_marking = false;
    m_drift.stop();
    if (m_marked && QGuiApplication::clipboard()->supportsSelection()) QGuiApplication::clipboard()->setText(chosen(), QClipboard::Selection);
}
void Screen::hoverMoveEvent(QHoverEvent *e) {
    if (m_vt.mouse == 1003) tellMouse(e->position(), 3, true, true, e->modifiers());
    setCursor(m_vt.mouse ? Qt::ArrowCursor : e->modifiers() & Qt::ControlModifier && !linkAt(e->position().x(), e->position().y()).isEmpty() ? Qt::PointingHandCursor : Qt::IBeamCursor);
}
void Screen::wheelEvent(QWheelEvent *e) {
    e->accept();
    const bool wheel = e->phase() == Qt::NoScrollPhase || e->pixelDelta().isNull(); // a wheel tells of pixels too, but of too few
    const qreal d = wheel ? e->angleDelta().y() / 120.0 * 3 * m_ch : e->pixelDelta().y();
    if (e->modifiers() & Qt::ControlModifier) { // a touchpad says it in many small pieces
        m_grow += wheel ? e->angleDelta().y() / 120.0 : e->pixelDelta().y() / 30.0;
        if (std::abs(m_grow) >= 1) { setLetters(qBound(9.0, m_size + (m_grow > 0 ? 1.5 : -1.5), 30.0)); m_grow = 0; }
        return;
    }
    roll(d, e->position(), e->modifiers());
}
void Screen::roll(qreal d, QPointF at, Qt::KeyboardModifiers mods) {
    if (m_vt.alt() || (m_vt.mouse && !(mods & Qt::ShiftModifier))) {
        m_wheel += d;
        for (; std::abs(m_wheel) >= m_ch; m_wheel += m_wheel > 0 ? -m_ch : m_ch)
            if (!tellMouse(at, m_wheel > 0 ? 64 : 65, true, false, mods)) push(m_wheel > 0 ? (m_vt.appKeys ? "\x1bOA" : "\x1b[A") : (m_vt.appKeys ? "\x1bOB" : "\x1b[B"));
        return;
    }
    setContentY(contentY() - d);
}

// ---- Keys
QByteArray Screen::keyBytes(QKeyEvent *e) const {
    const auto mods = e->modifiers();
    const bool shift = mods & Qt::ShiftModifier, alt = mods & Qt::AltModifier, ctrl = mods & Qt::ControlModifier;
    const int m = 1 + (shift ? 1 : 0) + (alt ? 2 : 0) + (ctrl ? 4 : 0);
    const QByteArray mod = QByteArray::number(m);
    const auto letter = [&](char c) { return m > 1 ? "\x1b[1;" + mod + c : QByteArray(m_vt.appKeys ? "\x1bO" : "\x1b[") + c; };
    const auto number = [&](int n) { return "\x1b[" + QByteArray::number(n) + (m > 1 ? ";" + mod : QByteArray()) + '~'; };
    const auto early = [&](char c) { return m > 1 ? "\x1b[1;" + mod + c : QByteArray("\x1bO") + c; };
    const QByteArray before = alt ? "\x1b" : "";
    switch (e->key()) {
    case Qt::Key_Up: return letter('A'); case Qt::Key_Down: return letter('B'); case Qt::Key_Right: return letter('C'); case Qt::Key_Left: return letter('D');
    case Qt::Key_Home: return letter('H'); case Qt::Key_End: return letter('F');
    case Qt::Key_Insert: return number(2); case Qt::Key_Delete: return number(3); case Qt::Key_PageUp: return number(5); case Qt::Key_PageDown: return number(6);
    case Qt::Key_F1: return early('P'); case Qt::Key_F2: return early('Q'); case Qt::Key_F3: return early('R'); case Qt::Key_F4: return early('S');
    case Qt::Key_F5: return number(15); case Qt::Key_F6: return number(17); case Qt::Key_F7: return number(18); case Qt::Key_F8: return number(19);
    case Qt::Key_F9: return number(20); case Qt::Key_F10: return number(21); case Qt::Key_F11: return number(23); case Qt::Key_F12: return number(24);
    case Qt::Key_Return: case Qt::Key_Enter: return before + '\r';
    case Qt::Key_Escape: return before + '\x1b';
    case Qt::Key_Backspace: return before + (ctrl ? '\x17' : '\x7f');
    case Qt::Key_Tab: return before + '\t';
    case Qt::Key_Backtab: return "\x1b[Z";
    }
    if (ctrl) {
        const int k = e->key();
        if (k >= Qt::Key_A && k <= Qt::Key_Z) return before + char(k - Qt::Key_A + 1);
        if (k == Qt::Key_Space || k == Qt::Key_At || k == Qt::Key_2) return before + QByteArray(1, '\0');
        if (k == Qt::Key_BracketLeft) return before + '\x1b';
        if (k == Qt::Key_Backslash) return before + '\x1c';
        if (k == Qt::Key_BracketRight) return before + '\x1d';
        if (k == Qt::Key_Underscore || k == Qt::Key_Slash || k == Qt::Key_Minus) return before + '\x1f';
    }
    const QString t = e->text();
    return t.isEmpty() || (t[0].unicode() < 32) ? QByteArray() : before + t.toUtf8();
}
void Screen::keyPressEvent(QKeyEvent *e) {
    const bool ctrl = e->modifiers() == Qt::ControlModifier, both = e->modifiers() == (Qt::ControlModifier | Qt::ShiftModifier), shift = e->modifiers() == Qt::ShiftModifier;
    e->accept();
    if ((both && e->key() == Qt::Key_C) || (ctrl && e->key() == Qt::Key_C && m_marked)) { copy(); mark({}, {}); return; }
    if ((both && e->key() == Qt::Key_V) || (ctrl && e->key() == Qt::Key_V && !m_vt.alt()) || (shift && e->key() == Qt::Key_Insert)) { pasteHeld(); return; }
    if (both && e->key() == Qt::Key_A) { chooseAll(); return; }
    if (!m_vt.alt() && shift && (e->key() == Qt::Key_PageUp || e->key() == Qt::Key_PageDown)) { setContentY(contentY() + (e->key() == Qt::Key_PageUp ? -1 : 1) * (height() - 2 * m_ch)); return; }
    if (!m_ending.isEmpty() && asking() && atEnd() && e->modifiers() == Qt::NoModifier && (e->key() == Qt::Key_Tab || e->key() == Qt::Key_Right)) { send(m_ending); return; }
    const QByteArray b = keyBytes(e);
    if (b.isEmpty()) { e->ignore(); return; }
    if (m_marked) mark({}, {});
    if (m_scroll > 0) { m_scroll = 0; emit scrolled(); }
    push(b);
}
void Screen::inputMethodEvent(QInputMethodEvent *e) { if (!e->commitString().isEmpty()) push(e->commitString().toUtf8()); e->accept(); }
QVariant Screen::inputMethodQuery(Qt::InputMethodQuery q) const {
    if (q == Qt::ImEnabled) return true;
    if (q == Qt::ImHints) return int(Qt::ImhNoPredictiveText | Qt::ImhNoAutoUppercase);
    if (q == Qt::ImCursorRectangle) for (const auto &[i, y] : visibleLines()) if (i == m_vt.base() + m_vt.row()) return QRectF(Left + m_vt.col() * m_cw, y, 1, m_ch);
    return QQuickItem::inputMethodQuery(q);
}
void Screen::send(const QString &text) { push(text.toUtf8()); }
void Screen::paste(const QString &text) {
    // Nothing hidden may come along: only words, tabs and line ends.
    QString clean;
    for (const QChar c : text) if (c == u'\n' || c == u'\t' || (c.unicode() >= 32 && c.unicode() != 127 && !(c.unicode() >= 0x80 && c.unicode() < 0xA0))) clean += c;
    if (clean.isEmpty()) return;
    clean.replace(u'\n', u'\r');
    m_scroll = 0;
    if (m_vt.bracketed) push("\x1b[200~" + clean.toUtf8() + "\x1b[201~");
    else push(clean.toUtf8());
}
void Screen::pasteHeld() { paste(QGuiApplication::clipboard()->text()); }
void Screen::fill(const QString &line) { if (asking()) push("\x05\x15" + line.toUtf8()); forceActiveFocus(); } // to the end, wipe, type
void Screen::focusInEvent(QFocusEvent *) { m_blink = true; m_beat.start(); if (m_vt.focusTold) push("\x1b[I"); update(); }
void Screen::focusOutEvent(QFocusEvent *) { m_beat.stop(); if (m_vt.focusTold) push("\x1b[O"); update(); }
