#include "folder.h"
#include "safe.h"
#include <QUrl>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QMimeDatabase>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QThreadPool>
#include <algorithm>
#include <optional>

using namespace Qt::StringLiterals;

// ---- Folder
namespace {
Entry entryOf(const QFileInfo &i) {
    Entry e;
    e.path = i.absoluteFilePath(); e.name = i.fileName(); e.folder = i.isDir(); e.link = i.isSymLink();
    e.size = e.folder ? 0 : i.size(); e.time = i.lastModified().toMSecsSinceEpoch();
    return e;
}
bool fits(const QFileInfo &i, const QStringList &only) { // folders always do, or nobody could get to a file in one
    if (only.isEmpty() || i.isDir()) return true;
    static const QMimeDatabase db;
    std::optional<QMimeType> type;
    for (const auto &o : only) {
        if (o == u"*" || o == u"*/*") return true;
        if (!o.contains(u'/')) { if (QRegularExpression(QRegularExpression::wildcardToRegularExpression(o), QRegularExpression::CaseInsensitiveOption).match(i.fileName()).hasMatch()) return true; continue; }
        if (o == u"/") continue;
        if (!type) type = db.mimeTypeForFile(i);
        if (o.endsWith(u"/*") ? type->name().startsWith(o.chopped(1)) : type->inherits(o)) return true;
    }
    return false;
}
}
Folder::Folder(QObject *parent) : QAbstractListModel(parent) {
    m_words.setNumericMode(true);
    m_words.setCaseSensitivity(Qt::CaseInsensitive);
    m_words.setIgnorePunctuation(false);
    m_soon.setSingleShot(true);
    m_soon.setInterval(120);
    connect(&m_soon, &QTimer::timeout, this, [this] { read(false); });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { if (!m_soon.isActive()) m_soon.start(); });
}
Folder::~Folder() { if (m_stop) *m_stop = true; }

QHash<int, QByteArray> Folder::roleNames() const {
    return {{Name, "name"}, {Path, "path"}, {IsFolder, "folder"}, {Size, "size"}, {Time, "time"}, {Kind, "kind"}, {Picture, "picture"}, {Hidden, "faded"}, {Picked, "picked"}, {Where, "where"}, {Photo, "photo"}};
}
QVariant Folder::data(const QModelIndex &index, int role) const {
    if (index.row() < 0 || index.row() >= m_all.size()) return {};
    const Entry &e = m_all[index.row()];
    switch (role) {
    case Name: return e.name;
    case Path: return e.path;
    case IsFolder: return e.folder;
    case Size: return e.folder ? QString() : sizeWord(e.size);
    case Time: return e.time;
    case Kind: return Kinds::of(e.path, e.folder).first;
    case Picture: return Kinds::of(e.path, e.folder).second;
    case Hidden: return e.name.startsWith(u'.');
    case Picked: return m_picked.contains(e.path);
    case Where: return e.where;
    case Photo: return !e.folder && e.size > 0 && e.size < 200000000 && Kinds::of(e.path, false).second == u"file-picture";
    }
    return {};
}
void Folder::setPath(const QString &path) {
    if (path == m_path) return;
    m_path = path;
    if (!m_find.isEmpty()) { m_find.clear(); emit findChanged(); }
    m_picked.clear();
    m_at = m_from = -1;
    emit pathChanged();
    read(true);
    emit pickedChanged();
    emit atChanged();
}
void Folder::setFind(const QString &find) {
    if (find == m_find) return;
    const bool fresh = m_find.trimmed().isEmpty() != find.trimmed().isEmpty();
    m_find = find;
    emit findChanged();
    pickNone();
    read(fresh);
}
void Folder::setHidden(bool on) { if (on == m_hidden) return; m_hidden = on; emit hiddenChanged(); read(false); }
void Folder::setOrder(const QString &order) { if (order == m_order) return; m_order = order; emit orderChanged(); read(true); }
void Folder::setBackwards(bool on) { if (on == m_back) return; m_back = on; emit orderChanged(); read(true); }
void Folder::setOnly(const QStringList &only) { if (only == m_only) return; m_only = only; emit onlyChanged(); pickNone(); read(true); }
void Folder::again() { read(false); }

