#include "days.h"
#include <QRandomGenerator>
#include <QElapsedTimer>
#include <QTest>

using namespace Qt::StringLiterals;
using namespace Days;
static const QDate TODAY(2026, 12, 23); // a Wednesday
static const QTimeZone HERE("Europe/Berlin");

static QString tell(const Event &e) {
    QString s = e.name + u" | "_s + e.date.toString(Qt::ISODate) + u' ';
    s += e.at < 0 ? (e.length > 1 ? u"%1 days"_s.arg(e.length) : u"all day"_s) : u"%1:%2 +%3"_s.arg(e.at / 60, 2, 10, QChar(u'0')).arg(e.at % 60, 2, 10, QChar(u'0')).arg(e.length);
    if (!e.zone.isEmpty() && e.zone != HERE.id()) s += u" in "_s + zoneName(e.zone);
    if (e.rule.every) s += u" | "_s + repeats(e.rule, e.date);
    return s;
}
class CalendarTest : public QObject {
    Q_OBJECT
private slots:
    void reading_data() {
        QTest::addColumn<QString>("q"); QTest::addColumn<QString>("r");
        const char *all[][2] = {
            {"Dinner on Friday at 7", "Dinner | 2026-12-25 19:00 +60"}, {"dinner tomorrow", "Dinner | 2026-12-24 all day"}, {"Swim", "Swim | 2026-12-23 all day"}, {"Swim 17:00", "Swim | 2026-12-23 17:00 +60"}, {"Lunch at noon", "Lunch | 2026-12-23 12:00 +60"},
            {"Dinner with Sam at Luigi's on Friday at 7", "Dinner with Sam at Luigi's | 2026-12-25 19:00 +60"}, {"Dinner with Sam on Friday at 7 at Luigi's", "Dinner with Sam at Luigi's | 2026-12-25 19:00 +60"},
            {"dentist 12 jan 11am", "Dentist | 2027-01-12 11:00 +60"}, {"Dentist on the 12th at 11", "Dentist | 2027-01-12 11:00 +60"}, {"Trip Dec 24 to Jan 3", "Trip | 2026-12-24 11 days"}, {"Trip 24 to 27 December", "Trip | 2026-12-24 4 days"}, {"Trip 24 Dec - 3 Jan 2027", "Trip | 2026-12-24 11 days"}, {"Holiday from 1 August 2027 to 14 August 2027", "Holiday | 2027-08-01 14 days"}, {"Break 20 December to 3 January", "Break | 2026-12-20 15 days"}, {"Break Dec 20 to Jan 3", "Break | 2026-12-20 15 days"}, {"Away until Sunday", "Away | 2026-12-23 5 days"}, {"Away on Friday until 3 January", "Away | 2026-12-25 10 days"}, {"Swim at 17:00 until 1 March every day", "Swim | 2026-12-23 17:00 +60 | every day until 1 March 2027"}, {"Work 9:00 until 1", "Work | 2026-12-23 09:00 +240"}, {"Break 3 March to 5 March", "Break | 2027-03-03 3 days"}, {"Camping Friday to Sunday", "Camping | 2026-12-25 3 days"}, {"Camping on Friday for 3 days", "Camping | 2026-12-25 3 days"},
            {"Meeting 3-5pm tomorrow", "Meeting | 2026-12-24 15:00 +120"}, {"Meeting from 3 to 5 on Friday", "Meeting | 2026-12-25 15:00 +120"}, {"Work from 9 to 5 tomorrow", "Work | 2026-12-24 09:00 +480"}, {"Work 9:00 to 17:30", "Work | 2026-12-23 09:00 +510"}, {"Lunch 11 to 1pm", "Lunch | 2026-12-23 11:00 +120"}, {"Party 22:00 to 2:00 on 31 December", "Party | 2026-12-31 22:00 +240"}, {"Party 10pm to 2am", "Party | 2026-12-23 22:00 +240"}, {"Class 10:30-12:00 Monday", "Class | 2026-12-28 10:30 +90"},
            {"Run at 07:30 tomorrow", "Run | 2026-12-24 07:30 +60"}, {"Run at 7 in the morning", "Run | 2026-12-23 07:00 +60"}, {"Film at 8 in the evening", "Film | 2026-12-23 20:00 +60"}, {"Film tonight", "Film | 2026-12-23 19:00 +60"}, {"Film tonight at 9", "Film | 2026-12-23 09:00 +60"}, {"Yoga tomorrow morning", "Yoga | 2026-12-24 09:00 +60"}, {"Film half past 7", "Film | 2026-12-23 19:30 +60"}, {"Film at quarter to 8 pm", "Film | 2026-12-23 19:45 +60"}, {"Film at 7 o'clock", "Film | 2026-12-23 19:00 +60"}, {"Film 9 p.m. for 2 and a half hours", "Film | 2026-12-23 21:00 +150"}, {"Film 9pm for 2 hours", "Film | 2026-12-23 21:00 +120"}, {"Call at 3pm for half an hour", "Call | 2026-12-23 15:00 +30"}, {"Call 15:00 for 45 minutes", "Call | 2026-12-23 15:00 +45"}, {"Call 3pm 30 min", "Call | 2026-12-23 15:00 +30"},
            {"Swim every Monday at 5pm", "Swim | 2026-12-28 17:00 +60 | every week"}, {"Swim every Monday and Thursday at 17:00", "Swim | 2026-12-24 17:00 +60 | every Monday and Thursday"}, {"Bins every other Tuesday", "Bins | 2026-12-29 all day | every 2 weeks"}, {"Standup every weekday 9:30", "Standup | 2026-12-23 09:30 +60 | every weekday"}, {"Pills every day at 8:00 until 3 January", "Pills | 2026-12-23 08:00 +60 | every day until 3 January 2027"}, {"Rent on the 1st every month", "Rent | 2027-01-01 all day | every month"}, {"Rent every 1st", "Rent | 2027-01-01 all day | every month"}, {"Book club first Tuesday of every month 19:00", "Book club | 2027-01-05 19:00 +60 | every month on the first Tuesday"}, {"Pay day last Friday of the month", "Pay day | 2026-12-25 all day | every month on the last Friday"}, {"Course on Mondays for 10 weeks", "Course | 2026-12-28 all day | every week until 2 March 2027"}, {"Physio every week, 6 times", "Physio | 2026-12-23 all day | every week, 6 times"}, {"Water plants every 3 days", "Water plants | 2026-12-23 all day | every 3 days"}, {"Mum's birthday 3 May", "Mum's birthday | 2027-05-03 all day | every year"}, {"Birthday party on Saturday", "Birthday party | 2026-12-26 all day"}, {"Tax every 5 April", "Tax | 2027-04-05 all day | every year"}, {"Weekly report", "Weekly report | 2026-12-23 all day"}, {"Report weekly at 10", "Report | 2026-12-23 10:00 +60 | every week"}, {"Gym on Mondays and Fridays at 18:00", "Gym | 2026-12-25 18:00 +60 | every Monday and Friday"}, {"Pay card every month on the 31st", "Pay card | 2026-12-31 all day | every month"},
            {"Call with Maya at 3pm New York time", "Call with Maya | 2026-12-23 15:00 +60 in New York"}, {"Call 15:00 GMT on Friday", "Call | 2026-12-25 15:00 +60 in UTC"}, {"Meeting at 9:00 Tokyo time tomorrow", "Meeting | 2026-12-24 09:00 +60 in Tokyo"}, {"Family time on Sunday", "Family time | 2026-12-27 all day"}, {"Lunch time with Ana at 12", "Lunch time with Ana | 2026-12-23 12:00 +60"}, {"Call 10am PST", "Call | 2026-12-23 10:00 +60 in Los Angeles"},
            {"Flight to Paris 2027-03-04 06:15", "Flight to Paris | 2027-03-04 06:15 +60"}, {"Exam 14/1 at 10", "Exam | 2027-01-14 10:00 +60"}, {"Exam 24.12.2026", "Exam | 2026-12-24 all day"}, {"Marathon 10 km on Sunday", "Marathon 10 km | 2026-12-27 all day"}, {"Room 204 on Monday", "Room 204 | 2026-12-28 all day"}, {"Buy 3 lamps tomorrow", "Buy 3 lamps | 2026-12-24 all day"}, {"Sun cream shopping", "Sun cream shopping | 2026-12-23 all day"}, {"Walk on Sun at 10", "Walk | 2026-12-27 10:00 +60"}, {"Leap 29 February", "Leap | 2028-02-29 all day"}, {"Remind me to call Dad tomorrow at 6", "Call Dad | 2026-12-24 18:00 +60"}, {"Trip in 2 weeks", "Trip | 2027-01-06 all day"}, {"Friday at 7", " | 2026-12-25 19:00 +60"}, {"“Meet at 5” on 24 December 2026 at 09:00", "Meet at 5 | 2026-12-24 09:00 +60"}, {"at the zoo", "The zoo | 2026-12-23 all day"}, {"Sale 50% off", "Sale 50% off | 2026-12-23 all day"}, {"next friday lunch", "Lunch | 2027-01-01 all day"}, {"Film 22:00 for 1 hour and a half", "Film | 2026-12-23 22:00 +90"}, {"Shift from 8 to 8 on Friday", "Shift | 2026-12-25 08:00 +720"}, {"Tango every other month on the first Friday at 20:00", "Tango | 2027-01-01 20:00 +60 | every 2 months on the first Friday"}, {"May 5 picnic", "Picnic | 2027-05-05 all day"}, {"Party 31 December midnight", "Party | 2027-01-01 00:00 +60"}, {"", " | 2026-12-23 all day"}};
        for (const auto &x : all) QTest::newRow(x[0]) << QString::fromUtf8(x[0]) << QString::fromUtf8(x[1]);
    }
    void reading() { QFETCH(QString, q); QFETCH(QString, r); QCOMPARE(tell(read(q, TODAY, TODAY, HERE).event), r); }

