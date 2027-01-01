// glos: short commands for this computer, in plain words. The ones that start with a dash are for the Terminal itself.
#include "days.h"
#include "kinds.h"
#include <QTextStream>
#include <QJsonArray>
#include <QCollator>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <cmath>
#include <cstdio>
#include <dirent.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace {
bool pictures = false; // are we in the GlOS Terminal?
constexpr auto Good = "\x1b[32m", Bad = "\x1b[91m", Dim = "\x1b[37m", Key = "\x1b[94m", Off = "\x1b[0m";
void say(const QString &s, const char *c = "") { if (*c && isatty(1)) std::printf("%s%s%s\n", c, qPrintable(s), Off); else std::printf("%s\n", qPrintable(s)); }
int fail(const QString &what, const QString &then = {}) { say(what, Bad); if (!then.isEmpty()) say(then, Dim); return 1; }
QString size(double n) { const char *u[] = {"KB", "MB", "GB", "TB"}; int i = 0; n /= 1000; while (n >= 999.5 && i < 3) { n /= 1000; ++i; } return QString::number(n, 'f', i > 1 && n < 10 ? 1 : 0) + u' ' + QString::fromLatin1(u[i]); }
int columns() { winsize w; return ioctl(1, TIOCGWINSZ, &w) == 0 && w.ws_col ? w.ws_col : 80; }
QString read(const QString &path) { QFile f(path); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); }
QString run(const QString &program, const QStringList &args, int *code = nullptr) {
    QProcess p;
    p.start(program, args);
    p.waitForFinished(20000);
    if (code) *code = p.error() == QProcess::UnknownError ? p.exitCode() : 127;
    return QString::fromUtf8(p.readAllStandardOutput());
}
int hand(const QStringList &command) { // the rest is up to another program, on this same screen
    QList<QByteArray> w; QList<char *> a;
    for (const auto &c : command) w << c.toLocal8Bit();
    for (auto &c : w) a << c.data();
    a << nullptr;
    std::fflush(stdout);
    execvp(a[0], a.data());
    return fail(u"“%1” is missing on this computer."_s.arg(command[0]));
}
void bar(const QString &name, double share, const char *colour, const QString &after) {
    const int room = qBound(8, columns() - 30, 28);
    std::printf("%-14s ", qPrintable(name.leftJustified(14)));
    if (pictures) std::printf("\x1b]7770;bar;%s;%d;%.3f\x07", colour, room, share);
    else for (int i = 0; i < room; ++i) std::fputs(i < share * room ? "#" : ".", stdout);
    std::printf("  %s%s%s\n", isatty(1) ? Dim : "", qPrintable(after), isatty(1) ? Off : "");
}
int width(const QString &s) { int n = 0; for (const char32_t c : s.toUcs4()) n += c < 0x300 ? 1 : wcwidth(c) < 0 ? 1 : wcwidth(c); return n; }
QString clean(QString s) { for (QChar &c : s) if (c.unicode() < 32 || (c.unicode() >= 127 && c.unicode() < 160)) c = u'?'; return s; } // a name may not steer the screen

double disk(const QString &path, dev_t on = 0, QSet<QString> skip = {}) { // real room on the disk, and links are not followed
    struct stat s;
    if (lstat(QFile::encodeName(path).constData(), &s) != 0 || (on && s.st_dev != on)) return 0;
    double sum = double(s.st_blocks) * 512 / (S_ISDIR(s.st_mode) ? 1 : qMax<nlink_t>(1, s.st_nlink));
    if (!S_ISDIR(s.st_mode)) return sum;
    DIR *d = opendir(QFile::encodeName(path).constData());
    if (!d) return sum;
    while (const dirent *e = readdir(d)) {
        const QByteArray n(e->d_name);
        if (n == "." || n == "..") continue;
        const QString p = path + (path.endsWith(u'/') ? u""_s : u"/"_s) + QFile::decodeName(n);
        if (!skip.contains(p)) sum += disk(p, s.st_dev);
    }
    closedir(d);
    return sum;
}

