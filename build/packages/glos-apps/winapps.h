#pragma once
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <qqmlregistration.h>

// Opening a Windows program: what it is, and the talk with glos-windows, which does the work.
class WinApps : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString file READ file CONSTANT)
    Q_PROPERTY(QStringList opening READ opening CONSTANT) // only to say that something is coming: its name and picture
    Q_PROPERTY(QStringList waiting READ waiting CONSTANT) // one from the start menu that cannot go on without WebView2: its name, picture, place and number
public:
    explicit WinApps(QObject *parent = nullptr);
    QString file() const;
    QStringList opening() const;
    QStringList waiting() const;
    // { what: app, setup, old, arm or none, name, maker, icon, id, here, trusted, menu, own, store, never }
    Q_INVOKABLE QVariantMap look(const QString &path) const;
    // Goes on when this window is closed.
    Q_INVOKABLE void go(const QString &how, const QString &id, const QString &path, const QString &name, bool close = false, bool plain = false); // close: ends the app first if it is open. plain: without WebView2
    Q_INVOKABLE void leave(const QString &id) const; // this one is to do without
    Q_INVOKABLE void fetch(); // WebView2, from Microsoft
    Q_INVOKABLE void start(const QString &id, const QString &number, bool plain) const;
    Q_INVOKABLE void keep(const QString &id, const QString &path, const QString &name);
    Q_INVOKABLE void drop(const QString &id) const;
    Q_INVOKABLE void trust(const QString &path) const; // not asked about again, until the file changes
    Q_INVOKABLE void launch(const QString &entry) const;
    Q_INVOKABLE void open(const QString &app) const; // one that is installed for everybody
    Q_INVOKABLE bool store(const QString &name) const;
    Q_INVOKABLE bool prepared() const;

    static bool vulkan(); // is there a graphics card that DXVK can use
    static int link(const QString &c, const QString &file, const QString &png); // says the name of the program of a shortcut, and saves its picture
    static int saveIcon(const QString &from, const QString &to);

signals:
    void started();
    void busy(); // the app is open, so its installer did not start
    void came(const QString &entry, const QString &name);
    void shown();
    void wants(bool later); // it shows web pages with WebView2, which is not here. later: it is installed already
    void fetched(int percent);
    void ended(int code, int seconds); // one program, not all that it started
    void finished(bool nothing, const QString &wrong);

private:
    void hear();
    void run(const QStringList &how);
    QString m_log;
    qint64 m_heard = 0;
    qint64 m_pid = 0;
    bool m_nothing = false, m_started = false;
    QTimer m_look;
};
