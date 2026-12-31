#include "vt.h"
#include <QElapsedTimer>
#include <QTest>

class Terminal : public QObject {
    Q_OBJECT
    static QString all(const Vt &v) { QStringList l; for (int i = 0; i < v.lines().size(); ++i) l << v.text(i); while (!l.isEmpty() && l.last().isEmpty()) l.removeLast(); return l.join('|'); }
private slots:
    void words() {
        Vt v(10, 3);
        v.write("one\r\ntwo\r\nthree\r\nfour");
        QCOMPARE(all(v), "one|two|three|four"); QCOMPARE(v.base(), 1); QCOMPARE(v.row(), 2); QCOMPARE(v.col(), 4);
        v.write("\r\x1b[Khey\bE\x1b[1;1HX");
        QCOMPARE(all(v), "one|Xwo|three|heE");
    }
    void wrapAndBack() {
        Vt v(5, 4);
        v.write("abcdefgh\r\nx");
        QCOMPARE(all(v), "abcde|fgh|x");
        v.resize(8, 4); QCOMPARE(all(v), "abcdefgh|x"); QCOMPARE(v.row(), 1); QCOMPARE(v.col(), 1);
        v.resize(3, 4); QCOMPARE(all(v), "abc|def|gh|x"); QCOMPARE(v.row(), 3);
        v.write("yz!"); QCOMPARE(all(v), "abc|def|gh|xyz|!");
        v.resize(20, 10); QCOMPARE(all(v), "abcdefgh|xyz!"); QCOMPARE(v.col(), 4);
        for (int w = 2; w < 30; ++w) for (int h = 1; h < 12; h += 3) { v.resize(w, h); QVERIFY(v.row() >= 0 && v.row() < h); QCOMPARE(v.lines().size() - v.base(), h); }
        v.resize(20, 3); QVERIFY(all(v).endsWith("abcdefgh|xyz!"));
    }
    void wideAndMarks() {
        Vt v(5, 2);
        v.write("a\xe4\xb8\xad" "e\xcc\x81z"); // a wide letter, then an e with an accent of its own
        QCOMPARE(v.text(0), QString::fromUtf8("a\xe4\xb8\xad" "e\xcc\x81z")); QCOMPARE(v.col(), 4); // 5 filled
        v.write("\x1b[1;3HX"); QCOMPARE(v.text(0), QString::fromUtf8("a Xe\xcc\x81z"));
        Vt w(3, 2); w.write("ab\xe4\xb8\xad"); QCOMPARE(w.text(0), "ab"); QCOMPARE(w.text(1), QString::fromUtf8("\xe4\xb8\xad"));
        Vt bad(10, 2); bad.write("a\xff\xc3(b"); QCOMPARE(bad.text(0), QString::fromUtf8("a\xef\xbf\xbd\xef\xbf\xbd(b"));
        Vt cut(10, 2); cut.write("\xe4"); cut.write("\xb8"); cut.write("\xad"); QCOMPARE(cut.text(0), QString::fromUtf8("\xe4\xb8\xad"));
    }
    void colours() {
        Vt v(20, 2);
        v.write("\x1b[1;31ma\x1b[0;38;5;200mb\x1b[38;2;1;2;3mc\x1b[48:2::4:5:6md\x1b[me\x1b[97;4:3mf");
        const auto &c = v.lines()[0].cells;
        QCOMPARE(c[0].fg, 0x1000001u); QCOMPARE(c[0].attr, Cell::Bold); QCOMPARE(c[1].fg, 0x10000C8u); QCOMPARE(c[2].fg, 0x2010203u); QCOMPARE(c[3].bg, 0x2040506u); QCOMPARE(c[4], (Cell{'e', 0, 0, 0})); QCOMPARE(c[5].fg, 0x100000Fu); QCOMPARE(c[5].attr, Cell::Under);
    }
    void regions() {
        Vt v(5, 5);
        v.write("1\r\n2\r\n3\r\n4\r\n5\x1b[2;4r\x1b[4;1H\n");
        QCOMPARE(all(v), "1|3|4||5");
        v.write("\x1b[2;1H\x1bM"); QCOMPARE(all(v), "1||3|4|5");
        v.write("\x1b[3;1H\x1b[M"); QCOMPARE(all(v), "1||4||5"); v.write("\x1b[2L"); QCOMPARE(all(v), "1||||5");
        v.write("\x1b[r\x1b[1;1Habcde\x1b[1;2H\x1b[2P\x1b[@"); QCOMPARE(v.text(0), "a de");
    }
    void fullScreen() {
        Vt v(10, 3);
        v.write("before\x1b[?1049h\x1b[2J\x1b[Hinside"); QVERIFY(v.alt()); QCOMPARE(all(v), "inside");
        v.write("\r\n\n\n\n\n"); QCOMPARE(v.lines().size(), 3);
        v.resize(12, 5); v.write("\x1b[?1049l"); QCOMPARE(all(v), "before"); QCOMPARE(v.col(), 6); QCOMPARE(v.row(), 0);
    }
    void clearing() {
        Vt v(10, 3);
        v.write("a\r\nb\x1b[H\x1b[2J"); QCOMPARE(v.text(0), "a"); QCOMPARE(v.text(v.base()), ""); QCOMPARE(v.lines().size(), 5);
        v.write("\x1b[3J"); QCOMPARE(v.lines().size(), 3); QCOMPARE(all(v), "");
    }
    void takeBack() { // a line that is written, then taken back, at the bottom of the screen too
        Vt v(20, 3);
        v.write("a\r\nb\r\nLooking\r\n\x1b[1A\x1b[2Kbar\r\n"); QCOMPARE(all(v), "a|b|bar");
    }
    void asking() {
        Vt v(20, 4);
        int ended = -1; v.done = [&](int e) { ended = e; };
        v.write("\x1b]133;A\x07home> \x1b]133;B\x07"); QCOMPARE(v.state, Vt::Asking); QCOMPARE(v.typed(), ""); QVERIFY(v.lines()[0].prompt);
        v.write("ls -l"); QCOMPARE(v.typed(), "ls -l"); QVERIFY(v.typedAtEnd()); v.write("\b"); QVERIFY(!v.typedAtEnd());
        v.resize(8, 4); QCOMPARE(v.typed(), "ls -l"); v.resize(30, 4); QCOMPARE(v.typed(), "ls -l");
        v.write("\r\n\x1b]133;C\x07"); QCOMPARE(v.state, Vt::Running); QCOMPARE(v.typed(), ""); v.write("\x1b]133;D;2\x07"); QCOMPARE(ended, 2);
        v.write("\x1b]7;file://box/home/a%20b\x1b\\"); QCOMPARE(v.folder, "/home/a b");
    }
    void questions() {
        Vt v(10, 3); QByteArray said; v.reply = [&](const QByteArray &b) { said += b; };
        v.write("ab\x1b[6n"); QCOMPARE(said, "\x1b[1;3R"); said.clear(); v.write("\x1b[c"); QCOMPARE(said, "\x1b[?62;22c");
    }
    void pictures() {
        Vt v(20, 3);
        v.write("\x1b]7770;picture;file-text;3;1\x07" "note"); QCOMPARE(v.lines()[0].extras.size(), 1); QCOMPARE(v.text(0), "   note");
        v.write("\r\n\x1b]7770;picture;../../etc/passwd;3;1\x07"); QVERIFY(v.lines()[1].extras.isEmpty()); // only names, never places
        v.write("\r\n\x1b]7770;bar;#ff00aa;10;0.5\x07"); QCOMPARE(v.lines()[2].extras[0].share, 0.5);
        v.write("\r\x1b[2K"); QVERIFY(v.lines()[2].extras.isEmpty());
    }
    void rubbish() { // anything at all may arrive, and it must not fall over
        srand(7);
        for (int round = 0; round < 60; ++round) {
            Vt v(1 + rand() % 60, 1 + rand() % 20);
            QByteArray b;
            const QByteArray some[] = {"\x1b[", "\x1b]", ";", "?", "1049h", "1049l", "H", "J", "2J", "r", "L", "M", "P", "@", "S", "T", "X", "\x1b""7", "\x1b""8", "\xe4\xb8\xad", "\xcc\x81", "\n", "99999", "5", "\x1bM", "\x1b]133;A\x07", "\x1b]133;B\x07", "b", "4h", "\t", "\b", "\x1b]7770;picture;x;60;12\x07", "word"};
            for (int i = 0; i < 4000; ++i) { if (rand() % 6 == 0) b += char(rand()); else b += some[rand() % std::size(some)]; if (i % 400 == 0) { v.write(b); b.clear(); v.resize(1 + rand() % 80, 1 + rand() % 30); (void)v.typed(); } }
            v.write(b);
            QVERIFY(v.row() < v.rows() && v.col() < v.cols());
            for (const auto &l : v.lines()) QCOMPARE(l.cells.size(), v.cols());
        }
    }
    void quick() {
        Vt v(100, 40); QByteArray b; for (int i = 0; i < 100000; ++i) b += "\x1b[32mline " + QByteArray::number(i) + "\x1b[0m of many\r\n";
        QElapsedTimer t; t.start(); v.write(b); qInfo("%lld MB/s", b.size() / 1000 / qMax<qint64>(1, t.elapsed()));
        QVERIFY(v.lines().size() <= 10040);
    }
};
QTEST_GUILESS_MAIN(Terminal)
#include "test-terminal.moc"
