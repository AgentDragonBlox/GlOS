#pragma once
#include <QDBusAbstractAdaptor>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusUnixFileDescriptor>
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QTimer>
#include <QVariant>
#include <QWindow>

// When another app wants a file, or a place to save one, the desktop portal asks here, and Files does the choosing.
// The words of this interface are the portal's own: org.freedesktop.impl.portal.FileChooser.
class Picker : public QObject, protected QDBusContext {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
public:
    explicit Picker(QQmlApplicationEngine *engine);
    bool start();

    struct Filter { QString name; QStringList looks; }; // "*.png" or "image/png"
    static QList<Filter> filtersOf(const QVariant &said);
    static QString pathOf(const QVariant &said); // a path as bytes, with a zero at the end
    static QString plain(QString label); // "_Open" is "Open"

public slots:
    uint OpenFile(const QDBusObjectPath &handle, const QString &app, const QString &parent, const QString &title, const QVariantMap &options, QVariantMap &results);
    uint SaveFile(const QDBusObjectPath &handle, const QString &app, const QString &parent, const QString &title, const QVariantMap &options, QVariantMap &results);
    uint SaveFiles(const QDBusObjectPath &handle, const QString &app, const QString &parent, const QString &title, const QVariantMap &options, QVariantMap &results);

    void rest(bool on); // whether nobody needs it now

private slots:
    void answered(const QVariant &paths, int filter);

private:
    uint ask(const QDBusObjectPath &handle, const QVariantMap &wanted, const QVariantMap &options);
    struct Asked { QDBusMessage call; QDBusObjectPath handle; QVariantMap options; QPointer<QWindow> window; };
    void reply(const Asked &a, uint code, const QVariantMap &results);
    QQmlApplicationEngine *m_engine;
    QList<Asked> m_open;
    QTimer m_idle;
};

// When another app wants to print, it gives its pages here, and the Print window of GlOS does the rest. An app asks twice: first how
// the pages should be, which is answered at once, and then with the pages. The words are the portal's own again.
class PrintDoor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Print")
public:
    PrintDoor(Picker *picker, QQmlApplicationEngine *engine) : QDBusAbstractAdaptor(picker), m_picker(picker), m_engine(engine) {}
public slots:
    uint PreparePrint(const QDBusObjectPath &handle, const QString &app, const QString &parent, const QString &title, const QVariantMap &settings, const QVariantMap &page, const QVariantMap &options, QVariantMap &results);
    uint Print(const QDBusObjectPath &handle, const QString &app, const QString &parent, const QString &title, const QDBusUnixFileDescriptor &pages, const QVariantMap &options, const QDBusMessage &call, QVariantMap &results);
private slots:
    void finished(bool sent);
private:
    struct Asked { QDBusMessage call; QString handle, file; QPointer<QWindow> window; };
    Picker *m_picker;
    QQmlApplicationEngine *m_engine;
    QList<Asked> m_open;
};

// Lets the app that asked take its question back.
class PickerHandle : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
public:
    using QObject::QObject;
public slots:
    void Close() { emit closed(); }
signals:
    void closed();
};
