#include "days.h"
#include <QRegularExpression>
#include <QSet>
#include <QUuid>
#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;
namespace Days {
bool twelve = false;
QString hour(int m) {
    const int h = m / 60 % 24;
    return twelve ? u"%1:%2 %3"_s.arg((h + 11) % 12 + 1).arg(m % 60, 2, 10, QChar(u'0')).arg(h < 12 ? u"AM"_s : u"PM"_s) : u"%1:%2"_s.arg(h, 2, 10, QChar(u'0')).arg(m % 60, 2, 10, QChar(u'0'));
}
static const QStringList DAY{u"monday"_s, u"tuesday"_s, u"wednesday"_s, u"thursday"_s, u"friday"_s, u"saturday"_s, u"sunday"_s};
static const QStringList MONTH{u"January"_s, u"February"_s, u"March"_s, u"April"_s, u"May"_s, u"June"_s, u"July"_s, u"August"_s, u"September"_s, u"October"_s, u"November"_s, u"December"_s};
static const QStringList CODE{u"MO"_s, u"TU"_s, u"WE"_s, u"TH"_s, u"FR"_s, u"SA"_s, u"SU"_s};
static QDate monday(QDate d) { return d.addDays(1 - d.dayOfWeek()); }

// ---- When it happens
static QDate inMonth(int y, int m, const Rule &r, int d) { // m may run past 12
    y += (m - 1) / 12; m = (m - 1) % 12 + 1;
    const QDate one(y, m, 1);
    if (r.nth > 0) { const QDate q = one.addDays((r.day - one.dayOfWeek() + 7) % 7 + 7 * (r.nth - 1)); return q.month() == m ? q : QDate(); }
    if (r.nth < 0) { const QDate end(y, m, one.daysInMonth()); return end.addDays(-((end.dayOfWeek() - r.day + 7) % 7)); }
    if (d > one.daysInMonth()) return r.last ? QDate(y, m, one.daysInMonth()) : QDate();
    return QDate(y, m, d);
}
// Every date from 'from' to 'to' in the event's own time zone, the first one always being its own date.
static void walk(const Event &e, QDate from, QDate to, const auto &tell) {
    const Rule &r = e.rule;
    int n = 0;
    auto give = [&](QDate d) { // false: that was the last
        if (!d.isValid() || d < e.date) return true;
        if (d > to || (r.until.isValid() && d > r.until) || (r.times && n >= r.times)) return false;
        ++n;
        if (d >= from && !e.skip.contains(d)) tell(d);
        return true;
    };
    if (!r.every) { give(e.date); return; }
    const int step = std::max(1, r.step);
    // Without a number of times there is no need to count from the start.
    const qint64 ahead = r.times ? 0 : std::max<qint64>(0, e.date.daysTo(from));
    if (r.every == 'D') { for (QDate d = e.date.addDays(ahead / step * step); give(d); d = d.addDays(step)) {} }
    else if (r.every == 'W') {
        const int week = r.week ? r.week : 1 << (e.date.dayOfWeek() - 1);
        if (!(week & (1 << (e.date.dayOfWeek() - 1)))) give(e.date);
        for (QDate w = monday(e.date).addDays(ahead / (7 * step) * (7 * step)); ; w = w.addDays(7 * step))
            for (int i = 0; i < 7; ++i) if ((week & (1 << i)) && !give(w.addDays(i))) return;
    } else {
        const int months = r.every == 'M' ? step : step * 12;
        if (r.nth && inMonth(e.date.year(), e.date.month(), r, 1) != e.date) give(e.date);
        const qint64 skip = std::max<qint64>(0, ahead / 31 - 1) / months;
        for (qint64 k = skip; k < skip + 100000; ++k) {
            const qint64 m = e.date.month() + k * months;
            if (e.date.year() + (m - 1) / 12 > to.year() + 1) return;
            if (!give(inMonth(e.date.year(), int(m), r, e.date.day()))) return;
        }
    }
}
bool happens(const Event &e, QDate day) { bool yes = false; walk(e, day, day, [&](QDate) { yes = true; }); return yes; }

QList<Turn> between(const QList<Event> &all, QDate from, QDate to, const QTimeZone &here) {
    QList<Turn> out;
    QHash<QByteArray, QTimeZone> zones;
    for (int i = 0; i < all.size(); ++i) {
        const Event &e = all[i];
        if (!e.date.isValid()) continue;
        if (e.at < 0) {
            walk(e, from.addDays(1 - e.length), to, [&](QDate d) { out << Turn{i, d, d, d.addDays(std::max(1, e.length) - 1), -1, 0}; });
            continue;
        }
        auto z = zones.find(e.zone);
        if (z == zones.end()) z = zones.insert(e.zone, e.zone.isEmpty() ? here : QTimeZone(e.zone));
        const QTimeZone zone = z->isValid() ? *z : here;
        walk(e, from.addDays(-2 - e.length / 1440), to.addDays(2), [&](QDate d) {
            const QDateTime s = QDateTime(d, QTime(e.at / 60, e.at % 60), zone).toTimeZone(here), end = s.addSecs(e.length * 60 - (e.length > 0 ? 1 : 0));
            if (s.date() > to || end.date() < from) return;
            out << Turn{i, d, s.date(), end.date(), s.time().hour() * 60 + s.time().minute(), e.length};
        });
    }
    std::stable_sort(out.begin(), out.end(), [&](const Turn &a, const Turn &b) { return std::tuple(a.first, a.at, -a.last.toJulianDay(), all[a.event].name) < std::tuple(b.first, b.at, -b.last.toJulianDay(), all[b.event].name); });
    return out;
}

// ---- Time zones by name
static const QHash<QString, QByteArray> &places() {
    static const QHash<QString, QByteArray> all = [] {
        QHash<QString, QByteArray> h;
        for (const QByteArray &id : QTimeZone::availableTimeZoneIds()) {
            if (!id.contains('/') || id.startsWith("Etc/") || id.startsWith("SystemV/") || id.startsWith("posix") || id.startsWith("right")) continue;
            h.insert(QString::fromLatin1(id.mid(id.lastIndexOf('/') + 1)).replace(u'_', u' ').toLower(), id);
        }
        const char *more[][2] = {{"uk", "Europe/London"}, {"british", "Europe/London"}, {"england", "Europe/London"}, {"india", "Asia/Kolkata"}, {"indian", "Asia/Kolkata"}, {"mumbai", "Asia/Kolkata"}, {"delhi", "Asia/Kolkata"}, {"bangalore", "Asia/Kolkata"}, {"japan", "Asia/Tokyo"}, {"china", "Asia/Shanghai"}, {"beijing", "Asia/Shanghai"}, {"germany", "Europe/Berlin"}, {"france", "Europe/Paris"}, {"spain", "Europe/Madrid"}, {"italy", "Europe/Rome"}, {"korea", "Asia/Seoul"}, {"eastern", "America/New_York"}, {"central", "America/Chicago"}, {"mountain", "America/Denver"}, {"pacific", "America/Los_Angeles"}, {"san francisco", "America/Los_Angeles"}, {"seattle", "America/Los_Angeles"}, {"california", "America/Los_Angeles"}, {"boston", "America/New_York"}, {"washington", "America/New_York"}, {"miami", "America/New_York"}, {"texas", "America/Chicago"}, {"utc", "UTC"}, {"gmt", "UTC"}};
        for (const auto &m : more) h.insert(QString::fromLatin1(m[0]), m[1]);
        return h;
    }();
    return all;
}
static QByteArray shortZone(const QString &s) {
    static const QHash<QString, QByteArray> all{{u"UTC"_s, "UTC"}, {u"GMT"_s, "UTC"}, {u"BST"_s, "Europe/London"}, {u"CET"_s, "Europe/Paris"}, {u"CEST"_s, "Europe/Paris"}, {u"ET"_s, "America/New_York"}, {u"EST"_s, "America/New_York"}, {u"EDT"_s, "America/New_York"}, {u"CST"_s, "America/Chicago"}, {u"CDT"_s, "America/Chicago"}, {u"MST"_s, "America/Denver"}, {u"MDT"_s, "America/Denver"}, {u"PT"_s, "America/Los_Angeles"}, {u"PST"_s, "America/Los_Angeles"}, {u"PDT"_s, "America/Los_Angeles"}, {u"IST"_s, "Asia/Kolkata"}, {u"JST"_s, "Asia/Tokyo"}, {u"AEST"_s, "Australia/Sydney"}, {u"AEDT"_s, "Australia/Sydney"}};
    return all.value(s);
}
QString zoneName(const QByteArray &zone) { return zone == "UTC" || zone == "Etc/UTC" ? u"UTC"_s : QString::fromLatin1(zone.mid(zone.lastIndexOf('/') + 1)).replace(u'_', u' '); }

// ---- From plain words
static const QString NUM = u"\\d{1,3}|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve"_s;
static const QString MON = u"(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\\.?"_s;
static const QString WDAY = u"(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tues?|weds?|thu(?:rs?)?|fri|sat|sun)"_s;
static int number(const QString &s) {
    static const QStringList w{u"zero"_s, u"one"_s, u"two"_s, u"three"_s, u"four"_s, u"five"_s, u"six"_s, u"seven"_s, u"eight"_s, u"nine"_s, u"ten"_s, u"eleven"_s, u"twelve"_s};
    bool ok; const int n = s.toInt(&ok);
    if (ok) return n;
    const int i = w.indexOf(s.toLower());
    return i > 0 ? i : 1;
}
static int monthOf(const QString &s) { for (int i = 0; i < 12; ++i) if (MONTH[i].startsWith(s.left(3), Qt::CaseInsensitive)) return i + 1; return 0; }
static int dayOf(const QString &s) { for (int i = 0; i < 7; ++i) if (DAY[i].startsWith(s.left(3).toLower())) return i + 1; return 0; }

namespace {
struct Reader {
    QString s;
    QDate today, chosen;
    bool monthFirst;
    using M = QRegularExpressionMatch;

