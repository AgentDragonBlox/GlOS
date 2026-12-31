#include "diary.h"
#include "feasts.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QLockFile>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>

using namespace Qt::StringLiterals;
using namespace Days;
static const QDate ZERO(1970, 1, 1);
static int num(QDate d) { return int(ZERO.daysTo(d)); }
static QDate date(int n) { return ZERO.addDays(n); }
// A computer without a time zone goes by UTC.
static QTimeZone zoneHere() { const QByteArray id = QTimeZone::systemTimeZoneId(); return id.isEmpty() || !QTimeZone::isTimeZoneIdAvailable(id) ? QTimeZone("UTC") : QTimeZone(id); }
static QString id(const QString &key) { return key.left(key.lastIndexOf(u'@')); }
static QDate own(const QString &key) { return date(key.mid(key.lastIndexOf(u'@') + 1).toInt()); }

Diary::Diary(QObject *parent) : QObject(parent), m_here(zoneHere()) {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/glos"_s;
    QDir().mkpath(dir);
    m_file = dir + u"/calendar.ics"_s;
    load();
    // Another window, or a copy put back by hand
    m_watch.addPath(dir);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { const auto was = m_all; load(); if (m_all != was) emit changed(); });
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &Diary::tick);
    tick();
}
void Diary::tick() {
    const QTimeZone here = zoneHere();
    const bool moved = here != m_here;
    m_here = here;
    const QDateTime now = QDateTime::currentDateTime();
    m_today = num(now.date()); m_minute = now.time().hour() * 60 + now.time().minute();
    emit clock();
    if (moved) emit changed();
    m_timer.start(60000 - now.time().msecsSinceStartOfDay() % 60000 + 20);
}
int Diary::day(int y, int m, int d) { return num(QDate(y + (m > 0 ? (m - 1) / 12 : (m - 12) / 12), ((m - 1) % 12 + 12) % 12 + 1, 1).addDays(d - 1)); }
QVariantMap Diary::parts(int n) { const QDate d = date(n); return {{u"y"_s, d.year()}, {u"m"_s, d.month()}, {u"d"_s, d.day()}, {u"w"_s, d.dayOfWeek() % 7}}; }

// ---- The file
void Diary::load() {
    QFile f(m_file);
    if (!f.exists()) { m_all.clear(); return; }
    if (!f.open(QIODevice::ReadOnly)) return;
    const QByteArray text = f.readAll();
    f.close();
    QList<Event> all; int lost = 0;
    if (parse(text, all, nullptr, &lost) && !lost && text.trimmed().endsWith("END:VCALENDAR")) { m_all = all; return; }
    // Something in it can't be read. It is put aside whole, so the next save can't lose anything for good.
    m_all = all;
    const QByteArray mark = QCryptographicHash::hash(text, QCryptographicHash::Md5);
    if (mark == m_aside) return;
    QString aside = m_file.chopped(4) + u" as it was.ics"_s;
    for (int i = 2; QFile::exists(aside); ++i) aside = m_file.chopped(4) + u" as it was %1.ics"_s.arg(i);
    if (QFile::copy(m_file, aside)) m_aside = mark;
    m_trouble = u"Part of the calendar could not be read. The old one is kept as “%1”."_s.arg(QFileInfo(aside).fileName());
}
bool Diary::alter(const std::function<void()> &how) {
    QLockFile lock(m_file + u".lock"_s);
    if (!lock.tryLock(3000)) { m_trouble = u"Another window is busy with the calendar. Try again."_s; emit changed(); return false; }
    m_trouble.clear();
    load(); // what another window may have added
    const QList<Event> was = m_all;
    how();
    m_before.clear(); m_order.clear();
    QHash<QString, Event> now; for (const Event &e : std::as_const(m_all)) now[e.id] = e;
    for (const Event &e : was) if (const auto i = now.constFind(e.id); i == now.cend() || *i != e) { m_before[e.id] = e; m_order << e.id; }
    for (const Event &e : was) now.remove(e.id);
    for (auto i = now.cbegin(); i != now.cend(); ++i) { Event none; none.id = i.key(); m_before[i.key()] = none; m_order << i.key(); }
    QSaveFile f(m_file);
    const QByteArray text = write(m_all);
    const bool ok = f.open(QIODevice::WriteOnly) && f.write(text) == text.size() && f.commit();
    if (!ok) { m_all = was; m_before.clear(); m_trouble = u"That could not be saved. The disk may be full."_s; }
    emit changed();
    return ok;
}
int Diary::find(const QString &id) const { for (int i = 0; i < m_all.size(); ++i) if (m_all[i].id == id) return i; return -1; }

