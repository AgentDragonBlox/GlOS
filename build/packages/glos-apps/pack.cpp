#include "pack.h"
#include "kinds.h"
#include "still.h"
#include <QCollator>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QThreadPool>
#include <algorithm>
using namespace Qt::StringLiterals;

QString Pack::lonely(const QString &path) {
    static const QHash<QString, QString> programs{{u"gz"_s, u"gzip"_s}, {u"xz"_s, u"xz"_s}, {u"zst"_s, u"zstd"_s}, {u"bz2"_s, u"bzip2"_s}};
    return QFileInfo(path).completeBaseName().endsWith(u".tar"_s, Qt::CaseInsensitive) ? QString() : programs.value(QFileInfo(path).suffix().toLower());
}
QString Pack::pattern(const QString &name) {
    QString out;
    for (const QChar c : name) { if (u"*?[]\\"_s.contains(c)) out += u'\\'; out += c; }
    return out;
}
QList<Pack::Entry> Pack::parse(const QByteArray &list) {
    // -rw-r--r--  0 1000   1000     1234 Jan  1 07:30 Folder/name.txt
    static const QRegularExpression line(uR"(^([a-z-])\S{9,10}\s+\d+\s+.+?\s+(\d+|\d+,\s*\d+)\s+[A-Z][a-z]{2}\s+\d{1,2}\s+(?:\d{2}:\d{2}|\d{4})\s(.+)$)"_s);
    QList<Entry> out;
    const auto lines = QString::fromUtf8(list).split(u'\n');
    for (const QString &l : lines) {
        const auto m = line.match(l);
        if (!m.hasMatch()) continue;
        const QString what = m.captured(1);
        QString name = m.captured(3);
        if (what == u"l") name = name.section(u" -> "_s, 0, 0);
        if (what == u"h") name = name.section(u" link to "_s, 0, 0);
        out << Entry{name, what == u"-" ? m.captured(2).toLongLong() : 0, what == u"d" || name.endsWith(u'/')};
    }
    return out;
}

void Pack::shut() { *m_off = true; m_path.clear(); m_all.clear(); m_how.clear(); emit changed(); }
void Pack::open(const QString &path) {
    shut();
    m_path = path; m_how = u"reading"_s;
    m_off = std::make_shared<std::atomic_bool>(false);
    emit changed();
    QThreadPool::globalInstance()->start([me = QPointer(this), path, off = m_off] {
        // Like every file from anywhere, it is only read by a program that is shut in.
        QList<Entry> all = parse(shutIn(path, {u"/usr/bin/env"_s, u"LC_ALL=C.UTF-8"_s, u"/usr/bin/bsdtar"_s, u"-tvf"_s, u"/in"_s}, off.get()));
        if (all.isEmpty() && !lonely(path).isEmpty() && !shutIn(path, {u"/usr/bin/sh"_s, u"-c"_s, u"/usr/bin/"_s + lonely(path) + u" -dc </in 2>/dev/null | head -c 1"_s}, off.get()).isEmpty())
            all << Entry{QFileInfo(path).completeBaseName(), -1, false};
        QMetaObject::invokeMethod(qApp, [me, off, all] {
            if (!me || *off) return;
            me->m_all = all;
            me->m_how = all.isEmpty() ? u"bad"_s : u"ready"_s;
            emit me->changed();
        });
    });
}
QVariantList Pack::inside(const QString &folder) const {
    struct Child { QString real; qint64 size = 0; int things = 0; bool folder = false; };
    QHash<QString, Child> here;
    const QString start = folder.isEmpty() ? QString() : folder + u'/';
    for (const Entry &e : m_all) {
        QString name = e.name; // as it is written inside, which is how it is asked for again
        while (name.startsWith(u"./"_s)) name.remove(0, 2);
        while (name.startsWith(u'/')) name.remove(0, 1);
        while (name.endsWith(u'/')) name.chop(1);
        if (name.isEmpty() || !name.startsWith(start)) continue;
        const QString rest = name.mid(start.size()), first = rest.section(u'/', 0, 0);
        if (first.isEmpty() || first == u"." || first == u"..") continue;
        Child &c = here[first];
        if (first == rest) { c.folder = c.folder || e.folder; c.real = e.name; c.size = e.folder ? c.size : e.size; }
        else { c.folder = true; if (e.size > 0) c.size += e.size; if (!e.folder) ++c.things; }
    }
    QVariantList out;
    QStringList names = here.keys();
    QCollator order; order.setNumericMode(true); order.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(names.begin(), names.end(), [&](const QString &a, const QString &b) { return here[a].folder != here[b].folder ? here[a].folder : order.compare(a, b) < 0; });
    for (const QString &n : std::as_const(names)) {
        const Child &c = here[n];
        out << QVariantMap{{u"name"_s, n}, {u"path"_s, start + n}, {u"real"_s, c.real}, {u"folder"_s, c.folder}, {u"bytes"_s, qreal(c.size)}, {u"things"_s, c.things}, {u"picture"_s, Kinds::of(start + n, c.folder).second}};
    }
    return out;
}
void Pack::view(const QString &name) {
    const QString home = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/glos/inside"_s;
    // What was looked at before today is thrown away.
    for (const auto &d : QDir(home).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) if (d.lastModified().daysTo(QDateTime::currentDateTime()) >= 1) QDir(d.filePath()).removeRecursively();
    const QString folder = home + u'/' + QString::fromLatin1(QCryptographicHash::hash((m_path + u'\n' + QString::number(QFileInfo(m_path).lastModified().toMSecsSinceEpoch()) + u'\n' + name).toUtf8(), QCryptographicHash::Sha1).toHex().left(16));
    const QString file = folder + u'/' + name.section(u'/', -1, -1, QString::SectionSkipEmpty);
    if (QFile::exists(file)) { emit viewed(file, {}); return; }
    QDir().mkpath(folder);
    QFile::setPermissions(home, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    auto *p = new QProcess(this);
    const QString part = folder + u"/.part"_s;
    p->setStandardOutputFile(part);
    connect(p, &QProcess::finished, this, [this, p, part, file, folder](int code, QProcess::ExitStatus how) {
        const bool locked = p->readAllStandardError().toLower().contains("passphrase");
        p->deleteLater();
        if (how == QProcess::NormalExit && code == 0 && QFile::rename(part, file)) { QFile::setPermissions(file, QFile::ReadOwner); emit viewed(file, {}); return; }
        QDir(folder).removeRecursively();
        emit viewed({}, locked ? u"It is locked with a password, which Files cannot open yet."_s : u"It cannot be opened. The packed file may be damaged."_s);
    });
    if (const QString alone = lonely(m_path); !alone.isEmpty()) { p->setStandardInputFile(m_path); p->start(alone, {u"-dc"_s}); }
    else { p->setStandardInputFile(QProcess::nullDevice()); p->start(u"bsdtar"_s, {u"-xOf"_s, m_path, u"--"_s, pattern(name)}); }
}