bool Folder::before(const Entry &a, const Entry &b) const {
    if (a.folder != b.folder) return a.folder;
    int c = 0;
    if (m_order == u"time") c = a.time > b.time ? -1 : a.time < b.time ? 1 : 0; // the newest first
    else if (m_order == u"size") c = a.size > b.size ? -1 : a.size < b.size ? 1 : 0;
    else if (m_order == u"kind") c = m_words.compare(Kinds::of(a.path, a.folder).first, Kinds::of(b.path, b.folder).first);
    if (c == 0) c = m_words.compare(a.name, b.name);
    if (c == 0) c = a.path.compare(b.path);
    return m_back ? c > 0 : c < 0;
}

void Folder::read(bool fresh) {
    if (m_stop) *m_stop = true;
    m_stop = std::make_shared<std::atomic<bool>>(false);
    const auto filters = QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System | (m_hidden ? QDir::Hidden : QDir::Filter(0));
    const bool trash = m_path == u"trash:";
    const QStringList roots = trash ? Safe::trashFolders() : QStringList{m_path};
    const auto kept = m_watcher.directories();
    if (kept != roots) {
        if (!kept.isEmpty()) m_watcher.removePaths(kept);
        QStringList real;
        for (const auto &r : roots) if (QFileInfo(r).isDir()) real << r;
        if (!real.isEmpty()) m_watcher.addPaths(real);
    }
    QString problem;
    if (!trash) {
        const QFileInfo i(m_path);
        if (!i.isDir()) problem = u"This folder is not here any more."_s;
        else if (!i.isReadable() || !i.isExecutable()) problem = u"You are not allowed to look in this folder."_s;
    }
    if (problem != m_problem) { m_problem = problem; emit problemChanged(); }

    const QString want = m_find.trimmed();
    QList<Entry> next;
    for (const auto &r : roots)
        for (const auto &i : QDir(r).entryInfoList(filters, QDir::NoSort))
            if (!Safe::unfinished(i.fileName()) && fits(i, m_only) && (want.isEmpty() || i.fileName().contains(want, Qt::CaseInsensitive))) next << entryOf(i);
    take(std::move(next), fresh);

    const bool deep = !want.isEmpty() && !trash && problem.isEmpty();
    if (deep != m_looking) { m_looking = deep; emit lookingChanged(); }
    if (!deep) return;
    // The folders below follow from a second thread, and it stops at 500: by then the word is too short to help.
    QThreadPool::globalInstance()->start([this, stop = m_stop, root = m_path, want, filters, only = m_only] {
        QList<Entry> found;
        QStringList todo{root};
        for (qsizetype n = 0; n < todo.size() && n < 60000 && found.size() < 500 && !*stop; ++n) {
            QDirIterator it(todo[n], filters);
            while (it.hasNext() && !*stop) {
                it.next();
                const QFileInfo i = it.fileInfo();
                if (Safe::unfinished(i.fileName())) continue;
                if (n > 0 && i.fileName().contains(want, Qt::CaseInsensitive) && fits(i, only)) {
                    Entry e = entryOf(i);
                    e.where = todo[n].mid(root.size() + (root == u"/" ? 0 : 1));
                    found << e;
                }
                if (i.isDir() && !i.isSymLink() && !(root == u"/" && (i.filePath() == u"/proc" || i.filePath() == u"/sys"))) todo << i.filePath();
            }
        }
        if (*stop) return;
        QMetaObject::invokeMethod(this, [this, stop, found = std::move(found)] {
            if (*stop) return;
            QList<Entry> all;
            for (const auto &e : std::as_const(m_all)) if (e.where.isEmpty()) all << e;
            m_looking = false;
            take(all + found, false);
            emit lookingChanged();
        });
    });
}