// ---- Looking
QVariantList Diary::countries() { return Feasts::countries(); }
QString Diary::countryHere() { return Feasts::here(); }
QVariantMap Diary::tell(const Turn &t) const {
    const Event &e = m_all[t.event];
    return {{u"key"_s, e.id + u'@' + QString::number(num(t.own))}, {u"id"_s, e.id}, {u"name"_s, e.name}, {u"kind"_s, e.kind}, {u"from"_s, num(t.first)}, {u"to"_s, num(t.last)}, {u"at"_s, t.at}, {u"length"_s, t.length}, {u"fixed"_s, false}, {u"repeats"_s, e.rule.every != 0}};
}
QVariantList Diary::between(int from, int to) const {
    QVariantList out;
    for (int y = date(from).year(); y <= date(to).year(); ++y) {
        int count = 0;
        for (const auto &[day, name] : Feasts::of(m_country, y)) if (const int n = num(day), nth = count++; n >= from && n <= to) out << QVariantMap{{u"key"_s, u"holiday@%1.%2"_s.arg(n).arg(nth)}, {u"id"_s, u"holiday-%1"_s.arg(name)}, {u"name"_s, name}, {u"kind"_s, u"hol"_s}, {u"from"_s, n}, {u"to"_s, n}, {u"at"_s, -1}, {u"length"_s, 0}, {u"fixed"_s, true}, {u"repeats"_s, false}};
    }
    for (const Turn &t : Days::between(m_all, date(from), date(to), m_here)) out << tell(t);
    std::stable_sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) { const auto p = a.toMap(), q = b.toMap(); return std::pair(p[u"from"_s].toInt(), p[u"at"_s].toInt()) < std::pair(q[u"from"_s].toInt(), q[u"at"_s].toInt()); });
    return out;
}
static QString hour(int m) { return u"%1:%2"_s.arg(m / 60 % 24, 2, 10, QChar(u'0')).arg(m % 60, 2, 10, QChar(u'0')); }
static QString named(QDate d, int year) { return QLocale(QLocale::English).toString(d, d.year() == year ? u"dddd d MMMM"_s : u"dddd d MMMM yyyy"_s); }
static QString when(const Turn &t, const Event &e, int year, const QTimeZone &here) {
    QString s = t.at < 0 && t.last > t.first ? QLocale(QLocale::English).toString(t.first, u"d MMMM"_s) + u" to "_s + QLocale(QLocale::English).toString(t.last, t.last.year() == year ? u"d MMMM"_s : u"d MMMM yyyy"_s) : named(t.first, year);
    if (t.at < 0) { if (t.last == t.first) s += u", all day"_s; }
    else {
        s += u", "_s + hour(t.at);
        if (t.length >= 1440) s += u" to "_s + named(t.last, year) + u", "_s + hour(t.at + t.length);
        else if (t.length > 0 && t.length != 60) s += u" to "_s + hour(t.at + t.length);
        if (!e.zone.isEmpty() && e.zone != here.id()) s += u", %1 in %2"_s.arg(hour(e.at), zoneName(e.zone));
    }
    if (const QString r = repeats(e.rule, e.date); !r.isEmpty()) s += u", "_s + r;
    return s;
}
QVariantMap Diary::read(const QString &text, int chosen) const {
    const Draft d = Days::read(text, date(m_today), date(chosen), m_here, QLocale::system().dateFormat(QLocale::ShortFormat).startsWith(u'M'));
    const auto t = Days::between({d.event}, d.event.date.addDays(-2), d.event.date.addDays(2), m_here);
    if (t.isEmpty()) return {{u"name"_s, d.event.name}, {u"kind"_s, d.event.kind}, {u"from"_s, chosen}, {u"to"_s, chosen}, {u"at"_s, -1}, {u"when"_s, QString()}};
    return {{u"name"_s, d.event.name}, {u"kind"_s, d.event.kind}, {u"from"_s, num(t[0].first)}, {u"to"_s, num(t[0].last)}, {u"at"_s, t[0].at}, {u"when"_s, when(t[0], d.event, date(m_today).year(), m_here)}};
}
QVariantMap Diary::about(const QString &key) const {
    const int i = find(id(key));
    if (i < 0) return {};
    const QDate o = own(key);
    for (const Turn &t : Days::between({m_all[i]}, o.addDays(-2), o.addDays(2), m_here)) if (t.own == o) {
        Turn u = t; u.event = i;
        QVariantMap m = tell(u);
        m[u"when"_s] = when(t, m_all[i], date(m_today).year(), m_here);
        for (const QString &x : m_all[i].more) if (x.startsWith(u"LOCATION"_s)) m[u"when"_s] = m[u"when"_s].toString() + u", "_s + x.section(u':', 1).replace(u"\\,"_s, u","_s).replace(u"\\n"_s, u" "_s);
        return m;
    }
    return {};
}
QString Diary::words(const QString &key, bool all) const {
    const int i = find(id(key));
    if (i < 0) return {};
    Event e = m_all[i];
    if (!all) { e.date = own(key); e.rule = {}; }
    return Days::words(e, m_here);
}

