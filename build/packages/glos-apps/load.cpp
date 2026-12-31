#include "load.h"
#include "exe.h"
#include <QDir>
#include <QFile>
#include <QIcon>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <cmath>
#include <csignal>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <sys/un.h>
#include <unistd.h>

using namespace Qt::StringLiterals;
using Who = QHash<QString, QList<QPair<int, qulonglong>>>;

namespace {
QByteArray askDesktop(const QByteArray &what) { // Hyprland answers on a socket
    const QByteArray path = qgetenv("XDG_RUNTIME_DIR") + "/hypr/" + qgetenv("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock";
    sockaddr_un a{};
    a.sun_family = AF_UNIX;
    if (path.size() >= int(sizeof a.sun_path)) return {};
    memcpy(a.sun_path, path.constData(), size_t(path.size()));
    const int s = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    const timeval wait{0, 500000};
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof wait);
    QByteArray all;
    if (connect(s, reinterpret_cast<sockaddr *>(&a), sizeof a) == 0 && write(s, what.constData(), size_t(what.size())) == what.size()) {
        char b[16384];
        for (ssize_t n; (n = ::read(s, b, sizeof b)) > 0;) all.append(b, n);
    }
    close(s);
    return all;
}
const QStringList Parts{u"cpu"_s, u"mem"_s, u"gpu"_s, u"disk"_s, u"net"_s};
}