// Goes from the old list to the new one, so what stays does not flicker or lose its place.
void Folder::take(QList<Entry> next, bool fresh) {
    std::sort(next.begin(), next.end(), [this](const Entry &a, const Entry &b) { return before(a, b); });
    const int had = m_all.size();
    const QString here = m_at >= 0 && m_at < m_all.size() ? m_all[m_at].path : QString();
    if (fresh || m_all.isEmpty() || next.isEmpty()) {
        beginResetModel();
        m_all = std::move(next);
        endResetModel();
    } else {
        QSet<QString> stay;
        for (const auto &e : std::as_const(next)) stay << e.path;
        for (int i = m_all.size() - 1; i >= 0; --i) // gone, or changed so that it may belong elsewhere
            if (!stay.contains(m_all[i].path)) { beginRemoveRows({}, i, i); m_all.removeAt(i); endRemoveRows(); }
        QHash<QString, int> spot;
        for (int i = 0; i < next.size(); ++i) {
            if (i < m_all.size() && m_all[i].path == next[i].path) {
                if (m_all[i] != next[i]) { m_all[i] = next[i]; emit dataChanged(index(i), index(i)); }
                continue;
            }
            int j = -1;
            for (int k = i + 1; k < m_all.size(); ++k) if (m_all[k].path == next[i].path) { j = k; break; }
            if (j >= 0) { beginRemoveRows({}, j, j); m_all.removeAt(j); endRemoveRows(); }
            beginInsertRows({}, i, i); m_all.insert(i, next[i]); endInsertRows();
        }
    }
    if (had != m_all.size()) emit countChanged();
    // What is gone cannot stay picked.
    QSet<QString> now;
    int at = -1;
    for (int i = 0; i < m_all.size(); ++i) { now << m_all[i].path; if (m_all[i].path == here) at = i; }
    const int before = m_picked.size();
    m_picked.intersect(now);
    if (at != m_at) { m_at = at; emit atChanged(); }
    if (m_from >= m_all.size()) m_from = -1;
    if (!m_wanted.isEmpty()) {
        const auto w = m_wanted;
        QList<int> rows;
        for (int i = 0; i < m_all.size(); ++i) if (w.contains(m_all[i].path)) rows << i;
        if (rows.size() == w.size()) m_wanted.clear();
        if (!rows.isEmpty()) { pickRows(rows, false); setAt(rows.first()); m_from = rows.first(); emit shown(rows.first()); return; }
    }
    if (before != m_picked.size() || fresh) emit pickedChanged();
}

