#include "mover.h"
#include "pack.h"
#include <QClipboard>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMimeData>
#include <QProcess>
#include <QStorageInfo>
#include <QUrl>
#include <sys/stat.h>

namespace {
QString last(const QString &p) { return p.section(u'/', -1); }
QString folderOf(const QString &p) { const auto f = p.section(u'/', 0, -2); return f.isEmpty() ? QStringLiteral("/") : f; }
QString in(const QString &folder, const QString &name) { return (folder == u"/" ? QString() : folder) + u'/' + name; }
QString count(const QStringList &l) { return l.size() == 1 ? QStringLiteral("\u201c%1\u201d").arg(last(l.first())) : QStringLiteral("%1 items").arg(l.size()); }
QString size(qint64 n) { return n < 1000000 ? QStringLiteral("%1 KB").arg(n / 1000 + 1) : n < 1000000000 ? QStringLiteral("%1 MB").arg(n / 1000000 + 1) : QStringLiteral("%1 GB").arg(n / 1e9, 0, 'f', 1); }
}

Mover::Mover(QObject *parent) : QObject(parent) { m_pool.setMaxThreadCount(1); }
Mover::~Mover() { m_pool.waitForDone(); } // closing the window lets the work finish

void Mover::run(const QString &doing, std::function<Result(Safe::Watch &)> work, bool remember) {
    ++m_jobs;
    auto watch = std::make_shared<Safe::Watch>();
    m_pool.start([this, doing, work = std::move(work), remember, watch] {
        QMetaObject::invokeMethod(this, [this, doing, watch] { m_watch = watch; m_doing = doing; m_share = 0; emit changed(); });
        auto clock = std::make_shared<QElapsedTimer>();
        clock->start();
        watch->tell = [this, clock](qint64 done, qint64 all) {
            if (all <= 0 || clock->elapsed() < 60) return;
            clock->restart();
            QMetaObject::invokeMethod(this, [this, s = qMin(1.0, qreal(done) / all)] { m_share = s; emit changed(); });
        };
        Result r = work(*watch);
        QMetaObject::invokeMethod(this, [this, r = std::move(r), remember] {
            --m_jobs;
            m_share = 0;
            if (remember && !r.past.empty()) {
                m_past << r.past;
                if (m_past.size() > 50) m_past.removeFirst();
            }
            emit changed();
            emit finished(r.made, r.wrong.isEmpty() ? QString() : r.wrong.size() == 1 ? r.wrong.first() : QStringLiteral("%1 And %2 more.").arg(r.wrong.first()).arg(r.wrong.size() - 1));
        });
    });
}

QStringList Mover::clashes(const QStringList &paths, const QString &folder) const {
    QStringList taken;
    for (const auto &p : paths)
        if (folderOf(p) != folder && Safe::there(in(folder, last(p)))) taken << last(p);
    return taken;
}
void Mover::copy(const QStringList &paths, const QString &folder, const QString &answer) { carry(paths, folder, answer, false); }
void Mover::move(const QStringList &paths, const QString &folder, const QString &answer) { carry(paths, folder, answer, true); }

void Mover::carry(const QStringList &paths, const QString &folder, const QString &answer, bool move) {
    if (paths.isEmpty()) return;
    run((move ? QStringLiteral("Moving ") : QStringLiteral("Copying ")) + count(paths), [=, this](Safe::Watch &watch) {
        Result r;
        r.past.name = (move ? QStringLiteral("moving ") : QStringLiteral("copying ")) + count(paths);
        qint64 need = 0;
        for (const auto &p : paths) {
            const qint64 w = Safe::weigh(p, &watch);
            watch.all += w;
            if (!move || !sameDisk(p, folder)) need += w;
        }
        if (const qint64 free = QStorageInfo(folder).bytesAvailable(); need > free) {
            r.wrong << QStringLiteral("There is not enough room. This needs %1, and %2 is free.").arg(size(need), size(free));
            return r;
        }
        for (const auto &p : paths) {
            QString to = in(folder, last(p));
            if (move && folderOf(p) == folder) continue; // it is there already
            QString old;
            if (Safe::there(to)) {
                if (answer == u"skip") continue;
                if (answer == u"replace" && folderOf(p) != folder) {
                    // The new one first arrives next to the old one; only then the old one makes way.
                    if (Safe::inside(p, to)) { r.wrong << QStringLiteral("\u201c%1\u201d cannot replace the folder it is in.").arg(last(p)); continue; }
                    old = to;
                }
                to = Safe::freeName(to);
            }
            QString wrong = move ? Safe::moveWhole(p, to, watch) : Safe::copyWhole(p, to, watch);
            if (!wrong.isEmpty()) {
                if (Safe::there(to) && !old.isEmpty()) r.made << to;
                r.wrong << wrong;
                if (watch.stop) break;
                continue;
            }
            if (!old.isEmpty()) {
                QString now;
                if (wrong = Safe::toTrash(old, &now); wrong.isEmpty()) {
                    r.past.trashed << Safe::Step{old, now};
                    if (Safe::place(to, old).isEmpty()) to = old;
                } else {
                    r.wrong << wrong + QStringLiteral(" Both were kept.");
                }
            }
            r.made << to;
            if (move) r.past.home << Safe::Step{p, to};
            else r.past.made << to;
        }
        return r;
    });
}