// ---- On its own thread
void Reads::start() {
    m_timer = new QTimer(this);
    m_timer->setInterval(1000);
    m_timer->setTimerType(Qt::PreciseTimer);
    connect(m_timer, &QTimer::timeout, this, &Reads::look);
    m_timer->start();
    look();
    QTimer::singleShot(250, this, &Reads::look); // the first numbers need two readings
}
QList<Probe::Window> Reads::windows() const {
    QList<Probe::Window> l;
    for (const auto &v : QJsonDocument::fromJson(askDesktop("j/clients")).array()) {
        const auto o = v.toObject();
        if (o["mapped"_L1].toBool(true)) l << Probe::Window{o["pid"_L1].toInt(), o["class"_L1].toString(), o["title"_L1].toString()};
    }
    return l;
}
void Reads::look() {
    for (const auto &k : Parts) { // it hardly ever changes; only a graphics card falls asleep and wakes up
        if (m_about.contains(k) && (k != m_part || (k == u"cpu" || k == u"mem") || m_round % 3)) continue;
        QVariantList l;
        for (const auto &f : m_reader.about(k)) l << QVariantMap{{u"name"_s, f.name}, {u"tell"_s, f.tell}, {u"where"_s, f.where}};
        m_about[k] = l;
    }
    if (m_round++ % 60 == 0) m_apps = Probe::Apps::read(QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation));
    const bool gpu = m_part == u"gpu", net = m_part == u"net", changed = m_part != m_last;
    const double time = m_clock.isValid() ? m_clock.restart() / 1000.0 : (m_clock.start(), 0.0);
    const auto r = m_reader.read(gpu, net);
    QHash<int, Probe::Process> before;
    for (const auto &p : r.all) before.insert(p.pid, p);
    if (time < 0.05 || m_was.cpuAll <= 0) { m_was = r; m_before = before; m_last = m_part; return; }

    const double ticks = qMax(1.0, r.cpuAll - m_was.cpuAll);
    QHash<QString, double> cards; // how busy each graphics card is
    for (const auto &c : r.cards) {
        double busy = c.busy;
        if (c.idle >= 0) { busy = 0; for (const auto &w : std::as_const(m_was.cards)) if (w.where == c.where && w.idle >= 0) busy = qBound(0.0, 100 - (c.idle - w.idle) / (time * 1000) * 100, 100.0); }
        cards[c.where] = busy;
    }
    QVariantMap now{{u"cpu"_s, qBound(0.0, (r.cpuBusy - m_was.cpuBusy) / ticks * 100, 100.0)}, {u"mem"_s, r.memUsed}, {u"memAll"_s, r.memAll}, {u"disk"_s, qMax(0.0, r.disk - m_was.disk) / time}, {u"net"_s, qMax(0.0, r.net - m_was.net) / time},
        {u"free"_s, r.diskFree}, {u"size"_s, r.diskAll}, {u"heat"_s, r.heat}, {u"charge"_s, r.charge}, {u"minutes"_s, r.minutes}, {u"charging"_s, r.charging}, {u"about"_s, m_about}};

    QHash<QString, Probe::Group> groups;
    const auto of = Probe::sort(r.all, windows(), m_apps, &groups);
    QHash<QString, QHash<QString, double>> sum;
    QHash<QString, double> shared;
    QHash<QString, QHash<QString, double>> drawn; // the share of each app on each card
    Who who;
    for (const auto &p : r.all) {
        const QString id = of.value(p.pid);
        const auto was = m_before.constFind(p.pid);
        const bool same = was != m_before.cend() && was->born == p.born;
        auto &s = sum[id];
        s[u"mem"_s] += p.own;
        shared[id] = qMax(shared[id], p.shared);
        const auto more = [&](double Probe::Process::*n) { return same ? qMax(0.0, p.*n - (*was).*n) : 0.0; };
        s[u"cpu"_s] += more(&Probe::Process::cpu) / ticks * 100;
        s[u"disk"_s] += more(&Probe::Process::disk) / time;
        for (auto it = p.gpuNow.cbegin(); it != p.gpuNow.cend(); ++it) drawn[id][it.key()] += it.value();
        if (gpu && !changed && same) for (auto it = p.gpu.cbegin(); it != p.gpu.cend(); ++it) drawn[id][it.key()] += qMax(0.0, it.value() - was->gpu.value(it.key())) / (time * 1e9) * 100;
        if (net && !changed) s[u"net"_s] += more(&Probe::Process::net) / time;
        if (id != u"glos") who[id] << qMakePair(p.pid, p.born);
    }
    for (auto it = shared.cbegin(); it != shared.cend(); ++it) sum[it.key()][u"mem"_s] += it.value();
    // Cards that only tell about their apps: together those are the total. What the apps do not account for is the system.
    double busiest = -1;
    for (auto c = cards.begin(); c != cards.end(); ++c) {
        double apps = 0;
        for (auto it = drawn.cbegin(); it != drawn.cend(); ++it) if (it.key() != u"glos") apps += it.value().value(c.key());
        auto &own = drawn[u"glos"_s][c.key()];
        if (*c >= 0) own = qMax(0.0, *c - apps);
        else if (apps + own > 0) *c = qMin(100.0, apps + own);
        busiest = qMax(busiest, *c);
    }
    now[u"gpu"_s] = busiest;
    QVariantList each; // in the order of what is inside
    for (const auto &c : r.cards) each << QVariantMap{{u"where"_s, c.where}, {u"maker"_s, c.maker}, {u"busy"_s, cards[c.where]}};
    now[u"cards"_s] = each;
    // The system is what the apps do not account for.
    for (const auto &k : Parts) {
        if (k == u"gpu") continue;
        double apps = 0;
        for (auto it = sum.cbegin(); it != sum.cend(); ++it) if (it.key() != u"glos") apps += it.value().value(k);
        const double all = now[k].toDouble();
        auto &g = sum[u"glos"_s][k];
        g = k == u"mem" ? qMax(g, all - apps) : qMax(0.0, all - apps);
    }
    QVariantList rows;
    for (const auto &g : std::as_const(groups)) {
        QVariantMap row{{u"id"_s, g.id}, {u"name"_s, g.name}, {u"icon"_s, g.icon}, {u"does"_s, g.does}, {u"file"_s, g.file}, {u"windows"_s, g.windowed}};
        auto &calm = m_calm[g.id];
        const auto even = [&](const QString &k, double v) { return calm[k] = calm.contains(k) && k != u"mem" && !changed ? calm[k] * 0.45 + v * 0.55 : v; };
        for (const auto &c : r.cards) // the card that does most for this app is the one that counts
            if (const double v = even(u"gpu:"_s + c.where, drawn[g.id][c.where]); v > row.value(u"gpu"_s).toDouble()) { row[u"gpu"_s] = v; row[u"card"_s] = v < 0.5 ? QString() : c.where; }
        for (const auto &k : Parts) {
            if (k == u"gpu") { if (!row.contains(k)) row[k] = 0.0; continue; }
            const double v = sum[g.id][k];
            row[k] = even(k, v);
        }
        rows << row;
    }
    m_calm.removeIf([&](const auto &it) { return !groups.contains(it.key()); });
    m_was = r; m_before = before; m_last = m_part;
    emit ready(now, rows, who);
}

