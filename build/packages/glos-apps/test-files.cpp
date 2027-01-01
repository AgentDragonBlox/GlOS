// Tries to lose a file in every way that came to mind. Runs with each build of the package.
// GLOS_OTHER_DISK can name a folder on another disk; without it /dev/shm serves as one.
#include "mover.h"
#include "pack.h"
#include <QGuiApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <sys/stat.h>
#include <unistd.h>

class Files : public QObject {
    Q_OBJECT
    std::unique_ptr<QTemporaryDir> dir;
    QString a, b;
    static void write(const QString &p, const QByteArray &d) { QFile f(p); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(d); }
    static QByteArray read(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("<none>"); }
    static QStringList list(const QString &p) { return QDir(p).entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDir::Name); }
    // Long, because the drive of a VMware machine sometimes answers only after half a minute ("completion polled" in dmesg).
    static QString go(Mover &m, std::function<void()> what, QStringList *made = nullptr) {
        QSignalSpy spy(&m, &Mover::finished);
        what();
        if (spy.isEmpty() && !spy.wait(100000)) return QStringLiteral("no answer");
        if (made) *made = spy.first().at(0).toStringList();
        return spy.first().at(1).toString();
    }
private slots:
    void init() {
        dir = std::make_unique<QTemporaryDir>(QDir::homePath() + QStringLiteral("/.glos-test-XXXXXX"));
        a = dir->path() + QStringLiteral("/a"); b = dir->path() + QStringLiteral("/b");
        QDir().mkpath(a); QDir().mkpath(b);
        qputenv("XDG_DATA_HOME", (dir->path() + QStringLiteral("/data")).toUtf8());
        QDir().mkpath(dir->path() + QStringLiteral("/data"));
    }
    void copyKeepsEverything() {
        Mover m;
        const QByteArray big(9000000, 'x');
        QDir().mkpath(a + "/trip/deep/er");
        write(a + "/trip/deep/er/big.bin", big);
        write(a + "/trip/empty", "");
        write(a + "/trip/na\nme \"é\" %20.txt", "odd");
        write(a + "/trip/run.sh", "#!/bin/sh"); QFile::setPermissions(a + "/trip/run.sh", QFile::Permissions(0x7700));
        QCOMPARE(symlink("nowhere", (a + "/trip/dead").toUtf8().constData()), 0);
        QFile t(a + "/trip/empty"); QVERIFY(t.open(QIODevice::ReadWrite)); t.setFileTime(QDateTime::fromSecsSinceEpoch(1000000000), QFileDevice::FileModificationTime); t.close();
        QCOMPARE(go(m, [&] { m.copy({a + "/trip"}, b); }), QString());
        QCOMPARE(read(b + "/trip/deep/er/big.bin"), big);
        QCOMPARE(read(b + "/trip/na\nme \"é\" %20.txt"), QByteArray("odd"));
        QCOMPARE(QFileInfo(b + "/trip/dead").symLinkTarget().section('/', -1), QStringLiteral("nowhere"));
        QVERIFY(QFileInfo(b + "/trip/run.sh").isExecutable());
        QCOMPARE(QFileInfo(b + "/trip/empty").lastModified().toSecsSinceEpoch(), 1000000000);
        QCOMPARE(list(a + "/trip"), list(b + "/trip"));
        QCOMPARE(list(b), QStringList{"trip"}); // no half-finished leftovers
        QCOMPARE(go(m, [&] { m.undo(); }), QString());
        QVERIFY(list(b).isEmpty());
        QVERIFY(QFileInfo::exists(a + "/trip/run.sh"));
    }
    void takenNames() {
        Mover m;
        write(a + "/n.txt", "new"); write(b + "/n.txt", "old");
        QCOMPARE(m.clashes({a + "/n.txt"}, b), QStringList{"n.txt"});
        QCOMPARE(go(m, [&] { m.copy({a + "/n.txt"}, b, "both"); }), QString());
        QCOMPARE(read(b + "/n.txt"), QByteArray("old")); QCOMPARE(read(b + "/n 2.txt"), QByteArray("new"));
        QCOMPARE(go(m, [&] { m.copy({a + "/n.txt"}, b, "skip"); }), QString());
        QCOMPARE(list(b).size(), 2);
        QCOMPARE(go(m, [&] { m.copy({a + "/n.txt"}, b, "replace"); }), QString());
        QCOMPARE(read(b + "/n.txt"), QByteArray("new")); QCOMPARE(list(b).size(), 2);
        QCOMPARE(go(m, [&] { m.undo(); }), QString()); // the replaced one comes back
        QCOMPARE(read(b + "/n.txt"), QByteArray("old"));
        QCOMPARE(go(m, [&] { m.copy({b + "/n.txt"}, b); }), QString()); // a second one in the same folder
        QCOMPARE(read(b + "/n 3.txt"), QByteArray("old"));
    }
    void replaceByMoveAndBack() {
        Mover m;
        write(a + "/n", "new"); write(b + "/n", "old");
        QCOMPARE(go(m, [&] { m.move({a + "/n"}, b, "replace"); }), QString());
        QCOMPARE(read(b + "/n"), QByteArray("new")); QVERIFY(!QFile::exists(a + "/n"));
        QCOMPARE(go(m, [&] { m.undo(); }), QString());
        QCOMPARE(read(b + "/n"), QByteArray("old")); QCOMPARE(read(a + "/n"), QByteArray("new"));
    }
    void intoItself() {
        Mover m;
        QDir().mkpath(a + "/f/g"); write(a + "/f/keep", "k");
        QVERIFY(!go(m, [&] { m.move({a + "/f"}, a + "/f/g"); }).isEmpty());
        QVERIFY(!go(m, [&] { m.copy({a + "/f"}, a + "/f"); }).isEmpty());
        QCOMPARE(symlink((a + "/f/g").toUtf8().constData(), (b + "/way").toUtf8().constData()), 0);
        QVERIFY(!go(m, [&] { m.move({a + "/f"}, b + "/way"); }).isEmpty()); // by a detour
        QCOMPARE(read(a + "/f/keep"), QByteArray("k")); QCOMPARE(list(a + "/f"), (QStringList{"g", "keep"}));
        // A thing may not replace the folder that holds it.
        QDir().mkpath(a + "/x/x"); write(a + "/x/x/deep", "d"); write(a + "/x/other", "o");
        QVERIFY(!go(m, [&] { m.move({a + "/x/x"}, a, "replace"); }).isEmpty());
        QCOMPARE(read(a + "/x/x/deep"), QByteArray("d")); QCOMPARE(read(a + "/x/other"), QByteArray("o"));
    }
    void moveSameFolder() {
        Mover m;
        write(a + "/n", "1");
        QCOMPARE(go(m, [&] { m.move({a + "/n"}, a, "replace"); }), QString());
        QCOMPARE(read(a + "/n"), QByteArray("1")); QCOMPARE(list(a).size(), 1);
    }
    void trashAndBack() {
        Mover m;
        QDir().mkpath(a + "/f"); write(a + "/f/one", "1"); write(a + "/two", "2");
        QCOMPARE(go(m, [&] { m.trash({a + "/f", a + "/two"}); }), QString());
        QVERIFY(list(a).isEmpty());
        const QString bin = Safe::trashFolders().first();
        QCOMPARE(list(bin).size(), 2);
        QCOMPARE(Safe::trashedFrom(bin + "/two"), a + "/two");
        write(a + "/two", "newer"); // someone made one with the same name since
        QCOMPARE(go(m, [&] { m.undo(); }), QString());
        QCOMPARE(read(a + "/f/one"), QByteArray("1")); QCOMPARE(read(a + "/two"), QByteArray("newer")); QCOMPARE(read(a + "/two 2"), QByteArray("2"));
        QVERIFY(list(bin).isEmpty()); QVERIFY(list(bin.section('/', 0, -2) + "/info").isEmpty());
        QCOMPARE(go(m, [&] { m.trash({a + "/f"}); }), QString());
        QDir().rmdir(a);
        QCOMPARE(go(m, [&] { m.putBack({bin + "/f"}); }), QString());
        QCOMPARE(read(a + "/f/one"), QByteArray("1"));
    }
    void emptyTrashLeavesLinksAlone() {
        Mover m;
        write(b + "/precious", "p");
        QDir().mkpath(a + "/f"); QCOMPARE(symlink(b.toUtf8().constData(), (a + "/f/link").toUtf8().constData()), 0);
        QCOMPARE(go(m, [&] { m.trash({a + "/f"}); }), QString());
        QCOMPARE(go(m, [&] { m.emptyTrash(); }), QString());
        QVERIFY(list(Safe::trashFolders().first()).isEmpty());
        QCOMPARE(read(b + "/precious"), QByteArray("p"));
        QVERIFY(m.undoName().isEmpty()); // nothing left to fetch back
    }
    void rename() {
        Mover m;
        write(a + "/x", "x"); write(a + "/y", "y");
        QVERIFY(!go(m, [&] { m.rename(a + "/x", "y"); }).isEmpty());
        QCOMPARE(read(a + "/y"), QByteArray("y")); QCOMPARE(read(a + "/x"), QByteArray("x"));
        QVERIFY(!go(m, [&] { m.rename(a + "/x", "../b/x"); }).isEmpty());
        QVERIFY(!go(m, [&] { m.rename(a + "/x", ".."); }).isEmpty());
        QCOMPARE(go(m, [&] { m.rename(a + "/x", "X"); }), QString());
        QCOMPARE(go(m, [&] { m.undo(); }), QString());
        QCOMPARE(list(a), (QStringList{"x", "y"}));
    }
    void notAllowed() {
        if (getuid() == 0) QSKIP("the owner of the computer may do everything");
        Mover m;
        QDir().mkpath(a + "/f"); write(a + "/f/1", "1"); write(a + "/f/2", "2"); chmod((a + "/f/2").toUtf8().constData(), 0);
        QVERIFY(!go(m, [&] { m.copy({a + "/f"}, b); }).isEmpty());
        QVERIFY(list(b).isEmpty()); // no half folder
        chmod((a + "/f/2").toUtf8().constData(), 0600);
        chmod(b.toUtf8().constData(), 0500);
        QVERIFY(!go(m, [&] { m.move({a + "/f"}, b); }).isEmpty());
        QCOMPARE(list(a + "/f").size(), 2);
        chmod(b.toUtf8().constData(), 0700);
        QVERIFY(!go(m, [&] { m.copy({QStringLiteral("/etc/shadow")}, b); }).isEmpty());
        QVERIFY(list(b).isEmpty());
        QVERIFY(!go(m, [&] { m.trash({QStringLiteral("/etc/hostname")}); }).isEmpty());
        QVERIFY(QFile::exists("/etc/hostname"));
    }
    void otherDisk() {
        QString root = qEnvironmentVariable("GLOS_OTHER_DISK", QStringLiteral("/dev/shm"));
        QTemporaryDir other(root + QStringLiteral("/glos-test-XXXXXX"));
        Mover m;
        if (!other.isValid() || m.sameDisk(a, other.path())) QSKIP("no other disk here");
        QDir().mkpath(a + "/f/g"); write(a + "/f/g/1", QByteArray(3000000, '1')); write(a + "/f/2", "2");
        QCOMPARE(go(m, [&] { m.move({a + "/f"}, other.path()); }), QString());
        QVERIFY(list(a).isEmpty()); QCOMPARE(read(other.path() + "/f/g/1").size(), 3000000); QCOMPARE(list(other.path()), QStringList{"f"});
        QCOMPARE(go(m, [&] { m.undo(); }), QString());
        QCOMPARE(read(a + "/f/g/1").size(), 3000000); QVERIFY(list(other.path()).isEmpty());
        // The original has a file nobody may read: it must stay whole.
        if (getuid() != 0) {
            chmod((a + "/f/2").toUtf8().constData(), 0);
            QVERIFY(!go(m, [&] { m.move({a + "/f"}, other.path()); }).isEmpty());
            QCOMPARE(list(a + "/f"), (QStringList{"2", "g"})); QVERIFY(list(other.path()).isEmpty());
        }
    }
    void noRoom() {
        const QString small = qEnvironmentVariable("GLOS_SMALL_DISK");
        if (small.isEmpty()) QSKIP("GLOS_SMALL_DISK is not set");
        Mover m;
        write(a + "/big", QByteArray(30000000, 'b')); write(a + "/ok", "ok");
        const QString said = go(m, [&] { m.move({a + "/big"}, small); });
        QVERIFY2(said.contains("room"), qPrintable(said));
        QCOMPARE(read(a + "/big").size(), 30000000); QVERIFY(!list(small).contains("big"));
        // Full halfway, without the check up front.
        Safe::Watch w;
        QVERIFY(!Safe::copyWhole(a + "/big", small + "/big", w).isEmpty());
        QCOMPARE(list(small), QStringList());
    }
    void stopHalfway() {
        Safe::Watch w;
        QDir().mkpath(a + "/f");
        for (int i = 0; i < 20; ++i) write(a + QStringLiteral("/f/%1").arg(i), QByteArray(200000, 's'));
        w.tell = [&](qint64 done, qint64) { if (done > 1000000) w.stop = true; };
        QCOMPARE(Safe::copyWhole(a + "/f", b + "/f", w), QStringLiteral("Stopped."));
        QVERIFY(list(b).isEmpty()); QCOMPARE(list(a + "/f").size(), 20);
    }
    void packAndUnpack() {
        Mover m;
        QDir().mkpath(a + "/f"); write(a + "/f/1", "one"); write(a + "/-dash", "d"); write(a + "/@at", "at");
        QStringList made;
        QCOMPARE(go(m, [&] { m.pack({a + "/f", a + "/-dash", a + "/@at"}); }, &made), QString());
        QCOMPARE(made, QStringList{a + "/a.zip"});
        QCOMPARE(go(m, [&] { m.unpack(a + "/a.zip"); }, &made), QString());
        QCOMPARE(made, QStringList{a + "/a"});
        QCOMPARE(read(a + "/a/f/1"), QByteArray("one")); QCOMPARE(read(a + "/a/-dash"), QByteArray("d")); QCOMPARE(read(a + "/a/@at"), QByteArray("at"));
        write(a + "/bad.zip", "not a zip");
        QVERIFY(!go(m, [&] { m.unpack(a + "/bad.zip"); }).isEmpty());
        QDir().mkpath(a + "/g/in [1]"); write(a + "/g/in [1]/x*y", "star"); write(a + "/g/other", "no");
        QCOMPARE(go(m, [&] { m.pack({a + "/g"}); }, &made), QString()); QCOMPARE(made, QStringList{a + "/g.zip"});
        QCOMPARE(go(m, [&] { m.unpack(a + "/g.zip", {"g/in [1]"}); }, &made), QString()); // only what was chosen
        QCOMPARE(made, QStringList{a + "/in [1]"}); QCOMPARE(read(a + "/in [1]/x*y"), QByteArray("star")); QVERIFY(!QFile::exists(a + "/other"));
        for (const auto &n : list(a)) QVERIFY2(!Safe::unfinished(n), qPrintable(n));
    }
    void insideAPack() {
        const auto all = Pack::parse("drwxr-xr-x  0 1000   1000        0 Jan  1 07:30 ./a b/\n-rw-r--r--  0 some one 1234 Dec 31  2024 ./a b/c d.txt\nlrwxrwxrwx  0 0 0 0 Jan  1 07:30 l -> a b\nnonsense\n");
        QCOMPARE(all.size(), 3); QVERIFY(all[0].folder); QCOMPARE(all[1].name, QString("./a b/c d.txt")); QCOMPARE(all[1].size, 1234); QCOMPARE(all[2].name, QString("l"));
        QCOMPARE(Pack::lonely("/x/letter.txt.gz"), QString("gzip")); QVERIFY(Pack::lonely("/x/all.tar.gz").isEmpty());
        QCOMPARE(Pack::pattern("a[1]*"), QString("a\\[1\\]\\*"));
    }
    void names() {
        write(a + "/n 9.tar.gz", ""); QCOMPARE(Safe::freeName(a + "/n 9.tar.gz"), a + "/n 10.tar.gz");
        write(a + "/.dot", ""); QCOMPARE(Safe::freeName(a + "/.dot"), a + "/.dot 2");
        QDir().mkpath(a + "/v1.2"); QCOMPARE(Safe::freeName(a + "/v1.2"), a + "/v1.2 2");
        QCOMPARE(Mover::paths({QUrl::fromLocalFile(a + "/é #%.txt")}), QStringList{a + "/é #%.txt"});
        QCOMPARE(Mover::paths({}, Mover::uris({a + "/é #%.txt", a + "/b c"})), (QStringList{a + "/é #%.txt", a + "/b c"}));
        QCOMPARE(Mover::paths({}, "cut\n" + Mover::uris({a + "/x"})), QStringList{a + "/x"});
        QVERIFY(Mover::uris({a + "/x y"}).contains("x%20y"));
    }
};
QTEST_MAIN(Files)
#include "test-files.moc"