void Mover::trash(const QStringList &paths) {
    if (paths.isEmpty()) return;
    run(QStringLiteral("Throwing away ") + count(paths), [=](Safe::Watch &) {
        Result r;
        r.past.name = QStringLiteral("throwing away ") + count(paths);
        for (const auto &p : paths) {
            QString now;
            if (const auto wrong = Safe::toTrash(p, &now); wrong.isEmpty()) r.past.trashed << Safe::Step{p, now};
            else r.wrong << wrong;
        }
        return r;
    });
}
void Mover::putBack(const QStringList &paths) {
    run(QStringLiteral("Putting back ") + count(paths), [=](Safe::Watch &) {
        Result r;
        for (const auto &p : paths) {
            QString to = Safe::trashedFrom(p);
            if (to.isEmpty()) to = QDir::homePath() + u'/' + last(p); // nobody knows where it was
            to = Safe::freeName(to);
            if (const auto wrong = Safe::fromTrash(p, to); wrong.isEmpty()) r.made << to;
            else r.wrong << wrong;
        }
        return r;
    });
}
void Mover::eraseForGood(const QStringList &paths) {
    run(QStringLiteral("Deleting ") + count(paths), [=](Safe::Watch &) {
        Result r;
        for (const auto &p : paths)
            if (const auto wrong = Safe::erase(p); !wrong.isEmpty()) r.wrong << wrong;
        return r;
    });
}
void Mover::emptyTrash() {
    run(QStringLiteral("Emptying the trash"), [](Safe::Watch &) {
        Result r;
        for (const auto &f : Safe::trashFolders())
            for (const auto &n : QDir(f).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System))
                if (const auto wrong = Safe::erase(f + u'/' + n); !wrong.isEmpty()) r.wrong << wrong;
        return r;
    });
    // What is gone from the trash cannot be fetched back.
    for (auto &p : m_past) p.trashed.clear();
    m_past.removeIf([](const Past &p) { return p.empty(); });
    emit changed();
}

QString Mover::nameProblem(const QString &name) const {
    if (name.trimmed().isEmpty()) return QStringLiteral("Type a name.");
    if (name.contains(u'/') || name.contains(QChar(0))) return QStringLiteral("A name cannot have a \u201c/\u201d in it.");
    if (name == u"." || name == u"..") return QStringLiteral("That name cannot be used.");
    if (name.toUtf8().size() > 255) return QStringLiteral("That name is too long.");
    return {};
}
void Mover::rename(const QString &path, const QString &name) {
    if (name == last(path)) return;
    if (const auto wrong = nameProblem(name); !wrong.isEmpty()) { emit finished({}, wrong); return; }
    run(QStringLiteral("Renaming"), [=](Safe::Watch &) {
        Result r;
        r.past.name = QStringLiteral("renaming ") + count({path});
        const QString to = in(folderOf(path), name);
        QString wrong = Safe::place(path, to);
        // Some disks see "photo" and "Photo" as one name. Go round by another one.
        if (!wrong.isEmpty() && name.compare(last(path), Qt::CaseInsensitive) == 0 && QFileInfo(path) == QFileInfo(to)) {
            const QString by = Safe::hidden(folderOf(path));
            if (wrong = Safe::place(path, by); wrong.isEmpty())
                if (wrong = Safe::place(by, to); !wrong.isEmpty()) Safe::place(by, path);
        }
        if (wrong.isEmpty()) { r.made << to; r.past.home << Safe::Step{path, to}; }
        else r.wrong << (wrong == u"EXDEV" ? Safe::word(EPERM) : wrong);
        return r;
    });
}
void Mover::makeFolder(const QString &folder) {
    run(QStringLiteral("Making a folder"), [=](Safe::Watch &) {
        Result r;
        r.past.name = QStringLiteral("making a folder");
        const QString to = Safe::freeName(in(folder, QStringLiteral("New folder")));
        if (::mkdir(QFile::encodeName(to).constData(), 0777) == 0) { r.made << to; r.past.made << to; }
        else r.wrong << QStringLiteral("No folder was made: ") + Safe::word(errno);
        return r;
    });
}