int info() {
    const auto look = QJsonDocument::fromJson(read(QDir::homePath() + u"/.config/glos/settings.json"_s).toUtf8()).object();
    const QString glass = look["glass"_L1].toString(u"clear"_s);
    const QString mem = read(u"/proc/meminfo"_s);
    const auto kb = [&](const char *k) { const auto m = QRegularExpression(QString::fromLatin1(k) + u":\\s+(\\d+)"_s).match(mem); return m.captured(1).toDouble() * 1024; };
    const double all = kb("MemTotal"), used = all - kb("MemAvailable");
    const auto named = QRegularExpression(u"^VERSION_ID=\"?([\\w.]+)"_s, QRegularExpression::MultilineOption).match(read(u"/usr/share/glos/os-release"_s));
    const QList<QPair<QString, QString>> rows{{u"System"_s, QString(u"GlOS "_s + named.captured(1)).trimmed()}, {u"Desktop"_s, u"Hyprland"_s}, {u"Look"_s, glass.left(1).toUpper() + glass.mid(1) + u" glass, "_s + (look["night"_L1].toBool() ? u"dark"_s : u"light"_s)},
        {u"Memory"_s, u"%1 of %2 GB"_s.arg(used / 1073741824, 0, 'f', 1).arg(std::ceil(all / 1073741824), 0, 'f', 0)}, {u"Disk"_s, size(QStorageInfo::root().bytesAvailable()) + u" free"_s}};
    const int in = pictures && columns() > 46 ? 17 : 0;
    for (int i = 0; i < rows.size(); ++i) {
        if (i == 0 && in) std::printf("\x1b]7770;picture;mark;13;6\x07\x1b[%dG", in + 1);
        else if (in) std::printf("\x1b[%dG", in + 1);
        std::printf("%s%-13s%s%s\n", isatty(1) ? Key : "", qPrintable(rows[i].first), isatty(1) ? Off : "", qPrintable(rows[i].second));
    }
    if (pictures) {
        if (in) std::printf("\x1b[%dG", in + 1);
        for (const char *c : {"#7cd4ff", "#a6e58a", "#ffd166", "#ff9d6e", "#ff8fa3", "#c3a6ff"}) std::printf("\x1b]7770;dot;%s;2\x07", c);
        std::printf("\n");
    }
    return 0;
}
int update() {
    const QString log = u"/var/log/pacman.log"_s;
    const qint64 before = QFile(log).size();
    say(u"Getting the newest version of everything. This can take a few minutes."_s, Dim);
    std::fflush(stdout);
    QProcess p;
    p.setProcessChannelMode(QProcess::ForwardedChannels);
    p.start(u"pkexec"_s, {u"/usr/lib/glos/glos-admin"_s, u"update"_s});
    p.waitForFinished(-1);
    if (p.exitCode() == 126 || p.exitCode() == 127) return fail(u"Nothing was changed: the password was not given."_s);
    if (p.exitCode() != 0 && p.exitCode() != 10) return fail(u"The update did not finish. Your computer still works as before."_s, u"Check the internet connection and try again."_s);
    QFile f(log);
    int ours = 0, other = 0;
    if (f.open(QIODevice::ReadOnly) && f.seek(before))
        for (const auto &l : f.readAll().split('\n')) if (l.contains("[ALPM] upgraded ")) (l.contains(" glos-") || l.contains(" hypr") || l.contains(" quickshell") ? ours : other)++;
    bar(u"GlOS"_s, 1, "#5fc94a", ours ? u"%1 updated"_s.arg(ours) : u"newest"_s);
    bar(u"Your apps"_s, 1, "#5fc94a", other ? u"%1 updated"_s.arg(other) : u"newest"_s);
    say(p.exitCode() == 10 ? u"Done. Restart when it suits you, to use all of it."_s : u"Everything is up to date. No restart needed."_s, Good);
    return 0;
}
int install(const QStringList &names) {
    if (names.isEmpty()) return fail(u"Which app? For example: glos install vlc"_s);
    static const QRegularExpression fine(u"^[a-z0-9][a-z0-9@._+-]*$"_s);
    for (const auto &n : names) {
        if (!fine.match(n).hasMatch()) return fail(u"“%1” cannot be the name of an app."_s.arg(clean(n)), u"Names are small letters and numbers, like: glos install vlc"_s);
        int code = 0;
        run(u"pacman"_s, {u"-Si"_s, n}, &code);
        if (code == 0) continue;
        const QStringList near = run(u"pacman"_s, {u"-Ssq"_s, n}).split(u'\n', Qt::SkipEmptyParts);
        QStringList best = near;
        std::stable_sort(best.begin(), best.end(), [&](const QString &a, const QString &b) { return a.startsWith(n) != b.startsWith(n) ? a.startsWith(n) : a.size() < b.size(); });
        return fail(u"There is no app called “%1”."_s.arg(n), best.isEmpty() ? u"Check the spelling, or look in the App store."_s : u"Something like it: "_s + best.first(qMin(5, best.size())).join(u", "_s));
    }
    say(u"This also brings everything else up to date, so that it all fits together."_s, Dim);
    return hand(QStringList{u"sudo"_s, u"pacman"_s, u"-Syu"_s, u"--needed"_s} + names);
}
int space() {
    const QString home = QDir::homePath();
    const auto in = [&](const char *n) { return disk(home + u'/' + QString::fromLatin1(n)); };
    struct Part { QString name; double size; const char *colour; };
    QList<Part> parts{{u"Games"_s, in("Games") + in(".local/share/Steam"), "#c3a6ff"}, {u"Videos"_s, in("Videos"), "#ff9d6e"}, {u"Pictures"_s, in("Pictures"), "#7cd4ff"}, {u"Music"_s, in("Music"), "#8fe6e4"}, {u"Documents"_s, in("Documents"), "#9db9ff"}, {u"Downloads"_s, in("Downloads"), "#ffb7d5"}, {u"Trash"_s, in(".local/share/Trash"), "#b9c6d2"}};
    double yours = 0;
    for (const auto &p : parts) yours += p.size;
    parts << Part{u"Other files"_s, qMax(0.0, disk(home) - yours), "#d7c9a8"} << Part{u"Apps, GlOS"_s, disk(u"/usr"_s) + disk(u"/opt"_s) + disk(u"/var/lib"_s) + disk(u"/etc"_s) + disk(u"/boot"_s), "#a6e58a"} << Part{u"Left-overs"_s, disk(u"/var/cache"_s) + disk(u"/var/log"_s) + disk(home + u"/.cache"_s), "#ffd166"};
    parts.removeIf([](const Part &p) { return p.size < 1e6; });
    std::sort(parts.begin(), parts.end(), [](const Part &a, const Part &b) { return a.size > b.size; });
    for (const auto &p : std::as_const(parts)) bar(p.name, p.size / parts.first().size, p.colour, size(p.size));
    say(size(QStorageInfo::root().bytesAvailable()) + u" is still free."_s, Dim);
    return 0;
}
int help() {
    const QList<QPair<const char *, const char *>> all{{"ls", "Lists what is in this folder."}, {"cd", "Moves you into a folder. “cd ..” goes back up."}, {"cat", "Shows the text inside a file."}, {"mkdir", "Makes a new, empty folder here."}, {"cp", "Copies a file. “cp a b” makes b."}, {"mv", "Moves a file, or gives it another name."}, {"nano", "Changes a text file."}, {"clear", "Empties the window. Nothing is deleted."},
        {"glos info", "Shows what this computer is and how it is doing."}, {"glos update", "Gets the newest version of GlOS and your apps."}, {"glos install", "Adds an app. Type its name after this."}, {"glos space", "Shows what fills your disk."}};
    for (const auto &[k, v] : all) std::printf("%s%-14s%s%s\n", isatty(1) ? Key : "", k, isatty(1) ? Off : "", v);
    say(u"While you type, the bar below tells what a command does."_s, Dim);
    return 0;
}

