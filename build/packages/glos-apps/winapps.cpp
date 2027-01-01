#include "winapps.h"
#include "exe.h"
#include <QBuffer>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QLibrary>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>
#include <csignal>

using namespace Qt::StringLiterals;

static QString places() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/glos/windows"_s; }
static QString helper() { return u"/usr/lib/glos/glos-windows"_s; }
static QByteArray mark(const QString &path) {
    const QFileInfo f(path);
    return QCryptographicHash::hash((f.canonicalFilePath() + u'\n' + QString::number(f.size()) + u'\n' + QString::number(f.lastModified().toMSecsSinceEpoch())).toUtf8(), QCryptographicHash::Sha256).toHex();
}

WinApps::WinApps(QObject *parent) : QObject(parent) {
    m_look.setInterval(150);
    connect(&m_look, &QTimer::timeout, this, &WinApps::hear);
}
QStringList WinApps::opening() const {
    const QStringList a = QCoreApplication::arguments();
    if (a.size() < 3 || a.at(1) != u"--opening") return {};
    return {a.at(2), a.size() > 3 && QFile::exists(a.at(3)) ? QUrl::fromLocalFile(a.at(3)).toString() : QString()};
}
QStringList WinApps::waiting() const {
    const QStringList a = QCoreApplication::arguments();
    if (a.size() != 6 || a.at(1) != u"--web") return {};
    return {a.at(2), QFile::exists(a.at(3)) ? QUrl::fromLocalFile(a.at(3)).toString() : QString(), a.at(4), a.at(5)};
}
QString WinApps::file() const {
    const QStringList a = QCoreApplication::arguments();
    return a.size() > 1 && opening().isEmpty() && waiting().isEmpty() ? QFileInfo(a.at(1)).absoluteFilePath() : QString();
}
QVariantMap WinApps::look(const QString &path) const {
    const Exe it = Exe::read(path);
    static const char *const words[] = {"none", "app", "setup", "old", "arm"};
    QVariantMap out{{u"what"_s, QString::fromLatin1(words[it.what])}, {u"name"_s, it.name}, {u"maker"_s, it.maker}, {u"id"_s, it.id}, {u"icon"_s, QString()}};
    if (!it.icon.isNull()) {
        QByteArray png;
        QBuffer to(&png);
        it.icon.save(&to, "PNG");
        out[u"icon"_s] = QString(u"data:image/png;base64,"_s + QString::fromLatin1(png.toBase64()));
    }
    const QDir entries(places() + u'/' + it.id + u"/entries"_s);
    bool menu = false;
    const QStringList all = entries.entryList(QDir::Files);
    for (const QString &e : all)
        if (QFile f(entries.filePath(e)); f.open(QIODevice::ReadOnly) && QString::fromUtf8(f.readAll()) == u"file:"_s + QFileInfo(path).canonicalFilePath()) menu = true;
    out[u"menu"_s] = menu;
    out[u"here"_s] = !all.isEmpty();
    if (QFile f(places() + u"/trusted"_s); f.open(QIODevice::ReadOnly)) out[u"trusted"_s] = f.readAll().contains(mark(path));
    const QString called = Exe::idOf(QFileInfo(path).completeBaseName());
    if (QFile f(u"/usr/share/glos/windows/known"_s); f.open(QIODevice::ReadOnly))
        for (const QString &line : QString::fromUtf8(f.readAll()).split(u'\n')) {
            const QStringList w = line.split(u'\t');
            if (w.size() != 3 || line.startsWith(u'#')) continue;
            const auto is = [&](const QString &id) { return id == w[0] || id.startsWith(w[0] + u'-'); };
            if (is(it.id) || ((w[1] == u"never" || w[1] == u"web") && is(called))) { out[w[1]] = w[2]; break; }
        }
    return out;
}
void WinApps::trust(const QString &path) const {
    QDir().mkpath(places());
    if (QFile f(places() + u"/trusted"_s); f.open(QIODevice::Append)) f.write(mark(path) + '\n');
}
void WinApps::go(const QString &how, const QString &id, const QString &path, const QString &name, bool close, bool plain) {
    run({how, id, path, name, close ? u"close"_s : QString(), plain ? u"plain"_s : QString()});
}
void WinApps::leave(const QString &id) const { QProcess::startDetached(helper(), {u"without"_s, id}); }
void WinApps::fetch() { run({u"web"_s}); }
void WinApps::start(const QString &id, const QString &number, bool plain) const {
    if (plain) QProcess::execute(helper(), {u"without"_s, id});
    QProcess::startDetached(helper(), {u"start"_s, id, number}, QDir::homePath());
}
void WinApps::run(const QStringList &how) {
    // What it says goes into a file, so that it can go on without this window.
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u"/glos-windows"_s;
    QDir().mkpath(dir);
    m_log = dir + u'/' + QString::number(QCoreApplication::applicationPid()) + u".log"_s;
    QFile::remove(m_log);
    m_heard = 0; m_nothing = false; m_started = false;
    QProcess p;
    p.setProgram(helper());
    p.setArguments(how);
    p.setStandardOutputFile(m_log);
    p.setStandardErrorFile(m_log + u".wrong"_s);
    p.setWorkingDirectory(QDir::homePath());
    if (!p.startDetached(&m_pid)) { emit finished(true, u"Part of GlOS is missing: glos-windows."_s); return; }
    m_look.start();
}
void WinApps::hear() {
    const bool over = ::kill(pid_t(m_pid), 0) != 0; // looked at before the reading, so that nothing said last is missed
    if (QFile f(m_log); f.open(QIODevice::ReadOnly) && f.seek(m_heard)) {
        const QByteArray all = f.readAll();
        const qsizetype whole = all.lastIndexOf('\n') + 1;
        m_heard += whole;
        for (const QByteArray &line : all.left(whole).split('\n')) {
            const QStringList w = QString::fromUtf8(line).split(u'\t');
            if (w[0] == u"started") { m_started = true; emit started(); }
            else if (w[0] == u"busy") emit busy();
            else if (w[0] == u"shown") emit shown();
            else if (w[0] == u"web" && w.size() == 2) emit fetched(w[1].toInt());
            else if (w[0] == u"web" || w[0] == u"weblater") emit wants(w[0] == u"weblater");
            else if (w[0] == u"nothing") m_nothing = true;
            else if (w[0] == u"new" && w.size() == 3) emit came(w[1], w[2]);
            else if (w[0] == u"end" && w.size() == 3) emit ended(w[1].toInt(), w[2].toInt());
        }
    }
    if (!over) return;
    m_look.stop();
    QString wrong;
    if (QFile f(m_log + u".wrong"_s); !m_started && f.open(QIODevice::ReadOnly)) wrong = QString::fromUtf8(f.readAll()).trimmed().section(u'\n', -1);
    QFile::remove(m_log); QFile::remove(m_log + u".wrong"_s);
    emit finished(m_nothing || !m_started, wrong);
}
void WinApps::keep(const QString &id, const QString &path, const QString &name) {
    const QString png = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + u"/glos-windows-icon.png"_s;
    const bool has = saveIcon(path, png) == 0;
    QProcess::execute(helper(), {u"keep"_s, id, path, name, has ? png : QString()});
    QFile::remove(png);
}
void WinApps::drop(const QString &id) const { QProcess::startDetached(helper(), {u"remove"_s, id}); }
void WinApps::launch(const QString &entry) const {
    QProcess::startDetached(u"gio"_s, {u"launch"_s, QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/applications/"_s + entry + u".desktop"_s}, QDir::homePath());
}
void WinApps::open(const QString &app) const { QProcess::startDetached(u"gio"_s, {u"launch"_s, QStandardPaths::locate(QStandardPaths::ApplicationsLocation, app + u".desktop"_s)}, QDir::homePath()); }
bool WinApps::store(const QString &name) const { return QProcess::startDetached(u"xdg-open"_s, {u"appstream://"_s + name}); }
bool WinApps::prepared() const { return QFile::exists(places() + u"/.fresh/made"_s); }

int WinApps::saveIcon(const QString &from, const QString &to) {
    const QImage icon = Exe::read(from).icon;
    return !icon.isNull() && icon.save(to, "PNG") ? 0 : 1;
}

int WinApps::link(const QString &c, const QString &file, const QString &png) {
    QFile f(file);
    if (!f.open(QIODevice::ReadOnly) || f.size() > 1 << 20) return 1;
    const auto [target, picture] = Exe::link(f.readAll());
    const QString program = Exe::inside(c, target);
    if (!program.endsWith(u".exe"_s, Qt::CaseInsensitive)) return 1;
    const QString art = Exe::inside(c, picture);
    QImage icon;
    if (art.endsWith(u".ico"_s, Qt::CaseInsensitive)) {
        QImageReader r(art, "ICO");
        for (int i = 0, n = qMin(r.imageCount(), 32); i < n; ++i) if (r.jumpToImage(i)) if (const QImage one = r.read(); one.width() > icon.width()) icon = one;
    } else if (!art.isEmpty()) icon = Exe::read(art).icon;
    if (icon.isNull()) icon = Exe::read(program).icon;
    if (!icon.isNull()) icon.save(png, "PNG");
    puts(qPrintable(program.section(u'/', -1).toLower()));
    return 0;
}

// Asks the Vulkan library itself, without needing it to be there. Drawing with the processor does not count.
bool WinApps::vulkan() {
    QLibrary lib(u"libvulkan"_s, 1);
    using Create = int (*)(const void *, const void *, void **);
    using List = int (*)(void *, quint32 *, void **);
    using About = void (*)(void *, void *);
    using Destroy = void (*)(void *, const void *);
    const auto create = reinterpret_cast<Create>(lib.resolve("vkCreateInstance"));
    const auto list = reinterpret_cast<List>(lib.resolve("vkEnumeratePhysicalDevices"));
    const auto about = reinterpret_cast<About>(lib.resolve("vkGetPhysicalDeviceProperties"));
    const auto destroy = reinterpret_cast<Destroy>(lib.resolve("vkDestroyInstance"));
    if (!create || !list || !about || !destroy) return false;
    struct App { int type = 0; const void *next = nullptr; const char *name = "glos"; quint32 v = 0; const char *engine = nullptr; quint32 ev = 0, api = (1u << 22) | (3u << 12); } app;
    struct Info { int type = 1; const void *next = nullptr; quint32 flags = 0; const App *app = nullptr; quint32 layers = 0; const void *l = nullptr; quint32 extensions = 0; const void *e = nullptr; } info;
    info.app = &app;
    void *made = nullptr;
    if (create(&info, nullptr, &made) != 0) return false;
    void *cards[16] = {};
    quint32 n = 16;
    bool good = false;
    if (list(made, &n, cards) >= 0)
        for (quint32 i = 0; i < n; ++i) {
            alignas(16) quint32 told[1024] = {}; // version, driver, maker, card, kind and much more
            about(cards[i], told);
            if (told[4] >= 1 && told[4] <= 3 && told[0] >= ((1u << 22) | (3u << 12))) good = true; // in the processor, on its own, or a virtual one
        }
    destroy(made, nullptr);
    return good;
}