// ---- For the window
Load::Load(QObject *parent) : QObject(parent) {
    qRegisterMetaType<Who>();
    auto *reads = new Reads;
    reads->moveToThread(&m_thread);
    connect(&m_thread, &QThread::started, reads, &Reads::start);
    connect(&m_thread, &QThread::finished, reads, &QObject::deleteLater);
    connect(this, &Load::wanted, reads, &Reads::want);
    connect(reads, &Reads::ready, this, &Load::take);
    m_thread.start(QThread::LowPriority);
}
Load::~Load() { m_thread.quit(); m_thread.wait(2000); }
void Load::setPart(const QString &part) {
    if (part == m_part || !Parts.contains(part)) return;
    m_part = part;
    emit partChanged();
    emit wanted(part);
}
void Load::take(const QVariantMap &now, const QVariantList &rows, const Who &who) {
    m_who = who;
    if (m_paused) return;
    static QElapsedTimer pace;
    const bool step = !pace.isValid() || pace.elapsed() > 700; // a reading in between shows its numbers, but is no step on the line
    if (step) pace.start();
    const auto keep = [&](const QString &k, double v) {
        auto &l = m_past[k];
        if (step || l.isEmpty()) l << v; else l.last() = v;
        while (l.size() > 61) l.removeFirst();
    };
    for (const auto &k : Parts) keep(k, now[k].toDouble());
    for (const auto &v : now[u"cards"_s].toList()) { const auto c = v.toMap(); keep(u"gpu:"_s + c[u"where"_s].toString(), c[u"busy"_s].toDouble()); }
    m_now = now;
    m_now[u"step"_s] = step;
    m_rows = rows;
    emit fresh();
}
qreal Load::most(const QString &part) const { const auto l = m_past.value(part); return l.isEmpty() ? 0 : *std::max_element(l.cbegin(), l.cend()); }
QString Load::wave(const QString &part, qreal width, qreal height, qreal top) const {
    const auto l = m_past.value(part);
    if (l.size() < 2 || top <= 0 || width <= 0) return {};
    const qreal step = width / 59;
    QString d;
    const auto n = [](qreal v) { return QString::number(v, 'f', 1); };
    const auto at = [&](qsizetype i) { return QPointF((60 - l.size() + 1 + i) * step, height - 2 - qBound(0.0, l[i] / top, 1.0) * (height - 8)); };
    QPointF was = at(0);
    d = u"M"_s + n(was.x()) + u' ' + n(was.y());
    for (qsizetype i = 1; i < l.size(); ++i) {
        const QPointF p = at(i);
        const QString c = n((was.x() + p.x()) / 2);
        d += u'C' + c + u' ' + n(was.y()) + u' ' + c + u' ' + n(p.y()) + u' ' + n(p.x()) + u' ' + n(p.y());
        was = p;
    }
    return d;
}
bool Load::shut(const QString &id, bool atOnce) {
    const auto pids = m_who.value(id);
    if (pids.isEmpty() || id == u"glos") return false;
    QSet<int> set;
    for (const auto &p : pids) set << p.first;
    if (!atOnce) { // the way its own close button does, so it can ask about unsaved work
        bool any = false;
        for (const auto &v : QJsonDocument::fromJson(askDesktop("j/clients")).array()) {
            const auto o = v.toObject();
            if (!set.contains(o["pid"_L1].toInt())) continue;
            any = true;
            askDesktop("eval hl.dispatch(hl.dsp.window.close({ window = \"address:" + o["address"_L1].toString().toLatin1() + "\" }))");
        }
        if (any) return true;
    }
    bool any = false;
    for (const auto &[pid, born] : pids) { // hold on to the process first, so that a new one with the same number is safe
        if (pid <= 1 || pid == getpid()) continue;
        const int fd = int(syscall(SYS_pidfd_open, pid, 0));
        if (fd < 0) continue;
        QFile f(u"/proc/%1/stat"_s.arg(pid));
        const QByteArray s = f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
        if (s.mid(s.lastIndexOf(')') + 2).split(' ').value(19).toULongLong() == born) any |= syscall(SYS_pidfd_send_signal, fd, atOnce ? SIGKILL : SIGTERM, nullptr, 0) == 0;
        close(fd);
    }
    return any;
}
void Load::show(const QString &id) const {
    QSet<int> set;
    for (const auto &p : m_who.value(id)) set << p.first;
    QJsonObject best;
    for (const auto &v : QJsonDocument::fromJson(askDesktop("j/clients")).array()) {
        const auto o = v.toObject();
        if (set.contains(o["pid"_L1].toInt()) && (best.isEmpty() || o["focusHistoryID"_L1].toInt() < best["focusHistoryID"_L1].toInt())) best = o;
    }
    if (!best.isEmpty()) askDesktop("eval glos_back(\"" + best["address"_L1].toString().toLatin1() + "\")");
}
void Own::toFront() const {
    for (const auto &v : QJsonDocument::fromJson(askDesktop("j/clients")).array())
        if (const auto o = v.toObject(); o["pid"_L1].toInt() == getpid()) return void(askDesktop("eval glos_back(\"" + o["address"_L1].toString().toLatin1() + "\")"));
}

