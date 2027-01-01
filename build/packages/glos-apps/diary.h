#pragma once
#include "days.h"
#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <functional>
#include <qqmlregistration.h>

// The events, kept in one file on this computer. Days are numbers here: how many since 1970.
class Diary : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(int today READ today NOTIFY clock)
    Q_PROPERTY(int minute READ minute NOTIFY clock)
    Q_PROPERTY(QString country MEMBER m_country NOTIFY changed) // whose holidays: "gb", or empty for the country the clock is set to
    Q_PROPERTY(bool twelve READ twelve WRITE setTwelve NOTIFY changed) // 3:30 PM instead of 15:30
    Q_PROPERTY(QString trouble READ trouble NOTIFY changed) // why the last change could not be kept
public:
    explicit Diary(QObject *parent = nullptr);
    int today() const { return m_today; }
    int minute() const { return m_minute; }
    static bool twelve() { return Days::twelve; }
    void setTwelve(bool on) { if (on != Days::twelve) { Days::twelve = on; emit changed(); } }
    QString trouble() const { return m_trouble; }

    Q_INVOKABLE static int day(int year, int month, int day); // months count from 1; day 0 is the last of the month before
    Q_INVOKABLE static QVariantMap parts(int day); // { y, m, d, w }, Sunday is 0
    // Everything from one day to another: { key, name, kind, from, to, at, length, fixed }
    Q_INVOKABLE QVariantList between(int from, int to) const;
    Q_INVOKABLE static QVariantList countries(); // { code, name }
    Q_INVOKABLE static QString countryHere();
    Q_INVOKABLE QVariantMap read(const QString &text, int chosen) const;
    Q_INVOKABLE QVariantMap about(const QString &key) const; // {} when it is gone
    Q_INVOKABLE QString words(const QString &key, bool all) const;
    Q_INVOKABLE QString add(const QString &text, int chosen, const QString &kind);
    Q_INVOKABLE QString change(const QString &key, const QString &text, const QString &kind, bool all);
    Q_INVOKABLE void setKind(const QString &key, const QString &kind);
    Q_INVOKABLE void remove(const QString &key, const QString &which); // "one", "later" or "all"
    Q_INVOKABLE QString undo();
    Q_INVOKABLE QVariantMap look(const QString &path) const; // what a calendar file holds: { count, name }
    Q_INVOKABLE QString bring(const QString &path); // takes its events in
    Q_INVOKABLE QString copy() const; // into Documents; the name of the copy

signals:
    void changed();
    void clock();

private:
    void load();
    bool alter(const std::function<void()> &how);
    int find(const QString &id) const;
    QVariantMap tell(const Days::Turn &t) const;
    void tick();
    QString m_file, m_trouble, m_country;
    QList<Days::Event> m_all;
    QHash<QString, Days::Event> m_before; // for undo; an event without a date was not there
    QStringList m_order;
    QByteArray m_aside; // the damaged file that was put aside already
    QTimeZone m_here;
    QFileSystemWatcher m_watch;
    QTimer m_timer;
    int m_today = 0, m_minute = 0;
};