    Event any(QRandomGenerator *g) {
        static const QStringList names{u"Dinner with Sam"_s, u"Meet at 5"_s, u"Swim"_s, u"Class 3b"_s, u"Mum’s birthday"_s, u"Every day is a gift"_s, u"10 to 12"_s, u"Tomorrow never dies"_s, u"Zoë; café, \\ 100%"_s, u"Long"_s + QString(200, u'ß')};
        static const QList<QByteArray> zones{"Europe/Berlin", "America/New_York", "Asia/Tokyo"};
        Event e;
        e.id = QString::number(g->generate64()); e.name = names[g->bounded(names.size())]; e.kind = QStringList{u"me"_s, u"study"_s, u"fam"_s}[g->bounded(3)];
        e.date = TODAY.addDays(g->bounded(-500, 900));
        if (g->bounded(3)) { e.at = g->bounded(288) * 5; e.length = g->bounded(1, 120) * 5; e.zone = zones[g->bounded(3)]; } else e.length = g->bounded(4) ? 1 : g->bounded(1, 20);
        Rule &r = e.rule;
        switch (g->bounded(6)) {
        case 0: r.every = 'D'; r.step = g->bounded(1, 5); break;
        case 1: r.every = 'W'; r.step = g->bounded(1, 4); if (g->bounded(2)) { r.week = 1 << (e.date.dayOfWeek() - 1) | 1 << g->bounded(7); if (r.week == 1 << (e.date.dayOfWeek() - 1)) r.week = 0; } break;
        case 2: r.every = 'M'; r.step = g->bounded(1, 4); if (g->bounded(2)) { r.day = e.date.dayOfWeek(); r.nth = (e.date.day() - 1) / 7 + 1; if (r.nth == 5) r.nth = -1; } else r.last = e.date.day() > 28; break;
        case 3: r.every = 'Y'; r.last = e.date.month() == 2 && e.date.day() == 29; break;
        }
        if (r.every) { const int k = g->bounded(3); if (k == 0) r.times = g->bounded(1, 40); if (k == 1) r.until = e.date.addDays(g->bounded(800)); if (e.length > 1 && e.at < 0) e.length = 1; }
        return e;
    }
    void thereAndBack() { // any event, as words and read again
        auto *g = QRandomGenerator::global();
        for (int i = 0; i < 3000; ++i) {
            twelve = i % 2; // with both clocks
            Event e = any(g);
            e.name = e.name.replace(u'“', u' ').left(60);
            const QString w = words(e, HERE);
            Event b = read(w, TODAY, TODAY, HERE).event;
            b.id = e.id; b.kind = e.kind;
            QVERIFY2(b == e, qPrintable(w + u"\n   was "_s + tell(e) + u"\n   got "_s + tell(b)));
        }
        twelve = false;
    }
    void file() {
        auto *g = QRandomGenerator::global();
        QList<Event> all;
        for (int i = 0; i < 800; ++i) { all << any(g); if (all.last().rule.every && i % 3 == 0) all.last().skip << all.last().date; if (i % 5 == 0) all.last().more = {u"LOCATION:Here\\, there"_s, u"BEGIN:VALARM"_s, u"TRIGGER:-PT10M"_s, u"END:VALARM"_s}; }
        const QByteArray text = write(all);
        for (const QByteArray &l : text.split('\n')) QVERIFY(l.size() <= 76);
        QList<Event> back; int odd = 0;
        QVERIFY(parse(text, back, &odd)); QCOMPARE(odd, 0); QCOMPARE(back.size(), all.size());
        for (int i = 0; i < all.size(); ++i) QVERIFY2(back[i] == all[i], qPrintable(tell(all[i]) + u"\n"_s + tell(back[i]) + u"\n"_s + QString::fromUtf8(write({all[i]}))));
    }
    void turns() { // against looking at every single day
        auto *g = QRandomGenerator::global();
        for (int i = 0; i < 400; ++i) {
            const Event e = any(g);
            const auto fits = [&](QDate d) {
                const Rule &r = e.rule; const qint64 n = e.date.daysTo(d);
                if (n < 0) return false;
                if (n == 0) return true;
                if (!r.every) return false;
                if (r.every == 'D') return n % r.step == 0;
                if (r.every == 'W') { const int week = r.week ? r.week : 1 << (e.date.dayOfWeek() - 1); return (week >> (d.dayOfWeek() - 1) & 1) && e.date.addDays(1 - e.date.dayOfWeek()).daysTo(d.addDays(1 - d.dayOfWeek())) / 7 % r.step == 0; }
                const int m = (d.year() - e.date.year()) * 12 + d.month() - e.date.month();
                if (m % (r.every == 'M' ? r.step : 12 * r.step)) return false;
                if (r.nth > 0) return d.dayOfWeek() == r.day && (d.day() - 1) / 7 + 1 == r.nth;
                if (r.nth < 0) return d.dayOfWeek() == r.day && d.day() + 7 > d.daysInMonth();
                return d.day() == e.date.day() || (r.last && d.day() == d.daysInMonth() && e.date.day() > d.day());
            };
            QList<QDate> slow; int n = 0;
            const QDate from = TODAY.addDays(g->bounded(-600, 600)), to = from.addDays(g->bounded(1, 400));
            for (QDate d = e.date; d <= to.addDays(3); d = d.addDays(1)) if (fits(d)) { if ((e.rule.times && n >= e.rule.times) || (e.rule.until.isValid() && d > e.rule.until)) break; ++n; if (e.at < 0 && d <= to && d.addDays(e.length - 1) >= from) slow << d; else if (e.at >= 0) { const QDateTime s = QDateTime(d, QTime(e.at / 60, e.at % 60), QTimeZone(e.zone)).toTimeZone(HERE); if (s.date() <= to && s.addSecs(e.length * 60 - 1).date() >= from) slow << d; } }
            QList<QDate> fast; for (const Turn &t : between({e}, from, to, HERE)) fast << t.own;
            QVERIFY2(fast == slow, qPrintable(tell(e) + u" %1 %2 / %3 %4"_s.arg(fast.size()).arg(slow.size()).arg(from.toString(Qt::ISODate), to.toString(Qt::ISODate))));
        }
    }
    void zones() {
        Event e; e.name = u"Call"_s; e.date = QDate(2027, 3, 8); e.at = 15 * 60; e.length = 60; e.zone = "America/New_York"; e.rule.every = 'W';
        const auto t = between({e}, QDate(2027, 3, 1), QDate(2027, 4, 5), HERE); // summer time starts on different days there and here
        QCOMPARE(t.size(), 5); QCOMPARE(t[0].at, 21 * 60); QCOMPARE(t[1].at, 20 * 60); QCOMPARE(t[2].at, 20 * 60); QCOMPARE(t[3].at, 21 * 60);
        const auto k = between({e}, QDate(2027, 3, 1), QDate(2027, 3, 14), QTimeZone("Asia/Kolkata"));
        QCOMPARE(k.size(), 1); QCOMPARE(k[0].first, QDate(2027, 3, 9)); QCOMPARE(k[0].at, 90);
    }
    void fromOthers() {
        const QByteArray text = "BEGIN:VCALENDAR\r\nBEGIN:VTIMEZONE\r\nTZID:Eastern Standard Time\r\nBEGIN:STANDARD\r\nDTSTART:16010101T020000\r\nEND:STANDARD\r\nEND:VTIMEZONE\r\n"
            "BEGIN:VEVENT\r\nUID:a\r\nSUMMARY:Team\\, weekly\r\n  call\r\nDTSTART;TZID=\"Eastern Standard Time\":20270104T090000\r\nDTEND;TZID=\"Eastern Standard Time\":20270104T093000\r\nRRULE:FREQ=WEEKLY;BYDAY=MO;WKST=SU;UNTIL=20270201T140000Z\r\nEXDATE;TZID=\"Eastern Standard Time\":20270111T090000\r\nBEGIN:VALARM\r\nTRIGGER:-PT15M\r\nDESCRIPTION:x\r\nEND:VALARM\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:a\r\nSUMMARY:Team moved\r\nRECURRENCE-ID;TZID=\"Eastern Standard Time\":20270118T090000\r\nDTSTART;TZID=\"Eastern Standard Time\":20270119T100000\r\nDURATION:PT1H\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:b\r\nSUMMARY:Odd\r\nDTSTART;VALUE=DATE:20270301\r\nRRULE:FREQ=YEARLY;BYWEEKNO=9\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nSUMMARY:No end\r\nDTSTART:20270301T120000Z\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
        QList<Event> all; int odd = 0;
        QVERIFY(parse(text, all, &odd)); QCOMPARE(all.size(), 4); QCOMPARE(odd, 1);
        QCOMPARE(tell(all[0]), u"Team, weekly call | 2027-01-04 09:00 +30 in New York | every week until 1 February"_s); QCOMPARE(all[0].skip.size(), 2); QCOMPARE(all[0].more.size(), 4);
        QCOMPARE(tell(all[3]), u"Team moved | 2027-01-19 10:00 +60 in New York"_s);
        QCOMPARE(all[1].rule.odd, u"FREQ=YEARLY;BYWEEKNO=9"_s); QVERIFY(write(all).contains("FREQ=YEARLY;BYWEEKNO=9"));
        QCOMPARE(between(all, QDate(2027, 1, 1), QDate(2027, 2, 28), HERE).size(), 4);
        QList<Event> again; QVERIFY(parse(write(all), again)); QCOMPARE(again, all);
        QVERIFY(!parse("hello", all));
        QList<Event> some; int lost = 0;
        QVERIFY(parse("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:No day\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nSUMMARY:Cut o", some, nullptr, &lost)); QCOMPARE(lost, 2);
        Event e; e.id = u"x"_s; e.name = u"Zone"_s; e.date = TODAY; e.at = 60; e.length = 30; e.zone = "UTC+02:00";
        some.clear(); QVERIFY(parse(write({e}), some)); QCOMPARE(some, QList<Event>{e});
    }
    void nonsense() { // must neither fail nor take long
        auto *g = QRandomGenerator::global();
        const QStringList bits{u"at"_s, u"on"_s, u"every"_s, u"5"_s, u"31"_s, u"99"_s, u"-"_s, u"to"_s, u"February"_s, u"30 February"_s, u"until"_s, u"monday"_s, u"times"_s, u"for"_s, u"weeks"_s, u"12:99"_s, u"25:00"_s, u"last"_s, u"of the month"_s, u"time"_s, u"tokyo"_s, u"“"_s, u"”"_s, u"0"_s, u"pm"_s, u"next"_s, u"/"_s, u"."_s, u"half past"_s, u"noon"_s, u"weekday"_s, u"9999999999"_s};
        for (int i = 0; i < 6000; ++i) { QString s; for (int k = g->bounded(12); k >= 0; --k) s += bits[g->bounded(bits.size())] + (g->bounded(4) ? u" "_s : u""_s); const Event e = read(s, TODAY, TODAY, HERE).event; QVERIFY2(e.date.isValid() && e.length >= 0 && e.at < 1440, qPrintable(s)); between({e}, TODAY, TODAY.addDays(42), HERE); words(e, HERE); }
    }
    void fast() {
        auto *g = QRandomGenerator::global(); QList<Event> all; for (int i = 0; i < 3000; ++i) all << any(g);
        QElapsedTimer t; t.start(); between(all, TODAY, TODAY.addDays(42), HERE); qInfo() << "six weeks of 3000 events:" << t.elapsed() << "ms";
        t.restart(); QList<Event> b; parse(write(all), b); qInfo() << "written and read:" << t.elapsed() << "ms";
    }
};
QTEST_GUILESS_MAIN(CalendarTest)
#include "test-calendar.moc"