QStringList Folder::picked() const {
    QStringList l;
    for (const auto &e : m_all) if (m_picked.contains(e.path)) l << e.path;
    return l;
}
void Folder::setAt(int at) { at = qBound(-1, at, int(m_all.size()) - 1); if (at != m_at) { m_at = at; emit atChanged(); } }
void Folder::pick(int row, bool add, bool range) {
    if (row < 0 || row >= m_all.size()) return;
    if (range && m_from >= 0) {
        if (!add) m_picked.clear();
        for (int i = qMin(row, m_from); i <= qMax(row, m_from); ++i) m_picked << m_all[i].path;
    } else {
        const QString &p = m_all[row].path;
        if (!add) m_picked = {p};
        else if (!m_picked.remove(p)) m_picked << p;
        m_from = row;
    }
    setAt(row);
    tell(0, m_all.size() - 1);
    emit pickedChanged();
}
void Folder::pickAll() { for (const auto &e : std::as_const(m_all)) m_picked << e.path; tell(0, m_all.size() - 1); emit pickedChanged(); }
void Folder::pickNone() { if (m_picked.isEmpty()) return; m_picked.clear(); tell(0, m_all.size() - 1); emit pickedChanged(); }
void Folder::pickRows(const QList<int> &rows, bool add) {
    if (!add) m_picked.clear();
    for (int r : rows) if (r >= 0 && r < m_all.size()) m_picked << m_all[r].path;
    tell(0, m_all.size() - 1);
    emit pickedChanged();
}
void Folder::show(const QStringList &paths) { if (paths.isEmpty()) return; m_wanted = paths; read(false); }
int Folder::startingWith(const QString &letters, int after) const {
    for (int n = 0; n < m_all.size(); ++n)
        if (const int i = (after + n) % m_all.size(); m_all[i].name.startsWith(letters, Qt::CaseInsensitive)) return i;
    return -1;
}
QVariantMap Folder::get(int row) const { return row >= 0 && row < m_all.size() ? about(m_all[row].path) : QVariantMap(); }
QVariantMap Folder::about(const QString &path) const {
    const QFileInfo i(path);
    if (!i.exists() && !i.isSymLink()) return {};
    const auto [kind, picture] = Kinds::of(path, i.isDir());
    return {{u"name"_s, i.fileName()}, {u"path"_s, path}, {u"folder"_s, i.isDir()}, {u"kind"_s, i.isSymLink() && !i.exists() ? u"Broken link"_s : kind}, {u"picture"_s, picture}, {u"size"_s, i.isDir() ? amount(path) : sizeWord(i.size())},
        {u"bytes"_s, i.isDir() ? 0 : i.size()}, {u"time"_s, i.lastModified().toMSecsSinceEpoch()}, {u"photo"_s, picture == u"file-picture" && i.size() > 0 && i.size() < 200000000}};
}
QString Folder::amount(const QString &folder) const {
    const QDir d(folder);
    if (!d.isReadable()) return u"Locked"_s;
    const int n = d.entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System | (m_hidden ? QDir::Hidden : QDir::Filter(0)), QDir::NoSort).size();
    return n == 0 ? u"Empty"_s : n == 1 ? u"1 item"_s : u"%1 items"_s.arg(n);
}
QString Folder::sizeWord(qreal n) const {
    if (n < 1000) return n == 1 ? u"1 byte"_s : u"%1 bytes"_s.arg(n);
    const char *unit = "KB";
    n /= 1000;
    if (n >= 999.5) { n /= 1000; unit = "MB"; }
    if (n >= 999.5) { n /= 1000; unit = "GB"; }
    if (n >= 999.5) { n /= 1000; unit = "TB"; }
    return QLocale().toString(n, 'f', n < 10 && unit[0] != 'K' ? 1 : 0) + u' ' + QString::fromLatin1(unit);
}
QString Folder::peek(const QString &path) const {
    QFile f(path);
    if (!QFileInfo(path).isFile() || !f.open(QIODevice::ReadOnly)) return {};
    const QByteArray start = f.read(100000);
    if (start.isEmpty() || start.contains('\0')) return {};
    const QString text = QString::fromUtf8(start);
    return text.count(QChar::ReplacementCharacter) > 2 + text.size() / 100 ? QString() : text;
}
QString Folder::whole(const QString &said) {
    if (said.isEmpty() || said == u"trash:" || said == u"computer:" || said == u"network:") return said;
    if (said.startsWith(u"trash:"_s)) return u"trash:"_s;
    return QDir::cleanPath(QDir::current().absoluteFilePath(said.startsWith(u"file:"_s) ? QUrl(said).toLocalFile() : said));
}
bool Folder::isFolder(const QString &path) const { return path == u"trash:" || QFileInfo(path).isDir(); }
bool Folder::isThere(const QString &path) const { return Safe::there(path); }