// The Icon line of a shortcut. Only the first part counts: the rest describes extra buttons.
static QString signOf(const QString &shortcut) {
    QFile f(shortcut);
    if (!f.open(QIODevice::ReadOnly)) return {};
    bool inside = false;
    for (const auto &line : f.read(1 << 18).split('\n')) {
        if (line.startsWith('[')) { if (inside) break; inside = line.trimmed() == "[Desktop Entry]"; }
        else if (inside && line.startsWith("Icon=")) return QString::fromUtf8(line.mid(5)).trimmed();
    }
    return {};
}
QImage AppArt::requestImage(const QString &name, QSize *size, const QSize &wanted) {
    QString id = QUrl::fromPercentEncoding(name.toUtf8());
    if (id.startsWith(u'/') && id.endsWith(u".desktop"_s)) id = signOf(id);
    const QSize want = wanted.isValid() && !wanted.isEmpty() ? wanted : QSize(64, 64);
    QImage i;
    if (static const QRegularExpression windows(u"^/.*\\.(exe|msi)$"_s, QRegularExpression::CaseInsensitiveOption); windows.match(id).hasMatch()) {
        i = Exe::face(id);
        if (i.isNull()) i = QImage(u"/usr/share/icons/hicolor/256x256/apps/glos-windows-app.png"_s);
    } else if (id.startsWith(u'/')) { QImageReader r(id); if (r.supportsOption(QImageIOHandler::ScaledSize)) r.setScaledSize(r.size().scaled(want, Qt::KeepAspectRatio)); i = r.read(); }
    else if (QImage drawn; drawn.load(QDir::homePath() + u"/.cache/glos/icons/"_s + id + u".png"_s)) i = drawn; // glos-icons draws what Qt cannot
    else if (const QIcon t = QIcon::fromTheme(id); !t.isNull()) i = t.pixmap(want).toImage();
    if (i.isNull()) i = QImage(u"/usr/share/glos/shell/icons/pic-file-other.png"_s);
    if (size) *size = i.size();
    return i.scaled(want, Qt::KeepAspectRatio, Qt::SmoothTransformation);
}
