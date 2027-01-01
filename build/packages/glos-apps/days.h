#pragma once
#include <QDateTime>
#include <QHash>
#include <QList>
#include <QString>
#include <QTimeZone>

// The calendar's thinking: events, how they repeat, the file they are kept in, and events typed in plain words.
namespace Days {
struct Rule {
    char every = 0; // 0, 'D', 'W', 'M' or 'Y'
    int step = 1;
    int week = 0; // for weeks: which days, Monday is 1, Tuesday 2, Wednesday 4 …
    int nth = 0, day = 0; // for months: the nth (or last, −1) weekday
    bool last = false; // the last day a shorter month has, where the day itself is missing
    int times = 0; // 0: goes on
    QDate until;
    QString odd; // a rule from elsewhere that we can't follow; kept as it is
    bool operator==(const Rule &) const = default;
};
struct Event {
    QString id, name, kind = QStringLiteral("me");
    QDate date; // in its own time zone
    int at = -1; // minutes after midnight; −1 lasts all day
    int length = 1; // minutes, or days when it lasts all day
    QByteArray zone; // empty: wherever you are
    Rule rule;
    QList<QDate> skip;
    QStringList more; // whatever else the file said about it
    bool operator==(const Event &) const = default;
};
struct Turn { // one time that an event happens
    int event = 0;
    QDate own; // its date in its own time zone
    QDate first, last; // where we are
    int at = -1, length = 0;
};

QList<Turn> between(const QList<Event> &all, QDate from, QDate to, const QTimeZone &here);
bool happens(const Event &e, QDate day); // in its own time zone

struct Draft { Event event; bool dated = false, timed = false; };
Draft read(const QString &text, QDate today, QDate chosen, const QTimeZone &here, bool monthFirst = false);
extern bool twelve; // 3:30 PM instead of 15:30
QString hour(int minute); // since midnight
QString words(const Event &e, const QTimeZone &here); // the other way round: read() gives the same event back
QString repeats(const Rule &r, QDate from); // "every Monday until 3 March"
QString zoneName(const QByteArray &zone); // "New York"

QByteArray write(const QList<Event> &all);
bool parse(const QByteArray &text, QList<Event> &all, int *odd = nullptr, int *lost = nullptr); // lost: how many could not be read at all
QHash<QDate, QString> holidays(int year); // the few that need no country
}