// ---- Changing
QString Diary::add(const QString &text, int chosen, const QString &kind) {
    Event e = Days::read(text, date(m_today), date(chosen), m_here, QLocale::system().dateFormat(QLocale::ShortFormat).startsWith(u'M')).event;
    if (e.name.isEmpty()) return {};
    e.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    if (!kind.isEmpty()) e.kind = kind;
    return alter([&] { m_all << e; }) ? e.id + u'@' + QString::number(num(e.date)) : QString();
}
QString Diary::change(const QString &key, const QString &text, const QString &kind, bool all) {
    const Event n = Days::read(text, date(m_today), own(key), m_here, QLocale::system().dateFormat(QLocale::ShortFormat).startsWith(u'M')).event;
    if (n.name.isEmpty()) return {};
    QString back;
    const bool ok = alter([&] {
        const int i = find(id(key));
        if (i < 0) return;
        Event &e = m_all[i];
        const auto put = [&](Event &x) { x.name = n.name; x.kind = kind.isEmpty() ? x.kind : kind; x.date = n.date; x.at = n.at; x.length = n.length; x.zone = n.zone; };
        if (e.rule.every && !all) {
            Event one = e;
            one.id = QUuid::createUuid().toString(QUuid::WithoutBraces); one.rule = {}; one.skip.clear();
            e.skip << own(key);
            put(one); one.rule = n.rule;
            back = one.id + u'@' + QString::number(num(one.date));
            m_all << one;
        } else {
            put(e);
            if (e.rule.odd.isEmpty()) e.rule = n.rule;
            if (!e.rule.every && e.rule.odd.isEmpty()) e.skip.clear();
            back = e.id + u'@' + QString::number(num(e.date));
        }
    });
    return ok ? back : QString();
}
void Diary::setKind(const QString &key, const QString &kind) { alter([&] { if (const int i = find(id(key)); i >= 0) m_all[i].kind = kind; }); }
void Diary::remove(const QString &key, const QString &which) {
    alter([&] {
        const int i = find(id(key));
        if (i < 0) return;
        Event &e = m_all[i];
        if (which == u"all" || !e.rule.every || (which == u"later" && own(key) <= e.date)) { m_all.removeAt(i); return; }
        if (which == u"one") e.skip << own(key);
        else { e.rule.until = own(key).addDays(-1); e.rule.times = 0; }
        // Nothing left of it
        if (Days::between({e}, e.date.addDays(-2), e.date.addYears(which == u"later" ? 100 : 5), m_here).isEmpty()) m_all.removeAt(i);
    });
}
QString Diary::undo() {
    const auto before = m_before; const auto order = m_order;
    if (before.isEmpty()) return {};
    QString back;
    alter([&] {
        for (const QString &k : order) {
            const Event e = before[k]; const int i = find(k);
            if (!e.date.isValid()) { if (i >= 0) m_all.removeAt(i); }
            else { if (i >= 0) m_all[i] = e; else m_all << e; back = k + u'@' + QString::number(num(e.date)); }
        }
    });
    return back;
}

// ---- Files from elsewhere
QVariantMap Diary::look(const QString &path) const {
    QFile f(path); QList<Event> all;
    if (!f.open(QIODevice::ReadOnly) || f.size() > 50'000'000 || !parse(f.readAll(), all)) return {{u"count"_s, 0}, {u"name"_s, QFileInfo(path).fileName()}};
    int fresh = 0; for (const Event &e : std::as_const(all)) if (find(e.id) < 0) ++fresh;
    return {{u"count"_s, int(all.size())}, {u"fresh"_s, fresh}, {u"name"_s, QFileInfo(path).fileName()}, {u"first"_s, all.isEmpty() ? QString() : all[0].name}};
}
QString Diary::bring(const QString &path) {
    QFile f(path); QList<Event> all;
    if (!f.open(QIODevice::ReadOnly) || !parse(f.readAll(), all) || all.isEmpty()) return {};
    const bool ok = alter([&] { for (const Event &e : std::as_const(all)) if (const int i = find(e.id); i >= 0) m_all[i] = e; else m_all << e; });
    return ok ? all[0].id + u'@' + QString::number(num(all[0].date)) : QString();
}
QString Diary::copy() const {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation), base = dir + u"/Calendar "_s + date(m_today).toString(Qt::ISODate);
    QDir().mkpath(dir);
    QString to = base + u".ics"_s;
    for (int i = 2; QFile::exists(to); ++i) to = base + u" %1.ics"_s.arg(i);
    QFile f(to); const QByteArray text = write(m_all);
    return f.open(QIODevice::WriteOnly | QIODevice::NewOnly) && f.write(text) == text.size() ? QFileInfo(to).fileName() : QString();
}