void Mover::unpack(const QString &path, const QStringList &chosen) {
    run(QStringLiteral("Unpacking ") + count({path}), [=](Safe::Watch &watch) {
        Result r;
        r.past.name = QStringLiteral("unpacking ") + count({path});
        const QString folder = folderOf(path), part = Safe::hidden(folder);
        if (!QDir().mkdir(part)) { r.wrong << QStringLiteral("Nothing was unpacked: ") + Safe::word(errno); return r; }
        QProcess tar;
        const QString alone = Pack::lonely(path); // one file that was only made smaller
        if (!alone.isEmpty()) {
            tar.setStandardInputFile(path);
            tar.setStandardOutputFile(part + u'/' + QFileInfo(path).completeBaseName());
            tar.start(alone, {QStringLiteral("-dc")});
        } else {
            QStringList what{QStringLiteral("-xkf"), path, QStringLiteral("-C"), part, QStringLiteral("--no-same-owner")};
            if (!chosen.isEmpty()) what << QStringLiteral("--");
            for (const auto &c : chosen) what << Pack::pattern(c);
            tar.setStandardInputFile(QProcess::nullDevice());
            tar.start(QStringLiteral("bsdtar"), what);
        }
        while (!tar.waitForFinished(100) && tar.state() != QProcess::NotRunning)
            if (watch.stop) { tar.kill(); tar.waitForFinished(); }
        if (watch.stop || tar.exitStatus() != QProcess::NormalExit || tar.exitCode() != 0) {
            Safe::erase(part);
            const bool locked = tar.readAllStandardError().toLower().contains("passphrase");
            r.wrong << (watch.stop ? QStringLiteral("Stopped.") : locked ? QStringLiteral("\u201c%1\u201d is locked with a password, which Files cannot open yet.").arg(last(path)) : QStringLiteral("\u201c%1\u201d cannot be unpacked. It may be damaged.").arg(last(path)));
            return r;
        }
        if (!chosen.isEmpty() && alone.isEmpty()) { // these come out by themselves, without the folders around them
            for (const auto &c : chosen) {
                const QString to = Safe::freeName(in(folder, last(c)));
                if (const auto wrong = Safe::place(part + u'/' + c, to); wrong.isEmpty()) { r.made << to; r.past.made << to; }
                else r.wrong << wrong;
            }
            Safe::erase(part);
            return r;
        }
        QString base = last(path);
        for (const auto &e : {QStringLiteral(".zip"), QStringLiteral(".7z"), QStringLiteral(".rar"), QStringLiteral(".tgz"), QStringLiteral(".gz"), QStringLiteral(".xz"), QStringLiteral(".zst"), QStringLiteral(".bz2"), QStringLiteral(".tar")})
            if (base.endsWith(e, Qt::CaseInsensitive) && base.size() > e.size()) base.chop(e.size());
        // One thing inside comes out by itself. More things get a folder.
        const auto inside = QDir(part).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        const bool one = inside.size() == 1;
        const QString to = Safe::freeName(in(folder, one ? inside.first() : base));
        if (const auto wrong = Safe::place(one ? part + u'/' + inside.first() : part, to); wrong.isEmpty()) { r.made << to; r.past.made << to; }
        else r.wrong << wrong;
        Safe::erase(part);
        return r;
    });
}
void Mover::pack(const QStringList &paths) {
    if (paths.isEmpty()) return;
    run(QStringLiteral("Packing ") + count(paths), [=](Safe::Watch &watch) {
        Result r;
        r.past.name = QStringLiteral("packing ") + count(paths);
        const QString folder = folderOf(paths.first()), part = Safe::hidden(folder);
        QStringList what{QStringLiteral("--format"), QStringLiteral("zip"), QStringLiteral("-cf"), part, QStringLiteral("-C"), folder, QStringLiteral("--")};
        for (const auto &p : paths) what << (last(p).startsWith(u'@') ? QStringLiteral("./") + last(p) : last(p));
        QProcess tar;
        tar.start(QStringLiteral("bsdtar"), what);
        while (!tar.waitForFinished(100) && tar.state() != QProcess::NotRunning)
            if (watch.stop) { tar.kill(); tar.waitForFinished(); }
        const QString to = Safe::freeName(in(folder, (paths.size() == 1 ? QFileInfo(paths.first()).completeBaseName() : last(folder)) + QStringLiteral(".zip")));
        QString wrong = watch.stop ? QStringLiteral("Stopped.") : tar.exitStatus() != QProcess::NormalExit || tar.exitCode() != 0 ? QStringLiteral("The packed file could not be made.") : Safe::place(part, to);
        if (wrong.isEmpty()) { r.made << to; r.past.made << to; }
        else { r.wrong << wrong; Safe::erase(part); }
        return r;
    });
}