    static const QRegularExpression &re(const QString &p, bool exact = false) {
        static QHash<QString, QRegularExpression> all;
        auto it = all.find(p);
        if (it == all.end()) { it = all.insert(p, QRegularExpression(p, exact ? QRegularExpression::UseUnicodePropertiesOption : QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption)); Q_ASSERT_X(it->isValid(), "calendar", qPrintable(p + it->errorString())); }
        return *it;
    }
    // Finds one thing, and takes it out of the text when 'use' agrees.
    bool take(const QString &p, const auto &use, bool exact = false) {
        for (auto it = re(p, exact).globalMatch(s); it.hasNext();) {
            const M m = it.next();
            if (!use(m)) continue;
            s = s.left(m.capturedStart()) + u"  "_s + s.mid(m.capturedEnd());
            return true;
        }
        return false;
    }
    QDate dated(int d, int m, const QString &year = {}) const {
        if (!year.isEmpty()) return QDate(year.size() < 3 ? 2000 + year.toInt() : year.toInt(), m, d);
        for (int y = today.year(); y < today.year() + 9; ++y) if (const QDate q(y, m, d); q.isValid() && q >= today) return q; // 29 February waits for its year
        return {};
    }
    QDate weekday(int w, bool next = false) const {
        QDate d = today.addDays((w - today.dayOfWeek() + 6) % 7 + 1);
        if (next && monday(d) == monday(today)) d = d.addDays(7);
        return d;
    }
    QDate theNth(int d) const {
        for (int i = 0; i < 4; ++i) { const QDate m = QDate(chosen.year(), chosen.month(), 1).addMonths(i), q(m.year(), m.month(), d); if (q.isValid() && q >= today) return q; }
        return {};
    }
    // One date, wherever it stands; 'before' is what must come first.
    bool date(QDate &out, const QString &before = u"(?:\\bon )?"_s) {
        const auto keep = [&](QDate d) { if (!d.isValid()) return false; out = d; return true; };
        const QString b = before + u"(?:\\bthe )?"_s, y = u"(?:,? (\\d{4})\\b)?"_s;
        const auto on = [&](const QString &p, const auto &f) { return take(p, [&](const M &m) { return keep(f(m)); }); };
        return on(b + u"(?<![\\d:.])\\b(\\d{1,2})(?:st|nd|rd|th)?(?: of)? "_s + MON + u"(?![\\w])"_s + y, [&](const M &m) { return dated(m.captured(1).toInt(), monthOf(m.captured(2)), m.captured(3)); })
            || on(b + u"\\b"_s + MON + u" (\\d{1,2})(?:st|nd|rd|th)?\\b(?![:.]\\d| ?[ap]m\\b)"_s + y, [&](const M &m) { return dated(m.captured(2).toInt(), monthOf(m.captured(1)), m.captured(3)); })
            || on(b + u"\\b(\\d{4})-(\\d{2})-(\\d{2})\\b"_s, [&](const M &m) { return QDate(m.captured(1).toInt(), m.captured(2).toInt(), m.captured(3).toInt()); })
            || on(b + u"\\b(\\d{1,2})/(\\d{1,2})(?:/(\\d{4}|\\d{2}))?\\b"_s, [&](const M &m) { const int p = m.captured(1).toInt(), q = m.captured(2).toInt(); const bool turn = (monthFirst && p <= 12) || q > 12; return dated(turn ? q : p, turn ? p : q, m.captured(3)); })
            || on(b + u"\\b(\\d{1,2})\\.(\\d{1,2})\\.(\\d{4}|\\d{2}\\b)?"_s, [&](const M &m) { return dated(m.captured(1).toInt(), m.captured(2).toInt(), m.captured(3)); })
            || on(b + u"\\b(\\d{1,2})(?:st|nd|rd|th)\\b"_s, [&](const M &m) { return theNth(m.captured(1).toInt()); })
            || on(before + u"\\b(?:the )?day after tomorrow\\b"_s, [&](const M &) { return today.addDays(2); })
            || on(before + u"\\btoday\\b"_s, [&](const M &) { return today; })
            || on(before + u"\\b(?:tomorrow|tmrw)\\b"_s, [&](const M &) { return today.addDays(1); })
            || on(before + u"\\b(this |next )?("_s + WDAY + u")\\b(?!s)"_s, [&](const M &m) {
                   const QString w = m.captured(2).toLower();
                   // "Sat", "sun" and "wed" are words too: they count after "on", "next", or next to a time or the end
                   if ((w == u"sat" || w == u"sun" || w == u"wed") && m.captured(0).trimmed().size() == 3 && !re(u"^\\s*(?:$|at\\b|from\\b|\\d|,|noon)"_s).match(s.mid(m.capturedEnd())).hasMatch()) return QDate();
                   return weekday(dayOf(w), m.captured(1).startsWith(u'n', Qt::CaseInsensitive)); });
    }
};
struct Clock { int h = 0, m = 0; bool pm = false, am = false, exact = false; }; // exact: no guessing
}
static const QString HOUR = u"(?:(\\d{1,2})(?:[:.](\\d{2})|h(\\d{2})?)?(?: ?([ap])\\.?m\\b\\.?)?|(noon|midday|midnight))"_s; // five groups
static bool clock(const QRegularExpressionMatch &m, int g, Clock &c) {
    c = {};
    if (const QString w = m.captured(g + 4).toLower(); !w.isEmpty()) { c.h = w == u"midnight" ? 0 : 12; c.exact = true; return true; }
    const QString h = m.captured(g), min = m.captured(g + 1).isEmpty() ? m.captured(g + 2) : m.captured(g + 1), ap = m.captured(g + 3).toLower();
    c.h = h.toInt(); c.m = min.toInt();
    if (h.isEmpty() || c.h > 24 || c.m > 59 || (c.h == 24 && c.m)) return false;
    if (!ap.isEmpty()) { if (c.h < 1 || c.h > 12) return false; c.h = c.h % 12 + (ap == u"p" ? 12 : 0); c.pm = ap == u"p"; c.am = !c.pm; c.exact = true; }
    else c.exact = h.startsWith(u'0') || c.h > 12 || c.h == 0;
    c.h %= 24;
    return true;
}
static int guess(const Clock &c) { return (!c.exact && c.h < 8 ? c.h + 12 : c.h) * 60 + c.m; } // "at 7" is in the evening, "07:00" is not

Draft read(const QString &text, QDate today, QDate chosen, const QTimeZone &here, bool monthFirst) {
    using M = QRegularExpressionMatch;
    Draft out;
    Event &e = out.event;
    Rule &r = e.rule;
    Reader t{u' ' + QString(text).replace(u'\u00a0', u' ').simplified() + u' ', today, chosen, monthFirst};
    QString called;
    if (t.take(u"^ [\u201c\"]([^\u201d\"]+)[\u201d\"]"_s, [&](const M &m) { called = m.captured(1).trimmed(); return true; })) t.s.prepend(u' ');
    t.take(u"^ (?:please )?remind me (?:to |about |of )"_s, [](const M &) { return true; });
    QDate day;
    int at = -1, end = -1, minutes = 0, days = 0;
    bool repeated = false;

    // Another time zone: "3pm New York time", "15:00 GMT"
    t.take(u"(?:\\bin )?((?:\\b[\\w'.-]+ ){1,3})time\\b"_s, [&](const M &m) {
        QStringList w = m.captured(1).simplified().split(u' ');
        for (; !w.isEmpty(); w.removeFirst()) if (const auto z = places().constFind(w.join(u' ').toLower()); z != places().cend()) {
            e.zone = *z;
            const qsizetype cut = m.capturedEnd() - (w.join(u' ') + u" time"_s).size(); // what stood before the place stays
            t.s = t.s.left(cut) + t.s.mid(m.capturedEnd());
            t.s.replace(Reader::re(u"\\bin (?= |$)"_s), u""_s);
            break;
        }
        return false;
    });
    if (e.zone.isEmpty()) {
        const auto m = Reader::re(u"(\\d|[ap]m) (UTC|GMT|BST|CES?T|E[SD]?T|C[SD]T|M[SD]T|P[SD]?T|IST|JST|AE[SD]T)\\b"_s, true).match(t.s);
        if (m.hasMatch()) { e.zone = shortZone(m.captured(2)); t.s.remove(m.capturedStart(2) - 1, m.capturedLength(2) + 1); }
    }
    if (!e.zone.isEmpty()) { const QDate there = QDateTime::currentDateTimeUtc().toTimeZone(here).date() == today ? QDateTime::currentDateTimeUtc().toTimeZone(QTimeZone(e.zone)).date() : today; if (out.event.zone != here.id()) t.today = there; }

    // How often
    const auto every = [&](char c, int step = 1) { r.every = c; r.step = std::clamp(step, 1, 999); return true; };
    const QString NTH = u"(first|1st|second|2nd|third|3rd|fourth|4th|last)"_s;
    const auto nth = [&](const M &m) {
        const QString w = m.captured(1).toLower();
        r.nth = w == u"last" ? -1 : w[0].isDigit() ? w[0].digitValue() : w == u"first" ? 1 : w == u"second" ? 2 : w == u"third" ? 3 : 4;
        r.day = dayOf(m.captured(2));
        return every('M');
    };
    repeated = t.take(u"(?:\\b(?:on|every) )?(?:\\bthe )?\\b"_s + NTH + u" ("_s + WDAY + u") (?:of|in) (?:the|every|each) month\\b"_s, nth)
        || t.take(u"\\bevery(?: (other|"_s + NUM + u"))? months? on the (?:first|1st|second|2nd|third|3rd|fourth|4th|last) "_s + WDAY + u"\\b"_s, [&](const M &m) { // the day is read as above
               const auto k = Reader::re(NTH + u" ("_s + WDAY + u")$"_s).match(m.captured(0));
               nth(k); r.step = m.captured(1).isEmpty() ? 1 : m.captured(1).toLower() == u"other" ? 2 : std::max(1, number(m.captured(1))); return true; })
        || t.take(u"\\bevery (first|1st|third|3rd|fourth|4th|last) ("_s + WDAY + u")\\b"_s, nth)
        || t.take(u"(?:\\bevery|\\bon) (?:weekdays?|workdays?)\\b|\\bevery (?:mon(?:day)?) (?:to|-|\u2013) fri(?:day)?\\b"_s, [&](const M &) { r.week = 31; return every('W'); })
        || t.take(u"\\bevery weekend\\b|\\bon weekends\\b"_s, [&](const M &) { r.week = 96; return every('W'); })
        || t.take(u"\\b(?:every|each) (other |second |2nd |(?:"_s + NUM + u") weeks? on )?("_s + WDAY + u"s?(?:(?:, ?and |, ?| and | ?& ?)(?:every |on )?"_s + WDAY + u"s?\\b)*)\\b"_s, [&](const M &m) {
               for (auto it = Reader::re(WDAY).globalMatch(m.captured(2)); it.hasNext();) r.week |= 1 << (dayOf(it.next().captured()) - 1);
               const QString w = m.captured(1);
               return every('W', w.isEmpty() ? 1 : w.contains(u"week"_s) ? number(w.section(u' ', 0, 0)) : 2); })
        || t.take(u"\\bevery (other |(?:"_s + NUM + u") )?(day|week|month|year)s?\\b"_s, [&](const M &m) { const QString w = m.captured(1).trimmed().toLower(); return every(m.captured(2)[0].toUpper().toLatin1(), w.isEmpty() ? 1 : w == u"other" ? 2 : number(w)); })
        || t.take(u"\\bevery fortnight\\b"_s, [&](const M &) { return every('W', 2); })
        || t.take(u"\\bevery (?:the )?(?=\\d{1,2}(?:st|nd|rd|th)\\b(?! "_s + MON + u"\\b))(?=(\\d+))"_s, [&](const M &) { return every('M'); })
        || t.take(u"\\bevery (?=\\d{1,2}(?:st|nd|rd|th)?(?: of)? "_s + MON + u"\\b|"_s + MON + u" \\d)"_s, [&](const M &) { return every('Y'); })
        || t.take(u"\\bon ((?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)s(?:(?:, ?| and |, ?and )(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)s)*)\\b"_s, [&](const M &m) { for (auto it = Reader::re(WDAY).globalMatch(m.captured(1)); it.hasNext();) r.week |= 1 << (dayOf(it.next().captured()) - 1); return every('W'); })
        || t.take(u"\\b(daily|weekly|fortnightly|monthly|yearly|annually)(?= *(?:$|,|at\\b|on\\b|from\\b|until\\b|till\\b|for\\b|\\d))"_s, [&](const M &m) { const QChar c = m.captured(1)[0].toUpper(); return every(c == u'A' ? 'Y' : c == u'F' ? 'W' : c.toLatin1(), c == u'F' ? 2 : 1); });
    if (r.every) {
        t.date(r.until, u"\\b(?:until|till|til) "_s) || t.take(u"(?:\\bfor )?\\b("_s + NUM + u") times\\b"_s, [&](const M &m) { r.times = std::max(1, number(m.captured(1))); return true; });
    }
    const QString span = u"("_s + NUM + u"|half an)(?: and a (half))? ?(hours?|hrs?|h|minutes?|mins?|days?|weeks?|months?)( and a half)?\\b"_s;
    QString lasting; int lastingCount = 0;
    t.take(u"\\bfor "_s + span + u"|\\b(\\d{1,3}) ?(hours?|hrs?|mins?|minutes?)(?= *$)"_s, [&](const M &m) {
        const QString u = (m.captured(3) + m.captured(6)).toLower();
        const int n = number(m.captured(1) + m.captured(5));
        if (m.captured(1).toLower() == u"half an") { if (!u.startsWith(u'h')) return false; minutes = 30; }
        else if (u.startsWith(u'h')) minutes = n * 60 + (m.captured(2).isEmpty() && m.captured(4).isEmpty() ? 0 : 30);
        else if (u.startsWith(u"mi"_s)) minutes = n;
        else { lasting = u; lastingCount = n; }
        return true;
    });

    // Which day, or days
    const QString DASH = u" ?(?:-|\u2013|to|until|till) ?(?:the )?"_s, TH = u"(?:st|nd|rd|th)?"_s;
    // Without a year it may have begun already: "24 December to 3 January", typed at Christmas.
    const auto until = [&](QDate a, QDate b, bool year = true) { if (!a.isValid() || !b.isValid()) return false; if (b < a) { if (!year && b >= t.today) a = a.addYears(-1); else b = b.addYears(1); } if (b < a) return false; day = a; days = int(a.daysTo(b)) + 1; return true; };
    const QString F = u"(?:\\b(?:from|on|between) )?(?:\\bthe )?(?<![\\d:.])\\b"_s;
    bool dated = false;
    if (!r.every)
        dated = t.take(F + u"(\\d{1,2})"_s + TH + DASH + u"(\\d{1,2})"_s + TH + u"(?: of)? "_s + MON + u"(?!\\w)(?:,? (\\d{4})\\b)?"_s, [&](const M &m) { const int k = monthOf(m.captured(3)); const QDate b = t.dated(m.captured(2).toInt(), k, m.captured(4)); return b.isValid() && m.captured(1).toInt() < m.captured(2).toInt() && until(QDate(b.year(), k, m.captured(1).toInt()), b); })
            || t.take(F + MON + u" (\\d{1,2})"_s + TH + DASH + u"(\\d{1,2})"_s + TH + u"\\b(?![:.]\\d| ?[ap]m\\b)(?:,? (\\d{4})\\b)?"_s, [&](const M &m) { const int k = monthOf(m.captured(1)); const QDate b = t.dated(m.captured(3).toInt(), k, m.captured(4)); return b.isValid() && m.captured(2).toInt() < m.captured(3).toInt() && until(QDate(b.year(), k, m.captured(2).toInt()), b); })
            || t.take(F + u"(\\d{1,2})"_s + TH + u"(?: of)? "_s + MON + u"(?!\\w)(?:,? (\\d{4})\\b)?"_s + DASH + u"(\\d{1,2})"_s + TH + u"(?: of)? "_s + MON + u"(?!\\w)(?:,? (\\d{4})\\b)?"_s, [&](const M &m) { const QString y = m.captured(3).isEmpty() ? QString() : m.captured(3); QDate a = t.dated(m.captured(1).toInt(), monthOf(m.captured(2)), y); QDate b = t.dated(m.captured(4).toInt(), monthOf(m.captured(5)), m.captured(6).isEmpty() ? y : m.captured(6)); if (y.isEmpty() && !m.captured(6).isEmpty() && b.isValid()) { a = QDate(b.year(), a.month(), a.day()); if (a > b) a = a.addYears(-1); } return until(a, b, !(y.isEmpty() && m.captured(6).isEmpty())); })
            || t.take(F + MON + u" (\\d{1,2})"_s + TH + DASH + MON + u" (\\d{1,2})"_s + TH + u"\\b(?:,? (\\d{4})\\b)?"_s, [&](const M &m) { const QDate b = t.dated(m.captured(4).toInt(), monthOf(m.captured(3)), m.captured(5)); QDate a = t.dated(m.captured(2).toInt(), monthOf(m.captured(1)), m.captured(5)); if (a > b && !m.captured(5).isEmpty()) a = a.addYears(-1); return until(a, b, !m.captured(5).isEmpty()); })
            || t.take(F + u"("_s + WDAY + u")(?: to |-| - |\u2013| \u2013 | until )("_s + WDAY + u")\\b"_s, [&](const M &m) { const QDate a = t.weekday(dayOf(m.captured(1))); return until(a, a.addDays((dayOf(m.captured(2)) - a.dayOfWeek() + 7) % 7)); });
    QDate stop; // "until Sunday"
    if (!r.every && !dated && t.date(stop, u"\\b(?:until|till|til) "_s)) { if (!t.date(day)) day = chosen; dated = true; if (stop < day) stop = {}; }
    int part = -1; // of the day, when no hour is given
    if (!dated) dated = t.date(day)
        || t.take(u"\\bin ("_s + NUM + u"|a couple of) (day|week|month|year)s?(?:' time)?\\b"_s, [&](const M &m) { const int n = m.captured(1).contains(u"couple"_s) ? 2 : number(m.captured(1)); const QChar u = m.captured(2)[0].toLower(); day = u == u'd' ? t.today.addDays(n) : u == u'w' ? t.today.addDays(7 * n) : u == u'm' ? t.today.addMonths(n) : t.today.addYears(n); return true; })
        || t.take(u"\\bnext (week|month|year)\\b"_s, [&](const M &m) { const QChar u = m.captured(1)[0].toLower(); day = u == u'w' ? t.today.addDays(7) : u == u'm' ? t.today.addMonths(1) : t.today.addYears(1); return true; })
        || t.take(u"\\btonight\\b"_s, [&](const M &) { day = t.today; part = 19 * 60; return true; })
        || t.take(u"\\bthis (morning|afternoon|evening)\\b"_s, [&](const M &m) { day = t.today; const QChar c = m.captured(1)[0].toLower(); part = c == u'm' ? 9 * 60 : c == u'a' ? 14 * 60 : 19 * 60; return true; });
    // Once a day is known: "tomorrow evening", "7 in the evening"
    if (dated && part < 0) t.take(u"  +(morning|afternoon|evening|night)\\b"_s, [&](const M &m) { const QChar c = m.captured(1)[0].toLower(); part = c == u'm' ? 9 * 60 : c == u'a' ? 14 * 60 : 19 * 60; return true; });

    // At what time
    bool allDay = false;
    t.take(u"\\ball day(?: long)?\\b"_s, [&](const M &) { return allDay = true; });
    int half = -1; // 0 morning, 1 later
    t.take(u"(?<=\\d|m|\\bo.clock) (?:in the (morning|afternoon|evening)|at (night))\\b"_s, [&](const M &m) { half = m.captured(1).startsWith(u'm', Qt::CaseInsensitive) ? 0 : 1; return true; });
    const auto settle = [&](const Clock &c) { if (half < 0 || c.am || c.pm || c.h > 12) return guess(c); const int h = c.h % 12 + (half && c.h != 12 ? 12 : half ? 12 : 0); return h * 60 + c.m; };
    if (!allDay) {
        const auto range = [&](const M &m, int g) {
            Clock a, b;
            if (!clock(m, g, a) || !clock(m, g + 5, b)) return false;
            if (!a.exact && (b.pm || b.am)) { // 3 to 5pm, 11 to 1pm
                const int with = (a.h % 12 + (b.pm ? 12 : 0)) * 60 + a.m, last = b.h * 60 + b.m;
                at = with < last ? with : (a.h % 12 + (b.pm ? 0 : 12)) * 60 + a.m;
                end = last;
            } else {
                at = settle(a);
                end = b.h * 60 + b.m;
                if (!b.exact) for (end %= 720; end <= at;) end += 720; // the first such hour after it: 9 to 5, 22:00 to 2:00
            }
            if (end <= at) end += 1440;
            return true;
        };
        const QString TO = u" ?(?:-|\u2013|to|until|till|and) ?"_s;
        t.take(u"\\b(?:from|between|at) "_s + HOUR + TO + HOUR + u"(?![\\w:/]|(?:st|nd|rd|th)?(?: of)? "_s + MON + u"\\b)"_s, [&](const M &m) { return range(m, 1); })
            || t.take(u"(?<![\\d:./-])\\b"_s + HOUR + TO + HOUR + u"(?![\\w:/]|(?:st|nd|rd|th)?(?: of)? "_s + MON + u"\\b)"_s, [&](const M &m) { return (!m.captured(2).isEmpty() || !m.captured(4).isEmpty() || !m.captured(5).isEmpty() || !m.captured(7).isEmpty() || !m.captured(9).isEmpty() || !m.captured(10).isEmpty()) && range(m, 1); })
            || t.take(u"(?:\\bat )?\\b(half past|quarter past|quarter to) (\\d{1,2})(?: ?([ap])\\.?m\\b\\.?)?(?!\\d)"_s, [&](const M &m) {
                   Clock c; c.h = m.captured(2).toInt();
                   if (c.h < 1 || c.h > 12) return false;
                   if (const QString ap = m.captured(3).toLower(); !ap.isEmpty()) { c.h = c.h % 12 + (ap == u"p" ? 12 : 0); c.exact = true; c.pm = ap == u"p"; c.am = !c.pm; }
                   const QString w = m.captured(1).toLower();
                   at = (settle(c) + (w == u"half past" ? 30 : w == u"quarter past" ? 15 : -15) + 1440) % 1440;
                   return true; })
            || t.take(u"(?:\\b(?:at|from) |@ ?)?(?<![\\d:./-])\\b"_s + HOUR + u"(?: ?o.?clock)?(?![\\w:/%])"_s, [&](const M &m) {
                   const QString all = m.captured(0).trimmed();
                   const bool said = all.startsWith(u"at "_s, Qt::CaseInsensitive) || all.startsWith(u"from "_s, Qt::CaseInsensitive) || all.startsWith(u'@') || all.endsWith(u"clock"_s, Qt::CaseInsensitive);
                   const bool shaped = !m.captured(4).isEmpty() || !m.captured(5).isEmpty() || (!m.captured(2).isEmpty() && m.captured(2).size() == 2) || !m.captured(3).isEmpty();
                   Clock c;
                   if ((!said && !shaped && half < 0) || !clock(m, 1, c)) return false;
                   if (m.captured(5).toLower() == u"midnight" && dated) { at = 0; day = day.addDays(1); return true; } // the end of that day
                   at = settle(c);
                   return true; });
        if (at < 0) at = part;
    }
    if (at < 0 && !allDay && minutes > 0 && minutes < 1440) minutes = 0;

    // What is left is its name
    QString n = t.s.simplified();
    static const QRegularExpression tail(u"(?:^|[ ,;:-]+)(?:on|at|in|from|by|every|the|and|,|-|\u2013)$"_s, QRegularExpression::CaseInsensitiveOption), head(u"^(?:(?:on|at|from|in|by|and)(?= |$)|[,;:\u2013-]) *"_s, QRegularExpression::CaseInsensitiveOption);
    for (qsizetype before = -1; before != n.size();) { before = n.size(); n.remove(tail); n.remove(head); n = n.trimmed(); while (n.endsWith(u',')) n.chop(1); }
    n.replace(u" ,"_s, u","_s);
    if (!called.isEmpty()) n = called;
    else if (!n.isEmpty()) n[0] = n[0].toUpper();
    e.name = n;
    if (!r.every && !repeated && called.isEmpty() && Reader::re(u"\\b(?:birthday|anniversary)$"_s).match(n).hasMatch()) r.every = 'Y';

    // Put together
    if (!lasting.isEmpty()) {
        const int total = lasting.startsWith(u'd') ? lastingCount : lasting.startsWith(u'w') ? 7 * lastingCount : 0;
        if (r.every) { const QDate a = day.isValid() ? day : t.today; r.until = lasting.startsWith(u"mo"_s) ? a.addMonths(lastingCount).addDays(-1) : a.addDays(total - 1); }
        else if (total) days = total;
        else days = int((day.isValid() ? day : chosen).daysTo((day.isValid() ? day : chosen).addMonths(lastingCount)));
    }
    if (!day.isValid()) day = r.every ? t.today : chosen;
    if (r.every) { // the first time that it fits, from that day on
        Event probe = e; probe.date = day; probe.skip.clear();
        if (r.week) while (!(r.week & (1 << (day.dayOfWeek() - 1)))) day = day.addDays(1);
        if (r.nth) for (int i = 0; i < 14; ++i) if (const QDate q = inMonth(day.year(), day.month() + i, r, 1); q.isValid() && q >= day) { day = q; break; }
        if (r.every == 'W' && r.week == 1 << (day.dayOfWeek() - 1)) r.week = 0; // simply every week
        if ((r.every == 'M' && !r.nth && day.day() > 28) || (r.every == 'Y' && day.month() == 2 && day.day() == 29)) r.last = true;
        if (r.until.isValid() && r.until < day) r.until = day;
    }
    e.date = day;
    if (at >= 0) {
        if (at >= 1440) { at -= 1440; e.date = e.date.addDays(1); }
        e.at = at;
        e.length = end >= 0 ? end - at : minutes > 0 ? minutes : 60;
        if (days > 1) e.length = (days - 1) * 1440 + (end >= 0 ? end - at : 60);
        if (e.zone.isEmpty()) e.zone = here.id();
        if (stop.isValid() && days < 2) e.length = std::max(e.length, int(day.daysTo(stop)) * 1440);
    } else { if (stop.isValid()) days = int(day.daysTo(stop)) + 1; e.zone.clear(); e.length = days > 0 ? days : std::max(1, minutes / 1440); }
    out.dated = dated; out.timed = at >= 0;
    e.kind = Reader::re(u"\\b(?:exams?|class(?:es)?|labs?|homework|lectures?|study|course|essay|school|test)\\b"_s).match(n).hasMatch() ? u"study"_s : Reader::re(u"\\b(?:mum|mom|dad|mother|father|dinner|birthday|family|gran|grandma|grandpa|sister|brother|kids|aunt|uncle)\\b"_s).match(n).hasMatch() ? u"fam"_s : u"me"_s;
    return out;
}

// ---- Back to plain words
static QString date(QDate d) { return QString::number(d.day()) + u' ' + MONTH[d.month() - 1] + u' ' + QString::number(d.year()); }
QString repeats(const Rule &r, QDate from) {
    if (!r.odd.isEmpty()) return u"repeats in its own way"_s;
    if (!r.every) return {};
    static const QStringList nths{QString(), u"first"_s, u"second"_s, u"third"_s, u"fourth"_s, u"fifth"_s};
    const auto cap = [](QString s) { s[0] = s[0].toUpper(); return s; };
    QString s = u"every "_s;
    if (r.every == 'W' && r.week == 31 && r.step == 1) s += u"weekday"_s;
    else if (r.every == 'W' && r.week) {
        QStringList l; for (int i = 0; i < 7; ++i) if (r.week & (1 << i)) l << cap(DAY[i]);
        const QString last = l.takeLast();
        s += (r.step == 1 ? QString() : u"%1 weeks on "_s.arg(r.step)) + (l.isEmpty() ? last : l.join(u", "_s) + u" and "_s + last);
    } else {
        const QString u = r.every == 'D' ? u"day"_s : r.every == 'W' ? u"week"_s : r.every == 'M' ? u"month"_s : u"year"_s;
        s += r.step == 1 ? u : u"%1 %2s"_s.arg(r.step).arg(u);
        if (r.nth) s += u" on the "_s + (r.nth < 0 ? u"last"_s : nths.value(r.nth)) + u' ' + cap(DAY[r.day - 1]);
    }
    if (r.until.isValid()) s += u" until "_s + QString::number(r.until.day()) + u' ' + MONTH[r.until.month() - 1] + (r.until.year() == from.year() ? QString() : u' ' + QString::number(r.until.year()));
    if (r.times) s += u", %1 times"_s.arg(r.times);
    return s;
}
QString words(const Event &e, const QTimeZone &here) {
    QString rest;
    if (e.at < 0) rest = e.length > 1 && !e.rule.every ? u" from "_s + date(e.date) + u" to "_s + date(e.date.addDays(e.length - 1)) : u" on "_s + date(e.date);
    else {
        rest = u" on "_s + date(e.date);
        const int end = e.at + e.length;
        rest += e.length == 60 ? u" at "_s + hour(e.at) : e.length < 1440 && e.length > 0 ? u" from %1 to %2"_s.arg(hour(e.at), hour(end)) : u" at %1 for %2 hours"_s.arg(hour(e.at)).arg(std::max(1, e.length / 60));
        if (!e.zone.isEmpty() && e.zone != here.id()) rest += u' ' + zoneName(e.zone) + u" time"_s;
    }
    if (e.rule.every) { QString s = repeats(e.rule, e.date); if (e.rule.until.isValid()) s = s.section(u" until "_s, 0, 0) + u" until "_s + date(e.rule.until); rest += u' ' + s; }
    const Draft d = read(e.name + rest, e.date, e.date, here);
    return (d.event.name == e.name && d.event.date == e.date && d.event.at == e.at && d.event.rule == e.rule && d.event.length == e.length ? e.name : u'\u201c' + QString(e.name).replace(u'\u201c', u'\'').replace(u'\u201d', u'\'').replace(u'"', u'\'') + u'\u201d') + rest;
}

// ---- The file: the kind that every calendar can read
static QString safe(QString s) { return s.replace(u'\\', u"\\\\"_s).replace(u';', u"\\;"_s).replace(u',', u"\\,"_s).replace(u"\r\n"_s, u"\\n"_s).replace(u'\n', u"\\n"_s); }
static QString plain(const QString &s) {
    QString o;
    for (int i = 0; i < s.size(); ++i) if (s[i] == u'\\' && i + 1 < s.size()) { ++i; o += s[i] == u'n' || s[i] == u'N' ? u'\n' : s[i]; } else o += s[i];
    return o;
}
static void line(QByteArray &out, const QString &text) { // at most 75 bytes a line, never cutting a letter in two
    const QByteArray b = text.toUtf8();
    qsizetype at = 0, room = 75;
    while (b.size() - at > room) {
        qsizetype n = room;
        while ((uchar(b[at + n]) & 0xC0) == 0x80) --n;
        out += b.mid(at, n) + "\r\n ";
        at += n; room = 74;
    }
    out += b.mid(at) + "\r\n";
}
static const QHash<QString, QString> KINDS{{u"me"_s, u"Personal"_s}, {u"study"_s, u"Study"_s}, {u"fam"_s, u"Family"_s}};
QByteArray write(const QList<Event> &all) {
    QByteArray o = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//GlOS//Calendar//EN\r\n";
    const QString now = QDateTime::currentDateTimeUtc().toString(u"yyyyMMdd'T'HHmmss'Z'"_s);
    for (const Event &e : all) {
        o += "BEGIN:VEVENT\r\n";
        line(o, u"UID:"_s + safe(e.id));
        line(o, u"DTSTAMP:"_s + now);
        const QTimeZone zone(e.zone);
        const bool utc = e.zone == "UTC";
        const auto stamp = [&](QDate d, int m) { return d.toString(u"yyyyMMdd"_s) + u'T' + QTime(m / 60, m % 60).toString(u"HHmmss"_s) + (utc ? u"Z"_s : QString()); };
        const QString tz = utc || e.zone.isEmpty() ? QString() : e.zone.contains(':') || e.zone.contains(';') || e.zone.contains(',') ? u";TZID=\""_s + QString::fromLatin1(e.zone) + u'"' : u";TZID="_s + QString::fromLatin1(e.zone);
        if (e.at < 0) { line(o, u"DTSTART;VALUE=DATE:"_s + e.date.toString(u"yyyyMMdd"_s)); line(o, u"DTEND;VALUE=DATE:"_s + e.date.addDays(e.length).toString(u"yyyyMMdd"_s)); }
        else { line(o, u"DTSTART"_s + tz + u':' + stamp(e.date, e.at)); line(o, u"DURATION:PT%1M"_s.arg(e.length)); }
        const Rule &r = e.rule;
        if (!r.odd.isEmpty()) line(o, u"RRULE:"_s + r.odd);
        else if (r.every) {
            QString s = u"RRULE:FREQ="_s + (r.every == 'D' ? u"DAILY"_s : r.every == 'W' ? u"WEEKLY"_s : r.every == 'M' ? u"MONTHLY"_s : u"YEARLY"_s);
            if (r.step > 1) s += u";INTERVAL=%1"_s.arg(r.step);
            if (r.week) { QStringList l; for (int i = 0; i < 7; ++i) if (r.week & (1 << i)) l << CODE[i]; s += u";BYDAY="_s + l.join(u','); }
            if (r.nth) s += u";BYDAY=%1%2"_s.arg(r.nth).arg(CODE[r.day - 1]);
            if (r.last) { if (r.every == 'Y') s += u";BYMONTH=%1"_s.arg(e.date.month()); QStringList l; for (int d = 28; d <= std::max(29, e.date.day()); ++d) l << QString::number(d); s += u";BYMONTHDAY="_s + l.join(u',') + u";BYSETPOS=-1"_s; }
            if (r.times) s += u";COUNT=%1"_s.arg(r.times);
            if (r.until.isValid()) s += u";UNTIL="_s + (e.at < 0 ? r.until.toString(u"yyyyMMdd"_s) : e.zone.isEmpty() ? r.until.toString(u"yyyyMMdd'T'235959"_s) : QDateTime(r.until, QTime(23, 59, 59), zone).toUTC().toString(u"yyyyMMdd'T'HHmmss'Z'"_s));
            line(o, s);
        }
        for (const QDate &d : e.skip) line(o, e.at < 0 ? u"EXDATE;VALUE=DATE:"_s + d.toString(u"yyyyMMdd"_s) : u"EXDATE"_s + tz + u':' + stamp(d, e.at));
        line(o, u"SUMMARY:"_s + safe(e.name));
        line(o, u"CATEGORIES:"_s + KINDS.value(e.kind, u"Personal"_s));
        for (const QString &m : e.more) line(o, m);
        o += "END:VEVENT\r\n";
    }
    return o + "END:VCALENDAR\r\n";
}

namespace { struct Stamp { QDate date; int at = -1; QByteArray zone; }; }
static QByteArray zoneFor(QString id) {
    id.remove(u'"');
    if (QTimeZone::isTimeZoneIdAvailable(id.toLatin1()) || (id.startsWith(u"UTC"_s) && QTimeZone(id.toLatin1()).isValid())) return id.toLatin1();
    if (const QByteArray w = QTimeZone::windowsIdToDefaultIanaId(id.toLatin1()); !w.isEmpty()) return w; // as Outlook writes them
    for (const QByteArray &z : QTimeZone::availableTimeZoneIds()) if (z.contains('/') && id.endsWith(QLatin1StringView(z))) return z; // /mozilla.org/2005/Europe/Paris
    return {};
}
static Stamp stampOf(const QString &value, const QString &tz) {
    Stamp s; s.date = QDate::fromString(value.left(8), u"yyyyMMdd"_s);
    if (value.size() >= 13 && value[8] == u'T') { s.at = value.mid(9, 2).toInt() * 60 + value.mid(11, 2).toInt(); if (s.at < 0 || s.at >= 1440) s.at = 0; s.zone = value.endsWith(u'Z') ? QByteArray("UTC") : tz.isEmpty() ? QByteArray() : zoneFor(tz); }
    return s;
}
static QDateTime moment(const Stamp &s) { const QTimeZone z = s.zone.isEmpty() ? QTimeZone::utc() : QTimeZone(s.zone); return QDateTime(s.date, QTime(std::max(0, s.at) / 60, std::max(0, s.at) % 60), z); }
static bool rule(const QString &text, Event &e, Stamp &until) {
    Rule r;
    QHash<QString, QString> p;
    for (const QString &x : text.toUpper().split(u';', Qt::SkipEmptyParts)) p[x.section(u'=', 0, 0).trimmed()] = x.section(u'=', 1).trimmed();
    const QString f = p.take(u"FREQ"_s);
    r.every = f == u"DAILY" ? 'D' : f == u"WEEKLY" ? 'W' : f == u"MONTHLY" ? 'M' : f == u"YEARLY" ? 'Y' : 0;
    p.remove(u"WKST"_s);
    if (p.contains(u"INTERVAL"_s)) r.step = std::clamp(p.take(u"INTERVAL"_s).toInt(), 1, 999);
    if (p.contains(u"COUNT"_s)) r.times = std::max(1, p.take(u"COUNT"_s).toInt());
    if (p.contains(u"UNTIL"_s)) until = stampOf(p.take(u"UNTIL"_s), {});
    const QString pos = p.take(u"BYSETPOS"_s), mday = p.take(u"BYMONTHDAY"_s), mon = p.take(u"BYMONTH"_s), by = p.take(u"BYDAY"_s);
    bool ok = r.every && p.isEmpty();
    if (!mon.isEmpty()) ok = ok && r.every == 'Y' && mon.toInt() == e.date.month();
    if (!pos.isEmpty()) { ok = ok && pos == u"-1" && mday.startsWith(u"28,"_s) && by.isEmpty() && mday.section(u',', -1).toInt() == e.date.day(); r.last = true; }
    else if (!mday.isEmpty()) ok = ok && (r.every == 'M' || r.every == 'Y') && mday.toInt() == e.date.day();
    if (!by.isEmpty()) {
        const QStringList l = by.split(u',');
        if (r.every == 'W') { for (const QString &d : l) { const int i = CODE.indexOf(d); if (i < 0) ok = false; else r.week |= 1 << i; } if (r.week == 1 << (e.date.dayOfWeek() - 1)) r.week = 0; }
        else if (r.every == 'M' && l.size() == 1 && by.size() > 2) { r.day = CODE.indexOf(by.right(2)) + 1; r.nth = by.chopped(2).toInt(); ok = ok && r.day > 0 && r.nth >= -1 && r.nth <= 5 && r.nth != 0; }
        else if (r.every == 'D' && l.size() == 5 && r.step == 1 && !by.contains(u'S')) { r.every = 'W'; r.week = 31; }
        else ok = false;
    }
    if (!ok) { r = {}; r.odd = text; }
    e.rule = r;
    return ok;
}
bool parse(const QByteArray &text, QList<Event> &all, int *odd, int *lost) {
    QStringList lines;
    for (QString l : QString::fromUtf8(text).split(u'\n')) {
        if (l.endsWith(u'\r')) l.chop(1);
        if ((l.startsWith(u' ') || l.startsWith(u'\t')) && !lines.isEmpty()) lines.last() += l.mid(1); else lines << l;
    }
    if (!text.contains("BEGIN:VCALENDAR")) return false;
    struct Raw { Event e; Stamp start, end, until, instead; bool ended = false, gone = false, hasInstead = false; int length = -1; QString rule; QList<Stamp> skip; };
    QList<Raw> raws;
    Raw now; int deep = 0; bool in = false;
    static const QRegularExpression params(u";([^=;:]+)=(\"[^\"]*\"|[^;:]*)"_s), lasts(u"^\\+?P(?:(\\d+)W)?(?:(\\d+)D)?(?:T(?:(\\d+)H)?(?:(\\d+)M)?(?:\\d+S)?)?$"_s);
    for (const QString &l : std::as_const(lines)) {
        if (!in) { if (l.trimmed().compare(u"BEGIN:VEVENT"_s, Qt::CaseInsensitive) == 0) { in = true; now = {}; deep = 0; } continue; }
        if (deep || (l.startsWith(u"BEGIN:"_s, Qt::CaseInsensitive))) { deep += l.startsWith(u"BEGIN:"_s, Qt::CaseInsensitive) ? 1 : l.startsWith(u"END:"_s, Qt::CaseInsensitive) ? -1 : 0; now.e.more << l; continue; }
        if (l.trimmed().compare(u"END:VEVENT"_s, Qt::CaseInsensitive) == 0) { in = false; if (now.start.date.isValid()) raws << now; else if (lost) ++*lost; continue; }
        qsizetype colon = -1; bool quote = false;
        for (qsizetype i = 0; i < l.size(); ++i) { if (l[i] == u'"') quote = !quote; else if (l[i] == u':' && !quote) { colon = i; break; } }
        if (colon < 0) { if (!l.trimmed().isEmpty()) now.e.more << l; continue; }
        const QString head = l.left(colon), v = l.mid(colon + 1), k = head.section(u';', 0, 0).toUpper();
        QString tz; for (auto it = params.globalMatch(head); it.hasNext();) { const auto m = it.next(); if (m.captured(1).compare(u"TZID"_s, Qt::CaseInsensitive) == 0) tz = m.captured(2); }
        if (k == u"UID") now.e.id = plain(v);
        else if (k == u"SUMMARY") now.e.name = plain(v).simplified();
        else if (k == u"DTSTART") now.start = stampOf(v, tz);
        else if (k == u"DTEND") { now.end = stampOf(v, tz); now.ended = now.end.date.isValid(); }
        else if (k == u"DURATION") { const auto m = lasts.match(v); if (m.hasMatch()) now.length = ((m.captured(1).toInt() * 7 + m.captured(2).toInt()) * 24 + m.captured(3).toInt()) * 60 + m.captured(4).toInt(); }
        else if (k == u"RRULE") now.rule = v;
        else if (k == u"EXDATE") { for (const QString &x : v.split(u',')) now.skip << stampOf(x, tz); }
        else if (k == u"RECURRENCE-ID") { now.instead = stampOf(v, tz); now.hasInstead = true; }
        else if (k == u"CATEGORIES") { for (auto it = KINDS.cbegin(); it != KINDS.cend(); ++it) if (v.compare(it.value(), Qt::CaseInsensitive) == 0) now.e.kind = it.key(); }
        else if (k == u"STATUS" && v.compare(u"CANCELLED"_s, Qt::CaseInsensitive) == 0) now.gone = true;
        else if (k != u"DTSTAMP" && !l.trimmed().isEmpty()) now.e.more << l;
    }
    if (in && lost) ++*lost; // it stops in the middle of one
    const auto ownDate = [](const Stamp &s, const Event &e) { return s.at < 0 || e.at < 0 || s.zone == e.zone || s.zone.isEmpty() || e.zone.isEmpty() ? s.date : moment(s).toTimeZone(QTimeZone(e.zone)).date(); };
    QHash<QString, int> first;
    QSet<QString> used; for (const Event &e : std::as_const(all)) used << e.id;
    for (Raw &w : raws) {
        Event &e = w.e;
        e.date = w.start.date; e.at = w.start.at; e.zone = w.start.zone;
        if (e.at < 0) e.length = std::max<int>(1, w.length > 0 ? w.length / 1440 : w.ended ? int(e.date.daysTo(w.end.date)) : 1);
        else { if (w.ended && w.end.zone.isEmpty() && !e.zone.isEmpty()) w.end.zone = e.zone; e.length = w.length >= 0 ? w.length : w.ended ? int(std::max<qint64>(0, moment(w.start).secsTo(moment(w.end)) / 60)) : 60; }
        if (e.name.isEmpty()) e.name = u"No name"_s;
        if (!w.rule.isEmpty() && !w.hasInstead) { if (!rule(w.rule, e, w.until) && odd) ++*odd; if (w.until.date.isValid() && e.rule.every) e.rule.until = ownDate(w.until, e); }
        for (const Stamp &s : std::as_const(w.skip)) if (s.date.isValid()) e.skip << ownDate(s, e);
        if (e.id.isEmpty()) e.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
        if (!w.hasInstead) { while (used.contains(e.id)) e.id += u"-2"_s; used << e.id; }
    }
    const qsizetype from = all.size();
    for (const Raw &w : std::as_const(raws)) if (!w.hasInstead && !w.gone) { first[w.e.id] = int(all.size()); all << w.e; }
    // A changed one of many becomes an event of its own, and the many leave that day out.
    for (Raw &w : raws) if (w.hasInstead) {
        if (const auto i = first.constFind(w.e.id); i != first.cend()) if (const QDate d = ownDate(w.instead, all[*i]); !all[*i].skip.contains(d)) all[*i].skip << d;
        if (w.gone) continue;
        w.e.id += u'-' + w.instead.date.toString(u"yyyyMMdd"_s);
        while (used.contains(w.e.id)) w.e.id += u"-2"_s;
        used << w.e.id; all << w.e;
    }
    Q_UNUSED(from);
    return true;
}

// ---- Days that everybody knows
QHash<QDate, QString> holidays(int y) {
    const int a = y % 19, b = y / 100, c = y % 100, d = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30, e = (32 + 2 * (b % 4) + 2 * (c / 4) - d - c % 4) % 7, m = (a + 11 * d + 22 * e) / 451;
    const QDate easter(y, (d + e - 7 * m + 114) / 31, (d + e - 7 * m + 114) % 31 + 1);
    return {{QDate(y, 1, 1), u"New Year"_s}, {easter, u"Easter"_s}, {QDate(y, 10, 31), u"Halloween"_s}, {QDate(y, 12, 25), u"Christmas"_s}};
}
}