// ---- Computer
// Is it in use by GlOS itself? Then it is no drive of somebody else.
static bool inUse(const QStringList &places) { return std::any_of(places.cbegin(), places.cend(), [](const QString &p) { return !p.startsWith("/run/media/"_L1) && !p.startsWith("/mnt"_L1); }); }
void Computer::look() {
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        QVariantList now;
        const auto walk = [&](auto &&self, const QJsonArray &list, bool loose, const QString &model) -> void {
            for (const auto &v : list) {
                const auto o = v.toObject();
                const bool away = loose || o["rm"_L1].toBool() || o["hotplug"_L1].toBool();
                const QString maker = o["model"_L1].toString().trimmed().isEmpty() ? model : o["model"_L1].toString().trimmed();
                QStringList places;
                for (const auto &m : o["mountpoints"_L1].toArray()) if (!m.isNull()) places << m.toString();
                const QString fs = o["fstype"_L1].toString();
                // A locked drive (BitLocker, or the lock of Linux) leads to what is in it, once it is open. Both are one drive for people.
                const bool lock = fs == "BitLocker"_L1 || fs == "crypto_LUKS"_L1;
                const auto within = lock ? o["children"_L1].toArray().first().toObject() : QJsonObject();
                if (lock) for (const auto &m : within["mountpoints"_L1].toArray()) if (!m.isNull()) places << m.toString();
                const bool main = places.contains(u"/"_s);
                // What belongs to Windows, another Linux or somebody else, inside the computer. Not their parts for starting and repairing, and none of ours.
                static const QSet<QString> known{u"ntfs"_s, u"exfat"_s, u"vfat"_s, u"BitLocker"_s, u"crypto_LUKS"_s, u"ext2"_s, u"ext3"_s, u"ext4"_s, u"btrfs"_s, u"xfs"_s, u"f2fs"_s};
                static const QSet<QString> hidden{u"c12a7328-f81f-11d2-ba4b-00a0c93ec93b"_s, u"de94bba4-06d1-4d40-a16a-bfd50179d6ac"_s, u"e3c9e316-0b5c-4db8-817d-f92df00215ae"_s, u"bc13c2ff-59e6-4262-a352-b275fd6f7172"_s, u"0x27"_s, u"0xef"_s};
                const bool other = !away && known.contains(fs) && !hidden.contains(o["parttype"_L1].toString().toLower()) && !o["partlabel"_L1].toString().startsWith("GlOS"_L1) && !inUse(places);
                if ((main || (away && !inUse(places)) || other || places.join(u' ').contains("/run/media"_L1) || places.join(u' ').contains("/mnt"_L1)) && !fs.isEmpty() && fs != "swap"_L1 && !places.contains(u"/boot"_s)) {
                    // A volume people made for themselves. Its letter is in the name of its part.
                    static const QRegularExpression ours(u"^GlOS-([D-Z])$"_s);
                    QString letter = main ? u"C"_s : ours.match(o["partlabel"_L1].toString()).captured(1);
                    if (!main && !places.contains(u"/mnt/"_s + letter)) letter.clear();
                    const QString place = main ? u"/"_s : letter.isEmpty() ? places.value(0) : u"/mnt/"_s + letter;
                    const QStorageInfo s(place);
                    QString name = (lock ? within : o)["label"_L1].toString();
                    if (name.isEmpty()) name = o["label"_L1].toString(); // still locked
                    if (main) name = u"GlOS"_s;
                    else if (name.isEmpty() && !away) name = fs == "ntfs"_L1 || fs == "BitLocker"_L1 ? u"Windows"_s : u"Disk"_s;
                    else if (name.isEmpty()) name = maker.isEmpty() ? u"USB stick"_s : maker;
                    if (!letter.isEmpty()) name += u" (%1:)"_s.arg(letter);
                    qsizetype at = 0; // GlOS first, then the volumes by their letters, and what is plugged in below them
                    const auto rank = [](const QString &l) { return l.isEmpty() ? u"~"_s : l; };
                    while (at < now.size() && rank(now[at].toMap()[u"letter"_s].toString()) <= rank(letter)) ++at;
                    now.insert(at, QVariantMap{{u"letter"_s, letter}, {u"device"_s, o["path"_L1].toString()}, {u"name"_s, name}, {u"path"_s, place}, {u"away"_s, away && !main}, {u"locked"_s, lock && within.isEmpty()}, {u"size"_s, place.isEmpty() ? o["size"_L1].toDouble() : double(s.bytesTotal())}, {u"free"_s, place.isEmpty() ? 0.0 : double(s.bytesAvailable())}});
                }
                if (!lock) self(self, o["children"_L1].toArray(), away, maker);
            }
        };
        walk(walk, QJsonDocument::fromJson(p->readAllStandardOutput()).object()["blockdevices"_L1].toArray(), false, {});
        p->deleteLater();
        if (now != m_disks) { m_disks = now; emit disksChanged(); }
    });
    connect(p, &QProcess::errorOccurred, p, [p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) p->deleteLater(); });
    p->start(u"lsblk"_s, {u"-J"_s, u"-b"_s, u"-o"_s, u"NAME,PATH,LABEL,PARTLABEL,PARTTYPE,SIZE,FSTYPE,MOUNTPOINTS,RM,HOTPLUG,MODEL"_s});
}
static const QString Volumes = u"/usr/lib/glos/glos-volumes"_s, Drive = u"/usr/lib/glos/glos-drive"_s;
void Computer::measure() {
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        const auto now = QJsonDocument::fromJson(p->readAllStandardOutput()).object().toVariantMap();
        if (now != m_layout) { m_layout = now; emit layoutChanged(); }
        p->deleteLater();
    });
    connect(p, &QProcess::errorOccurred, p, [p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) p->deleteLater(); });
    p->start(Volumes, {u"list"_s});
}
void Computer::change(const QStringList &what, const QString &word) {
    if (!m_changing.isEmpty()) return;
    // It goes on by itself when this window is closed, so it does not belong to us.
    auto *p = new QProcess;
    now(u"ask"_s);
    auto letter = std::make_shared<QString>();
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p, letter] {
        while (p->canReadLine()) {
            const QString line = QString::fromUtf8(p->readLine()).trimmed();
            if (line.startsWith("doing "_L1)) now(line.mid(6));
            else if (line.startsWith("done "_L1)) *letter = line.mid(5);
        }
    });
    const auto end = [this, p, letter](int code) {
        const QString why = QString::fromUtf8(p->readAllStandardError()).trimmed().section(u'\n', -1);
        now({});
        look(); measure();
        if (!letter->isEmpty() && code == 0) emit changed(*letter, {});
        else if (code == 126 || code == 127) emit changed({}, {}); // the password was not given
        else emit changed({}, why.isEmpty() ? u"This did not work. Restart the computer and look again."_s : why);
    };
    connect(p, &QProcess::finished, this, end);
    connect(p, &QProcess::finished, p, &QObject::deleteLater);
    connect(p, &QProcess::errorOccurred, this, [end, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { end(1); p->deleteLater(); } });
    p->start(u"pkexec"_s, QStringList{u"--disable-internal-agent"_s, u"/usr/lib/glos/glos-admin"_s, u"volumes"_s} + what);
    if (!word.isEmpty()) p->write(word.toUtf8() + '\n');
    p->closeWriteChannel();
}
void Computer::connectDisk(const QString &device, const QString &word) {
    auto *p = new QProcess(this);
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { emit said(u"Drives cannot be opened: a part of GlOS is missing."_s); p->deleteLater(); } });
    connect(p, &QProcess::finished, this, [this, p, device](int code) {
        QString at, only;
        for (const auto &line : QString::fromUtf8(p->readAllStandardOutput()).split(u'\n')) {
            if (line.startsWith("at "_L1)) at = line.mid(3);
            else if (line.startsWith("only "_L1)) only = line.mid(5);
        }
        if (code == 3 || code == 4) emit locked(device, code == 4);
        else if (code != 0 || at.isEmpty()) { emit connected({}); emit said(u"This drive could not be opened."_s); }
        else {
            emit connected(at);
            if (only == "asleep"_L1) emit said(u"Windows is only asleep, so nothing can be changed on this drive. Start Windows once and choose Restart there."_s);
            else if (!only.isEmpty()) emit said(u"Nothing can be changed on this drive until Windows has checked it."_s);
        }
        p->deleteLater();
        look();
    });
    p->start(Drive, {u"open"_s, device});
    p->write(word.toUtf8() + '\n'); // never on the command line, where others can read it
    p->closeWriteChannel();
}
void Computer::eject(const QString &device) {
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, device](int code) {
        if (code != 0) emit said(u"Something is still using it. Close what is open from it and try again."_s);
        else QProcess::startDetached(u"udisksctl"_s, {u"power-off"_s, u"-b"_s, device});
        emit said(code == 0 ? u"You can take it out now."_s : QString());
        p->deleteLater();
        look();
    });
    p->start(Drive, {u"close"_s, device});
}
namespace {
struct App { QString id, name, icon; QStringList types; };
QList<App> installed() {
    QList<App> all;
    QSet<QString> seen;
    for (const auto &d : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        QDirIterator it(d, {u"*.desktop"_s}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            QFile f(it.next());
            App a{QString(f.fileName().mid(d.size() + 1)).replace(u'/', u'-'), {}, {}, {}};
            if (seen.contains(a.id) || !f.open(QIODevice::ReadOnly)) continue;
            seen << a.id;
            bool main = false, hide = false;
            while (!f.atEnd()) {
                const QString l = QString::fromUtf8(f.readLine()).trimmed();
                if (l.startsWith(u'[')) main = l == "[Desktop Entry]"_L1;
                else if (!main) continue;
                else if (l.startsWith("Name="_L1)) a.name = l.mid(5);
                else if (l.startsWith("Icon="_L1)) a.icon = l.mid(5);
                else if (l.startsWith("MimeType="_L1)) a.types = l.mid(9).split(u';', Qt::SkipEmptyParts);
                else if (l == "NoDisplay=true"_L1 || l == "Hidden=true"_L1) hide = true;
            }
            if (!hide && !a.types.isEmpty()) all << a;
        }
    }
    return all;
}
// Tells the desktop what was opened. When that app is open already, its window may now come to the front.
void opening(QString app) {
    if (app.endsWith(u".desktop"_s)) app.chop(8);
    app.remove(QRegularExpression(u"[^\\w.-]"_s));
    QProcess::startDetached(u"hyprctl"_s, {u"eval"_s, u"glos_opening(\"%1\")"_s.arg(app)});
}
QString usual(const QString &type) {
    QProcess p;
    p.start(u"xdg-mime"_s, {u"query"_s, u"default"_s, type});
    p.waitForFinished(2000);
    return QString::fromUtf8(p.readAllStandardOutput()).trimmed();
}
}
QVariantList Computer::appsFor(const QString &path) const {
    const auto type = QMimeDatabase().mimeTypeForFile(path);
    const QString best = usual(type.name());
    QVariantList l;
    for (const auto &a : installed())
        if (std::any_of(a.types.cbegin(), a.types.cend(), [&](const QString &t) { return type.inherits(t); }))
            l.insert(a.id == best ? 0 : l.size(), QVariantMap{{u"id"_s, a.id}, {u"name"_s, a.name}, {u"icon"_s, a.icon}, {u"usual"_s, a.id == best}});
    return l;
}
bool Computer::open(const QString &path) {
    // The usual app may be a helper that is not in the lists, such as the one for shortcuts.
    const QString best = usual(QMimeDatabase().mimeTypeForFile(path).name());
    if (!best.isEmpty() && !QStandardPaths::locate(QStandardPaths::ApplicationsLocation, best).isEmpty()) { openWith(path, best, false); return true; }
    const auto apps = appsFor(path);
    if (apps.isEmpty()) return false;
    openWith(path, apps.first().toMap()[u"id"_s].toString(), false);
    return true;
}
void Computer::openWith(const QString &path, const QString &app, bool always) {
    if (always) QProcess::startDetached(u"xdg-mime"_s, {u"default"_s, app, QMimeDatabase().mimeTypeForFile(path).name()});
    const QString file = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, app);
    if (file.isEmpty() || !QProcess::startDetached(u"gio"_s, {u"launch"_s, file, path}, QFileInfo(path).path())) emit said(u"That app did not start."_s);
    else opening(app);
}
bool Computer::start(const QStringList &command) { return !command.isEmpty() && QProcess::startDetached(command.first(), command.mid(1), QDir::homePath()); }
QVariantMap Computer::run(const QStringList &command) const {
    QProcess p;
    p.start(command.value(0), command.mid(1));
    p.waitForFinished(3000);
    return {{u"ok"_s, p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0 && p.error() == QProcess::UnknownError}, {u"out"_s, QString::fromUtf8(p.readAllStandardOutput())}};
}
