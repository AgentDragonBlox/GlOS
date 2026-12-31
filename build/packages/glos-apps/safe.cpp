#include "safe.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStorageInfo>
#include <QUrl>
#include <cerrno>
#include <climits>
#include <cstdio>
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace Safe {
namespace {
constexpr auto Stopped = "Stopped.";
QByteArray c(const QString &p) { return QFile::encodeName(p); }
QString nameOf(const QString &p) { return p.section(QLatin1Char('/'), -1); }
QString folderOf(const QString &p) { const auto f = p.section(QLatin1Char('/'), 0, -2); return f.isEmpty() ? QStringLiteral("/") : f; }
QString about(const QString &path, int error) { return QStringLiteral("\u201c%1\u201d: %2").arg(nameOf(path), word(error)); }

QStringList entries(const QString &folder, int *error) {
    QStringList all;
    DIR *d = opendir(c(folder).constData());
    if (!d) { *error = errno; return all; }
    errno = 0;
    while (const dirent *e = readdir(d)) {
        const QByteArray n(e->d_name);
        if (n != "." && n != "..") all << QFile::decodeName(n);
        errno = 0;
    }
    *error = errno;
    closedir(d);
    return all;
}

QString copyFile(const QString &from, const QString &to, const struct stat &was, Watch &watch) {
    const int in = open(c(from).constData(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (in < 0) return about(from, errno);
    const int out = open(c(to).constData(), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (out < 0) { const int e = errno; close(in); return about(from, e); }
    QString wrong;
    qint64 written = 0;
    bool plain = false;
    QByteArray room;
    while (wrong.isEmpty()) {
        if (watch.stop) { wrong = QString::fromLatin1(Stopped); break; }
        ssize_t n = -1;
        if (!plain) {
            n = copy_file_range(in, nullptr, out, nullptr, 32 << 20, 0);
            // Some disks cannot do it this way, and some files say they are empty when they are not.
            if ((n < 0 && errno != EINTR && errno != ENOSPC && errno != EIO && errno != EDQUOT) || (n == 0 && written < was.st_size)) { plain = true; continue; }
        } else {
            if (room.isEmpty()) room.resize(1 << 20);
            n = read(in, room.data(), room.size());
            for (ssize_t at = 0; n > 0 && at < n;) {
                const ssize_t w = write(out, room.constData() + at, n - at);
                if (w < 0 && errno == EINTR) continue;
                if (w <= 0) { wrong = about(from, w ? errno : EIO); break; }
                at += w;
            }
        }
        if (n < 0 && errno == EINTR) continue;
        if (n < 0 && wrong.isEmpty()) wrong = about(from, errno);
        if (n <= 0) break;
        written += n;
        watch.done += n;
        if (watch.tell) watch.tell(watch.done, watch.all);
    }
    struct stat now;
    if (wrong.isEmpty() && (fstat(in, &now) != 0 || now.st_size != written || now.st_mtim.tv_sec != was.st_mtim.tv_sec || now.st_mtim.tv_nsec != was.st_mtim.tv_nsec))
        wrong = QStringLiteral("\u201c%1\u201d changed while it was being copied. Try again.").arg(nameOf(from));
    if (wrong.isEmpty()) {
        (void)!fchmod(out, was.st_mode & 0777); // a USB stick may not keep these
        const timespec times[2] = {was.st_atim, was.st_mtim};
        futimens(out, times);
    }
    close(in);
    if (close(out) != 0 && wrong.isEmpty()) wrong = about(from, errno);
    return wrong;
}

QString copyAny(const QString &from, const QString &to, Watch &watch) {
    struct stat s;
    if (lstat(c(from).constData(), &s) != 0) return about(from, errno);
    if (watch.stop) return QString::fromLatin1(Stopped);
    if (S_ISREG(s.st_mode)) return copyFile(from, to, s, watch);
    if (S_ISLNK(s.st_mode)) {
        QByteArray target(PATH_MAX, 0);
        const ssize_t n = readlink(c(from).constData(), target.data(), target.size() - 1);
        if (n < 0) return about(from, errno);
        target.truncate(n);
        return symlink(target.constData(), c(to).constData()) == 0 ? QString() : about(from, errno);
    }
    if (!S_ISDIR(s.st_mode)) return QStringLiteral("\u201c%1\u201d is not a file that can be copied.").arg(nameOf(from));
    int error = 0;
    const auto names = entries(from, &error);
    if (error) return about(from, error);
    if (mkdir(c(to).constData(), 0700) != 0) return about(from, errno);
    for (const auto &n : names)
        if (const auto wrong = copyAny(from + u'/' + n, to + u'/' + n, watch); !wrong.isEmpty()) return wrong;
    (void)!chmod(c(to).constData(), s.st_mode & 0777);
    const timespec times[2] = {s.st_atim, s.st_mtim};
    utimensat(AT_FDCWD, c(to).constData(), times, 0);
    return {};
}

// Takes away a folder and what is in it. Never follows links, and never goes on to another disk.
QString eraseAny(const QString &path, dev_t disk) {
    struct stat s;
    if (lstat(c(path).constData(), &s) != 0) return errno == ENOENT ? QString() : about(path, errno);
    if (!S_ISDIR(s.st_mode)) return unlink(c(path).constData()) == 0 ? QString() : about(path, errno);
    if (s.st_dev != disk) return QStringLiteral("\u201c%1\u201d is another disk, so it was left alone.").arg(nameOf(path));
    int error = 0;
    const auto names = entries(path, &error);
    if (error) return about(path, error);
    for (const auto &n : names)
        if (const auto wrong = eraseAny(path + u'/' + n, disk); !wrong.isEmpty()) return wrong;
    return rmdir(c(path).constData()) == 0 ? QString() : about(path, errno);
}

QString noteOf(const QString &path) { // .../files/x -> .../info/x.trashinfo
    const auto trash = folderOf(folderOf(path));
    return nameOf(folderOf(path)) == u"files" ? trash + QStringLiteral("/info/") + nameOf(path) + QStringLiteral(".trashinfo") : QString();
}
}

QString word(int e) {
    switch (e) {
    case EACCES: case EPERM: return QStringLiteral("you are not allowed to do that here.");
    case ENOSPC: case EDQUOT: return QStringLiteral("there is no room left.");
    case EROFS: return QStringLiteral("this disk can only be read.");
    case EEXIST: case ENOTEMPTY: return QStringLiteral("that name is taken.");
    case ENOENT: return QStringLiteral("it is not there any more.");
    case ENAMETOOLONG: return QStringLiteral("the name is too long.");
    case EFBIG: return QStringLiteral("it is too large for this disk.");
    case EINVAL: return QStringLiteral("this disk does not allow that name.");
    case EIO: return QStringLiteral("the disk did not answer properly.");
    case EXDEV: return QStringLiteral("EXDEV");
    case EBUSY: return QStringLiteral("something is using it.");
    default: return QString::fromLocal8Bit(strerror(e)) + u'.';
    }
}

bool there(const QString &path) { struct stat s; return lstat(c(path).constData(), &s) == 0; }

bool inside(const QString &path, const QString &folder) {
    // By what they really are, so a link to the same place does not fool it.
    struct stat f, s;
    if (stat(c(folder).constData(), &f) != 0) return false;
    for (QString p = QFileInfo(path).canonicalFilePath();; p = folderOf(p)) {
        if (p.isEmpty()) return false;
        if (stat(c(p).constData(), &s) == 0 && s.st_dev == f.st_dev && s.st_ino == f.st_ino) return true;
        if (p == u"/") return false;
    }
}

QString freeName(const QString &path) {
    if (!there(path)) return path;
    const QString folder = folderOf(path), name = nameOf(path);
    QString base = name, end;
    if (!QFileInfo(path).isDir() || QFileInfo(path).isSymLink()) {
        int dot = name.lastIndexOf(u'.');
        if (dot > 4 && name.mid(dot - 4, 4) == u".tar") dot -= 4;
        if (dot > 0) { base = name.left(dot); end = name.mid(dot); }
    }
    int n = 2;
    // "Notes 2" goes on to "Notes 3", not to "Notes 2 2".
    if (const int gap = base.lastIndexOf(u' '); gap > 0) {
        bool ok = false;
        const int had = base.mid(gap + 1).toInt(&ok);
        if (ok && had > 1 && had < 1000) { n = had + 1; base.truncate(gap); }
    }
    for (;; ++n)
        if (const QString next = QStringLiteral("%1/%2 %3%4").arg(folder == u"/" ? QString() : folder, base).arg(n).arg(end); !there(next)) return next;
}

qint64 weigh(const QString &path, const Watch *watch) {
    struct stat s;
    if ((watch && watch->stop) || lstat(c(path).constData(), &s) != 0) return 0;
    if (!S_ISDIR(s.st_mode)) return S_ISREG(s.st_mode) ? s.st_size : 0;
    int error = 0;
    qint64 sum = 0;
    for (const auto &n : entries(path, &error)) sum += weigh(path + u'/' + n, watch);
    return sum;
}

QString place(const QString &from, const QString &to) {
    if (renameat2(AT_FDCWD, c(from).constData(), AT_FDCWD, c(to).constData(), RENAME_NOREPLACE) == 0) return {};
    int e = errno;
    if ((e == EINVAL || e == ENOSYS) && !there(to)) { // a disk that does not know "do not replace"
        if (rename(c(from).constData(), c(to).constData()) == 0) return {};
        e = errno;
    }
    return e == EXDEV ? word(e) : about(e == ENOENT ? from : to, e);
}

QString hidden(const QString &folder) {
    static std::atomic<int> n = 0;
    return QStringLiteral("%1/.glos-%2-%3.part").arg(folder).arg(getpid()).arg(++n);
}
bool unfinished(const QString &name) { return name.startsWith(QLatin1String(".glos-")) && name.endsWith(QLatin1String(".part")); }

QString copyWhole(const QString &from, const QString &to, Watch &watch) {
    if (inside(folderOf(to), from)) return QStringLiteral("\u201c%1\u201d cannot be put inside itself.").arg(nameOf(from));
    if (there(to)) return about(to, EEXIST);
    const QString part = hidden(folderOf(to));
    QString wrong = copyAny(from, part, watch);
    if (wrong.isEmpty()) {
        if (const int d = open(c(folderOf(to)).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC); d >= 0) {
            if (syncfs(d) != 0) wrong = about(to, errno);
            close(d);
        }
    }
    if (wrong.isEmpty()) wrong = place(part, to);
    if (!wrong.isEmpty()) { erase(part); return wrong; }
    // Its real name has to be on the disk too, because a move deletes the original next.
    if (const int d = open(c(folderOf(to)).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC); d >= 0) {
        if (fsync(d) != 0 && (errno == EIO || errno == ENOSPC || errno == EDQUOT)) wrong = about(to, errno); // some disks cannot do it
        close(d);
    }
    return wrong;
}

QString moveWhole(const QString &from, const QString &to, Watch &watch) {
    if (inside(folderOf(to), from)) return QStringLiteral("\u201c%1\u201d cannot be put inside itself.").arg(nameOf(from));
    const QString first = place(from, to);
    if (first != u"EXDEV") return first;
    // Another disk. Look first whether the original may leave, so there are never two by surprise.
    if (access(c(folderOf(from)).constData(), W_OK) != 0) return about(from, errno);
    if (const auto wrong = copyWhole(from, to, watch); !wrong.isEmpty()) return wrong;
    if (const auto wrong = erase(from); !wrong.isEmpty())
        return QStringLiteral("The copy is safe, but part of the original stayed. %1").arg(wrong);
    return {};
}

QString toTrash(const QString &path, QString *now) {
    if (!there(path)) return about(path, ENOENT);
    QString in;
    if (!QFile::moveToTrash(path, &in) || in.isEmpty()) return QStringLiteral("\u201c%1\u201d cannot go to the trash from here.").arg(nameOf(path));
    if (there(path) || !there(in)) return QStringLiteral("\u201c%1\u201d did not reach the trash.").arg(nameOf(path));
    if (now) *now = in;
    return {};
}

QString trashedFrom(const QString &path) {
    QFile note(noteOf(path));
    if (!note.open(QIODevice::ReadOnly)) return {};
    while (!note.atEnd()) {
        const QByteArray line = note.readLine().trimmed();
        if (!line.startsWith("Path=")) continue;
        const QString was = QUrl::fromPercentEncoding(line.mid(5));
        // On other disks the note says where it was as seen from the top of that disk.
        return was.startsWith(u'/') ? was : QStorageInfo(path).rootPath() + u'/' + was;
    }
    return {};
}

QString fromTrash(const QString &path, const QString &to) {
    const QString note = noteOf(path);
    QDir().mkpath(folderOf(to));
    if (const auto wrong = place(path, to); !wrong.isEmpty()) return wrong;
    if (!note.isEmpty()) unlink(c(note).constData());
    return {};
}

QString erase(const QString &path) {
    struct stat s;
    if (lstat(c(path).constData(), &s) != 0) return errno == ENOENT ? QString() : about(path, errno);
    const QString note = noteOf(path);
    const QString wrong = eraseAny(path, s.st_dev);
    if (wrong.isEmpty() && !note.isEmpty() && trashFolders().contains(folderOf(path))) unlink(c(note).constData());
    return wrong;
}

QStringList trashFolders() {
    QString home = qEnvironmentVariable("XDG_DATA_HOME");
    if (home.isEmpty()) home = QDir::homePath() + QStringLiteral("/.local/share");
    QStringList all{home + QStringLiteral("/Trash/files")};
    for (const auto &v : QStorageInfo::mountedVolumes()) {
        if (!v.isReady() || v.rootPath() == u"/") continue;
        for (const auto &t : {QStringLiteral("/.Trash-%1/files"), QStringLiteral("/.Trash/%1/files")})
            if (const QString p = v.rootPath() + t.arg(getuid()); QFileInfo(p).isDir() && !all.contains(p)) all << p;
    }
    return all;
}
}
