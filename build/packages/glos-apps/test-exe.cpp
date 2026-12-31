#include "exe.h"
#include <QDir>
#include <QTemporaryDir>
#include <QTemporaryFile>
#include <QTest>

using namespace Qt::StringLiterals;

class TestExe : public QObject {
    Q_OBJECT
private slots:
    void names_data() {
        QTest::addColumn<QString>("told");
        QTest::addColumn<QString>("name");
        QTest::addColumn<QString>("id");
        const auto row = [](const char *a, const char *b, const char *c) { QTest::newRow(a) << QString::fromUtf8(a) << QString::fromUtf8(b) << QString::fromUtf8(c); };
        row("7-Zip", "7-Zip", "7-zip");
        row("7-Zip 26.07 (x64 edition)", "7-Zip", "7-zip");
        row("7-Zip Package", "7-Zip", "7-zip");
        row("Notepad++", "Notepad++", "notepadpp");
        row("VLC media player 3.0.21 Setup", "VLC media player", "vlc-media-player");
        row("Foo Installer (64-bit)", "Foo", "foo");
        row("Setup", "", "");
        row("Discord - https://discord.com/", "Discord - https://discord.com/", "discord-https-discord-com");
        row("Grüße", "Grüße", "gru-e");
    }
    void names() {
        QFETCH(QString, told);
        QFETCH(QString, name);
        QFETCH(QString, id);
        QCOMPARE(Exe::tidy(told), name);
        if (!name.isEmpty()) QCOMPARE(Exe::idOf(name), id);
    }
    void otherLetters() { QVERIFY(Exe::idOf(u"原神"_s).startsWith(u"app-"_s)); QVERIFY(Exe::idOf(u"原神"_s) != Exe::idOf(u"微信"_s)); }
    void notOne() {
        QCOMPARE(Exe::parse("hello", u"/a/b.exe"_s).what, Exe::Nothing);
        QCOMPARE(Exe::parse({}, u"/a/b.exe"_s).what, Exe::Nothing);
        QCOMPARE(Exe::parse("MZ" + QByteArray(200, '\0'), u"/a/OLD.EXE"_s).what, Exe::TooOld);
        QCOMPARE(Exe::parse(QByteArray("\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1") + QByteArray(100, '\0'), u"/a/letter.doc"_s).what, Exe::Nothing);
        const Exe msi = Exe::parse(QByteArray("\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1") + QByteArray(100, '\0'), u"/a/node-v20.1.0-x64.msi"_s);
        QCOMPARE(msi.what, Exe::Setup);
        QCOMPARE(msi.name, u"node"_s);
    }
    void links() {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath(u"c/Program Files/Foo"_s);
        for (const QString &n : {u"c/Program Files/Foo/Foo.exe"_s, u"other.exe"_s}) { QFile f(dir.filePath(n)); QVERIFY(f.open(QIODevice::WriteOnly)); }
        QFile::link(dir.filePath(u"other.exe"_s), dir.filePath(u"c/out.exe"_s));
        const QString c = dir.filePath(u"c"_s);
        QVERIFY(Exe::inside(c, u"C:\\PROGRAM FILES\\foo\\FOO.EXE"_s).endsWith(u"/Foo/Foo.exe"_s));
        QCOMPARE(Exe::inside(c, u"C:\\..\\other.exe"_s), QString());
        QCOMPARE(Exe::inside(c, u"C:\\out.exe"_s), QString()); // a link that leads out
        QCOMPARE(Exe::inside(c, u"Z:\\etc\\passwd"_s), QString());
        // One with only the older kind of letters, and a picture in the newer.
        QByteArray l(0x4c, '\0');
        l[0] = 0x4c; l.replace(4, 4, QByteArray("\x01\x14\x02\0", 4)); l[0x14] = char(0x02 | 0x40 | 0x80);
        const QByteArray path("C:\\Foo\\foo.exe\0", 15);
        QByteArray info(0x1c, '\0'); info[0] = char(0x1c + path.size()); info[4] = 0x1c; info[8] = 1; info[16] = 0x1c;
        l += info + path + QByteArray("\x02\0a\0b\0", 6);
        QCOMPARE(Exe::link(l).first, u"C:\\Foo\\foo.exe"_s);
        QCOMPARE(Exe::link(l).second, u"ab"_s);
        for (qsizetype i = 0; i < l.size(); ++i) Exe::link(l.left(i));
    }
    // A file that lies about everything must not be able to do more than be refused.
    void broken() {
        QFile f(qEnvironmentVariable("TEST_EXE"));
        if (f.fileName().isEmpty() || !f.open(QIODevice::ReadOnly)) QSKIP("no program to break");
        const QByteArray whole = f.readAll();
        QVERIFY(Exe::parse(whole, f.fileName()).what != Exe::Nothing);
        quint32 seed = 7;
        const auto next = [&] { return seed = seed * 1664525 + 1013904223; };
        for (int i = 0; i < 3000; ++i) {
            QByteArray b = whole.left(i % 3 ? whole.size() : qsizetype(next() % whole.size()));
            for (int n = 0; n < 12 && !b.isEmpty(); ++n) b[qsizetype(next() % qMin<quint32>(quint32(b.size()), i % 2 ? 2000 : quint32(b.size())))] = char(next() >> 24);
            Exe::parse(b, f.fileName());
        }
        // Reading only the picture finds the same one, and is refused in the same way.
        QCOMPARE(Exe::face(f.fileName()), Exe::parse(whole, f.fileName()).icon);
        QTemporaryFile part;
        QVERIFY(part.open());
        for (int i = 0; i < 300; ++i) {
            QByteArray b = whole.left(4096 + qsizetype(next() % whole.size()));
            for (int n = 0; n < 12; ++n) b[qsizetype(next() % 2000)] = char(next() >> 24);
            part.resize(0); part.seek(0); part.write(b); part.flush();
            Exe::face(part.fileName());
        }
        QVERIFY(Exe::face(u"/etc/passwd"_s).isNull() && Exe::face(u"/usr"_s).isNull());
    }
};
QTEST_GUILESS_MAIN(TestExe)
#include "test-exe.moc"
