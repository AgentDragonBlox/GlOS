#include "sums.h"
#include <QJSEngine>
#include <QRandomGenerator>
#include <QTest>

using namespace Qt::StringLiterals;

class SumsTest : public QObject {
    Q_OBJECT
    Sums s;
    QString a(const QString &q) { const auto r = s.ask(q); return r[u"ok"_s].toBool() ? r[u"value"_s].toString() + (r.contains(u"unit"_s) ? u' ' + r[u"unit"_s].toString() : QString()) : u"! "_s + r[u"why"_s].toString(); }
private slots:
    void sums_data() {
        QTest::addColumn<QString>("q"); QTest::addColumn<QString>("r");
        const char *all[][2] = {
            {"12 × 8 + 4", "100"}, {"0.1+0.2", "0.3"}, {"1000000000.1-1000000000", "0.1"}, {"1/3*3", "1"}, {"2+3*4", "14"}, {"(2+3)*4", "20"}, {"-2^2", "−4"}, {"2^3^2", "512"}, {"2^-1", "0.5"}, {"(-2)^3", "−8"}, {"5--3", "8"}, {"10-", "10"}, {"2(3+4)", "14"}, {"2π", "6.2831853072"}, {"999999999*999999", "999,998,999,000,001"}, {"123456789012345+0", "123,456,789,012,345"},
            {"20% of 85", "17"}, {"15% off 60", "51"}, {"48 + 15%", "55.2"}, {"200 - 10%", "180"}, {"split 96 by 4", "24"}, {"96 split between 3", "32"}, {"20% tip on 50", "10"}, {"half of 9", "4.5"}, {"a third of 9", "3"}, {"twice 21", "42"}, {"square root of 81", "9"}, {"5 squared", "25"}, {"what's 5 plus 6?", "11"}, {"7 times 6", "42"}, {"100 divided by 8", "12.5"}, {"£1,200 / 12", "100"}, {"2 x 3", "6"}, {"1,5 + 1", "2.5"}, {"50%", "0.5"}, {"200 × 10%", "20"}, {"3 to the power of 4", "81"},
            {"sin(30)", "0.5"}, {"sin(180)", "0"}, {"cos(90)", "0"}, {"tan(45)", "1"}, {"tan(90)", "! That has no answer"}, {"ln(e)", "1"}, {"log(1000)", "3"}, {"√16", "4"}, {"√2^2", "2"}, {"√(2)×√(2)−2", "0"}, {"sin 30 + 1", "1.5"}, {"ln 0", "! That has no answer"}, {"√(0-4)", "! That has no answer"}, {"(-8)^(1/2)", "! That has no answer"},
            {"5 ÷ 0", "! You can’t divide by zero"}, {"0^-1", "! You can’t divide by zero"}, {"hello", "! That isn’t a sum yet"}, {"5 5", "! Something is missing"}, {")", "! Something is missing"}, {"5 )", "! Something is missing"}, {"9^9^9", "! That is too big to show"}, {"()", "! Something is missing"}, {"× 5", "! Something is missing"}, {"", "0"}, {"(", "0"},
            {"10^20", "1 × 10^20"}, {"1/10^9", "1 × 10^−9"}, {"-1/3", "−0.3333333333"}, {"0-0", "0"}, {"-0", "0"},
            {"12 km in miles", "7.456454 miles"}, {"5 kg in pounds", "11.02311 pounds"}, {"100 °F in °C", "37.77778 °C"}, {"-40 f in c", "−40 °C"}, {"3 hours in minutes", "180 minutes"}, {"60 minutes in hours", "1 hour"}, {"how many miles in 12 km?", "7.456454 miles"}, {"what is 1 mile in km", "1.609344 km"}, {"2+3 feet in inches", "60 inches"}, {"123456789 km in m", "123,456,789,000 m"}, {"100 km/h to mph", "62.13712 mph"}, {"5 kg in miles", "! Those don’t match"}, {"1 TB in GB", "1,000 GB"}, {"20 °C in °F", "68 °F"}, {"1 nautical mile in m", "1,852 m"}, {"0 c in f", "32 °F"}, {"0 km in m", "0 m"}, {"5/0 km in m", "! You can’t divide by zero"}};
        for (const auto &x : all) QTest::newRow(x[0]) << QString::fromUtf8(x[0]) << QString::fromUtf8(x[1]);
    }
    void sums() { QFETCH(QString, q); QFETCH(QString, r); QCOMPARE(a(q), r); QCOMPARE(a(Sums::tidy(q)), r); QCOMPARE(Sums::tidy(q).size(), q.size()); }
    void goesOn() { // 1 ÷ 3 =, then × 3
        s.keep(u"1/3"_s); QCOMPARE(a(u"0.3333333333 × 3"_s), u"1"_s); QCOMPARE(a(u"5 + 0.3333333333"_s), u"5.3333333333"_s);
        s.keep(u"0-1/3"_s); QCOMPARE(a(u"−0.3333333333 × 3"_s), u"−1"_s);
        s.keep(u"12 km in miles"_s); s.keep(u"hello"_s); QCOMPARE(a(u"0.3333333333 × 3"_s), u"0.9999999999"_s);
    }
    void heads() {
        QCOMPARE(s.ask(u"15% off 60"_s)[u"head"_s].toString(), u"60 − 15%"_s); QCOMPARE(s.ask(u"split 96 by 4"_s)[u"head"_s].toString(), u"96 ÷ 4"_s);
        QCOMPARE(s.ask(u"square root of 81 plus 2 squared"_s)[u"head"_s].toString(), u"√81 + 2²"_s); QCOMPARE(s.ask(u"60 minutes in hours"_s)[u"head"_s].toString(), u"1 minute is 0.01667 hours"_s);
        QCOMPARE(Sums::tidy(u"5 km/h in mph"_s), u"5 km/h in mph"_s); QCOMPARE(Sums::tidy(u"-5*3/2-1"_s), u"−5×3÷2−1"_s);
    }
    void sameAsAnother() { // a few thousand sums, also done by JavaScript
        QJSEngine js; auto *g = QRandomGenerator::global(); bool zero = false;
        std::function<QString(int)> make = [&](int deep) -> QString {
            if (deep == 0 || g->bounded(4) == 0) return QString::number(g->bounded(1, 2000) / (g->bounded(2) ? 1.0 : 8.0));
            const QString left = make(deep - 1), sign = QStringLiteral(" + - * / ").mid(1 + 2 * g->bounded(4), 1), right = make(deep - 1);
            if (sign == u"/" && std::abs(js.evaluate(right).toNumber()) < 1e-9) zero = true; // JavaScript goes on after that: 5 / (1 / 0) is 0 there
            return u"("_s + left + sign + right + u")"_s;
        };
        for (int n = 0; n < 4000; ++n) {
            zero = false; const QString q = make(4);
            const double v = js.evaluate(q).toNumber();
            const auto r = s.ask(q);
            if (!std::isfinite(v)) { QVERIFY2(!r[u"ok"_s].toBool(), qPrintable(q)); continue; }
            if (!r[u"ok"_s].toBool()) { QVERIFY2(zero || std::abs(v) > 1e12, qPrintable(q)); continue; } // or JavaScript divided by its own dust
            if (std::abs(v) >= 1e14 || std::abs(v) < 1e-5) continue;
            const double mine = r[u"value"_s].toString().remove(u',').replace(u'−', u'-').toDouble();
            QVERIFY2(std::abs(mine - v) <= 1e-9 * std::max(1.0, std::abs(v)), qPrintable(q + u" = "_s + r[u"value"_s].toString()));
        }
    }
    void anything() { // whatever is typed, there is an answer or a reason
        auto *g = QRandomGenerator::global();
        const QStringList bits{u"5"_s, u"."_s, u","_s, u"("_s, u")"_s, u"%"_s, u"^"_s, u"√"_s, u"sin"_s, u" in "_s, u"km"_s, u"miles"_s, u"c"_s, u"÷"_s, u"−"_s, u"+"_s, u"0"_s, u" of "_s, u"split "_s, u" by "_s, u"half"_s, u"e"_s, u"é"_s, u"\n"_s, u"²"_s, u"off "_s, u"log"_s};
        for (int n = 0; n < 20000; ++n) {
            QString q; for (int k = g->bounded(12); k >= 0; --k) q += bits[g->bounded(bits.size())];
            const auto r = s.ask(q); s.keep(q);
            QVERIFY(r[u"ok"_s].toBool() ? !r[u"value"_s].toString().isEmpty() && !r[u"value"_s].toString().contains(u"nan") : !r[u"why"_s].toString().isEmpty());
        }
        for (const auto &c : {u"("_s, u"−"_s, u"√"_s, u"5^"_s, u"5+"_s}) QVERIFY(s.ask(c.repeated(1000 / c.size()) + u"5"_s).size() > 1);
    }
};
QTEST_GUILESS_MAIN(SumsTest)
#include "test-sums.moc"