void Mover::undo() {
    if (m_past.isEmpty() || busy()) return;
    const Past past = m_past.takeLast();
    run(QStringLiteral("Undoing ") + past.name, [past](Safe::Watch &watch) {
        Result r;
        for (const auto &m : past.made) // what was made goes to the trash, in case something was added to it since
            if (Safe::there(m))
                if (const auto wrong = Safe::toTrash(m, nullptr); !wrong.isEmpty()) r.wrong << wrong;
        for (auto s = past.home.crbegin(); s != past.home.crend(); ++s) {
            const QString to = Safe::freeName(s->from);
            if (const auto wrong = Safe::moveWhole(s->to, to, watch); wrong.isEmpty()) r.made << to;
            else r.wrong << wrong;
        }
        for (auto s = past.trashed.crbegin(); s != past.trashed.crend(); ++s) {
            const QString to = Safe::freeName(s->from);
            if (const auto wrong = Safe::fromTrash(s->to, to); wrong.isEmpty()) r.made << to;
            else r.wrong << wrong;
        }
        return r;
    }, false);
}
void Mover::cancel() { if (m_watch) m_watch->stop = true; }

bool Mover::sameDisk(const QString &a, const QString &b) const {
    struct stat x, y;
    return lstat(QFile::encodeName(a).constData(), &x) == 0 && stat(QFile::encodeName(b).constData(), &y) == 0 && x.st_dev == y.st_dev;
}

QStringList Mover::paths(const QList<QUrl> &urls, const QString &ours) {
    QStringList l; QList<QUrl> all = urls;
    if (all.isEmpty()) for (const auto &line : ours.split(u'\n', Qt::SkipEmptyParts)) all << QUrl::fromEncoded(line.trimmed().toUtf8());
    for (const auto &u : std::as_const(all)) if (u.isLocalFile()) { QString p = u.toLocalFile(); if (p.size() > 1 && p.endsWith(u'/')) p.chop(1); l << p; }
    return l;
}
QString Mover::uris(const QStringList &paths) {
    QString all;
    for (const auto &p : paths) all += QString::fromLatin1(QUrl::fromLocalFile(p).toEncoded()) + QStringLiteral("\r\n");
    return all;
}
void Mover::hold(const QStringList &paths, bool cut) {
    if (paths.isEmpty()) return;
    auto *m = new QMimeData;
    QList<QUrl> urls;
    QByteArray special = cut ? "cut" : "copy";
    for (const auto &p : paths) { urls << QUrl::fromLocalFile(p); special += '\n' + urls.last().toEncoded(); }
    m->setUrls(urls);
    m->setText(paths.join(u'\n'));
    m->setData(QStringLiteral("x-special/gnome-copied-files"), special);
    QGuiApplication::clipboard()->setMimeData(m);
}
QVariantMap Mover::held() const {
    const auto *m = QGuiApplication::clipboard()->mimeData();
    if (!m) return {};
    return {{QStringLiteral("paths"), paths(m->urls(), QString::fromUtf8(m->data(QStringLiteral("x-special/gnome-copied-files"))))}, {QStringLiteral("cut"), m->data(QStringLiteral("x-special/gnome-copied-files")).startsWith("cut")}};
}
void Mover::letGo() { QGuiApplication::clipboard()->clear(); }