QPair<int, int> cells(const QFileInfoList &all) { // how wide one name gets, and how many stand next to each other
    const int across = columns();
    int widest = 8;
    for (const auto &i : all) widest = qMax(widest, width(clean(i.fileName())));
    const int cell = qMin(qMax(18, widest + (pictures ? 3 : 0) + 2), across);
    return {cell, qMax(1, across / cell)};
}
QFileInfoList within(const QDir &d) { return d.entryInfoList(QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot, QDir::NoSort); }
int fits(int rows) { // does the list of this folder fit in so many rows?
    const auto all = within(QDir(u"."_s));
    return !all.isEmpty() && (all.size() - 1) / cells(all).second < rows ? 0 : 1;
}
int list(const QStringList &paths) {
    int wrong = 0;
    QStringList files, folders;
    for (const auto &p : paths.isEmpty() ? QStringList{u"."_s} : paths) {
        const QFileInfo i(p);
        if (!i.exists() && !i.isSymLink()) wrong = fail(u"There is no file or folder called “%1” here."_s.arg(clean(p)), u"Type ls to see what is here."_s);
        else (i.isDir() ? folders : files) << p;
    }
    const auto show = [](QFileInfoList all) {
        QCollator words;
        words.setNumericMode(true); words.setCaseSensitivity(Qt::CaseInsensitive);
        std::sort(all.begin(), all.end(), [&](const QFileInfo &a, const QFileInfo &b) { return a.isDir() != b.isDir() ? a.isDir() : words.compare(a.fileName(), b.fileName()) < 0; });
        const int lead = pictures ? 3 : 0;
        const auto [cell, per] = cells(all);
        for (int n = 0; n < all.size(); ++n) {
            const auto &i = all[n];
            QString name = clean(i.fileName());
            while (width(name) > cell - lead - 1) name = name.left(name.size() - 2) + u'…';
            if (pictures) std::printf("\x1b]7770;picture;%s;3;1\x07", qPrintable(Kinds::of(i.absoluteFilePath(), i.isDir()).second));
            const bool last = n % per == per - 1 || n == all.size() - 1;
            std::printf("%s%s%s%s", i.isDir() ? Key : i.isExecutable() && i.isFile() ? Good : "", qPrintable(name), Off, last ? "\n" : qPrintable(QString(cell - lead - width(name), u' ')));
        }
    };
    QFileInfoList some;
    for (const auto &f : std::as_const(files)) some << QFileInfo(f);
    if (!some.isEmpty()) show(some);
    for (const auto &f : std::as_const(folders)) {
        if (folders.size() > 1 || !files.isEmpty()) std::printf("\n%s%s%s\n", Key, qPrintable(clean(f)), Off);
        const QDir d(f);
        if (!d.isReadable()) { wrong = fail(u"You are not allowed to look in “%1”."_s.arg(clean(f))); continue; }
        const auto all = within(d);
        if (all.isEmpty()) say(u"This folder is empty."_s, Dim);
        else show(all);
    }
    return wrong;
}
int folder(QStringList args) {
    args.removeAll(u"--"_s);
    if (args.size() > 1) return fail(u"That is more than one folder."_s, u"A name with spaces needs quotes, like: cd \"%1\""_s.arg(clean(args.join(u' '))));
    const QString p = args.value(0);
    if (p == u"-") return fail(u"There is no folder to go back to yet."_s);
    if (p.isEmpty()) return fail(u"Your home folder could not be opened."_s);
    const QFileInfo i(p);
    if (!i.exists()) return fail(u"There is no folder called “%1” here."_s.arg(clean(p)), u"Type ls to see what is here."_s);
    if (!i.isDir()) return fail(u"“%1” is a file, not a folder."_s.arg(clean(p)), u"To read it, type: cat %1"_s.arg(clean(p)));
    return fail(u"You are not allowed to open “%1”."_s.arg(clean(p)));
}
int apart(const QString &a, const QString &b) { // how many letters are different, where two that changed places count once
    QList<QList<int>> d(a.size() + 1, QList<int>(b.size() + 1));
    for (int i = 0; i <= a.size(); ++i) for (int j = 0; j <= b.size(); ++j) {
        if (!i || !j) { d[i][j] = i + j; continue; }
        d[i][j] = qMin(qMin(d[i - 1][j], d[i][j - 1]) + 1, d[i - 1][j - 1] + (a[i - 1] != b[j - 1]));
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) d[i][j] = qMin(d[i][j], d[i - 2][j - 2] + 1);
    }
    return d[a.size()][b.size()];
}
int unknown(const QString &word) {
    const QString w = clean(word);
    say(u"GlOS doesn’t know the command “%1”."_s.arg(w), Bad);
    static const QStringList common{u"ls"_s, u"cd"_s, u"cat"_s, u"cp"_s, u"mv"_s, u"rm"_s, u"mkdir"_s, u"touch"_s, u"nano"_s, u"clear"_s, u"help"_s, u"exit"_s, u"glos"_s, u"python"_s, u"sudo"_s, u"pacman"_s, u"grep"_s, u"find"_s, u"echo"_s, u"date"_s, u"pwd"_s, u"history"_s, u"top"_s, u"kill"_s, u"which"_s, u"curl"_s, u"git"_s, u"head"_s, u"tail"_s, u"less"_s, u"sort"_s, u"chmod"_s, u"reboot"_s, u"whoami"_s, u"tar"_s, u"unzip"_s};
    QString near;
    int best = word.size() < 5 ? 2 : 3;
    for (const auto &k : common) if (const int d = apart(word.toLower(), k); d < best && d < k.size()) { best = d; near = k; }
    if (best == 1) { say(u"Did you mean “%1”?"_s.arg(near), Dim); return 127; }
    // Something with this name that is not here yet?
    static const QHash<QString, QString> from{{u"vim"_s, u"vim"_s}, {u"vi"_s, u"vim"_s}, {u"nvim"_s, u"neovim"_s}, {u"node"_s, u"nodejs"_s}, {u"npm"_s, u"npm"_s}, {u"gcc"_s, u"gcc"_s}, {u"g++"_s, u"gcc"_s}, {u"java"_s, u"jre-openjdk"_s}, {u"javac"_s, u"jdk-openjdk"_s}, {u"python"_s, u"python"_s}, {u"pip"_s, u"python-pip"_s}, {u"ssh"_s, u"openssh"_s}, {u"scp"_s, u"openssh"_s}, {u"ping"_s, u"iputils"_s}, {u"ifconfig"_s, u"net-tools"_s}, {u"man"_s, u"man-db"_s}, {u"code"_s, u"code"_s}, {u"cargo"_s, u"rust"_s}, {u"rustc"_s, u"rust"_s}, {u"convert"_s, u"imagemagick"_s}, {u"magick"_s, u"imagemagick"_s}, {u"docker"_s, u"docker"_s}, {u"7z"_s, u"7zip"_s}, {u"dig"_s, u"bind"_s}};
    static const QRegularExpression fine(u"^[a-z0-9][a-z0-9@._+-]*$"_s);
    int code = 1;
    const QString get = from.value(word, word);
    if (fine.match(get).hasMatch()) run(u"pacman"_s, {u"-Si"_s, get}, &code);
    if (code == 0) { say(u"It can be added. Type: glos install %1"_s.arg(get), Dim); return 127; }
    say(near.isEmpty() ? u"Type help to see where to start."_s : u"Did you mean “%1”?"_s.arg(near), Dim);
    return 127;
}
int soon() { // for the desktop: what the calendar holds for the next day
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/glos/calendar.ics"_s);
    QList<Days::Event> all;
    if (f.open(QIODevice::ReadOnly)) Days::parse(f.readAll(), all);
    const QByteArray id = QTimeZone::systemTimeZoneId();
    const QTimeZone here(id.isEmpty() ? QByteArray("UTC") : id);
    const QDate today = QDateTime::currentDateTime().toTimeZone(here).date();
    QJsonArray out;
    for (const auto &t : Days::between(all, today, today.addDays(1), here)) {
        if (t.first < today) continue;
        const int at = qMax(0, t.at);
        out << QJsonObject{{u"key"_s, all[t.event].id + t.own.toString(Qt::ISODate) + QString::number(at)}, {u"name"_s, all[t.event].name}, {u"all"_s, t.at < 0}, {u"day"_s, t.first.toString(Qt::ISODate)}, {u"hour"_s, QTime(at / 60, at % 60).toString(u"HH:mm"_s)}, {u"start"_s, QDateTime(t.first, QTime(at / 60, at % 60), here).toSecsSinceEpoch()}};
    }
    QTextStream(stdout) << QJsonDocument(out).toJson(QJsonDocument::Compact) << Qt::endl;
    return 0;
}
}

int main(int argc, char **argv) {
    setlocale(LC_ALL, "");
    QCoreApplication app(argc, argv);
    pictures = qgetenv("TERM_PROGRAM") == "GlOS" && isatty(1);
    QStringList a = app.arguments().mid(1);
    const QString what = a.isEmpty() ? u"info"_s : a.takeFirst();
    if (what == u"info") return info();
    if (what == u"update") return update();
    if (what == u"install") return install(a);
    if (what == u"space") return space();
    if (what == u"help" || what == u"--help") return help();
    if (what == u"-ls") return list(a);
    if (what == u"-fits") return fits(a.value(0).toInt());
    if (what == u"-cd") return folder(a);
    if (what == u"-soon") return soon();
    if (what == u"-unknown") return unknown(a.value(0));
    return fail(u"“glos %1” is not something the helper can do."_s.arg(clean(what)), u"Try: glos info, glos update, glos install, glos space"_s);
}
