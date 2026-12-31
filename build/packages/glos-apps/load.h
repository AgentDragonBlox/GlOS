#pragma once
#include "probe.h"
#include <QElapsedTimer>
#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QThread>
#include <QTimer>
#include <QVariantMap>
#include <qqmlregistration.h>

// Everything that System monitor shows, read once a second on a thread of its own.
class Reads : public QObject {
    Q_OBJECT
public:
    void start();
    void look();
    void want(const QString &part) { m_part = part; look(); }
signals:
    void ready(const QVariantMap &now, const QVariantList &rows, const QHash<QString, QList<QPair<int, qulonglong>>> &who);

private:
    QList<Probe::Window> windows() const;
    Probe::Reader m_reader;
    Probe::Apps m_apps;
    Probe::Reading m_was;
    QHash<int, Probe::Process> m_before;
    QHash<QString, QHash<QString, double>> m_calm; // each app's numbers, evened out a little
    QElapsedTimer m_clock;
    QTimer *m_timer = nullptr;
    QVariantMap m_about; // part → what is inside, [{ name, tell }]
    QString m_part = QStringLiteral("cpu"), m_last;
    int m_round = 0;
};
class Load : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString part MEMBER m_part WRITE setPart NOTIFY partChanged)
    Q_PROPERTY(bool paused MEMBER m_paused NOTIFY pausedChanged)
    Q_PROPERTY(QVariantMap now MEMBER m_now NOTIFY fresh)
    Q_PROPERTY(QVariantList rows MEMBER m_rows NOTIFY fresh) // { id, name, icon, does, file, windows, cpu, mem, gpu, card, disk, net }
public:
    explicit Load(QObject *parent = nullptr);
    ~Load() override;
    void setPart(const QString &part);
    // The last minute of a part, or of "gpu:" and the place of one card, as a line for a box this large. One step sticks out on the right, to slide in.
    Q_INVOKABLE QString wave(const QString &part, qreal width, qreal height, qreal top) const;
    Q_INVOKABLE qreal most(const QString &part) const;
    Q_INVOKABLE bool shut(const QString &id, bool atOnce); // asks an app to close; at once: it is not asked
    Q_INVOKABLE void show(const QString &id) const;

signals:
    void partChanged();
    void pausedChanged();
    void fresh();
    void wanted(const QString &part);

private:
    void take(const QVariantMap &now, const QVariantList &rows, const QHash<QString, QList<QPair<int, qulonglong>>> &who);
    QThread m_thread;
    QString m_part = QStringLiteral("cpu");
    bool m_paused = false;
    QVariantMap m_now;
    QVariantList m_rows;
    QHash<QString, QList<double>> m_past;
    QHash<QString, QList<QPair<int, qulonglong>>> m_who;
};

// This app's own window. A Wayland window cannot raise itself, so it asks the desktop.
class Own : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    Q_INVOKABLE void toFront() const;
};

// Pictures of apps, by the name in their .desktop file: image://app/firefox
class AppArt : public QQuickImageProvider {
public:
    AppArt() : QQuickImageProvider(Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &wanted) override;
};
