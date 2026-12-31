#pragma once

#include <QFileSystemWatcher>
#include <QColor>
#include <QJSValue>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#include <algorithm>

// The one settings file of the desktop: ~/.config/glos/settings.json.
// Every program reads it here, and hears about a change made by any other.
class SettingsFile : public QObject {
    Q_OBJECT

public:
    static SettingsFile *instance();
    const QVariantMap &all() const { return m_all; }
    void set(const QString &key, const QVariant &value);
    bool save();

signals:
    void changed();

private:
    SettingsFile();
    void read();

    QString m_file;
    QVariantMap m_all;
    QVariantMap m_waiting; // changed here, not in the file yet
    QTimer m_later;
    QFileSystemWatcher m_watcher;
};

// All choices for QML: read with Settings.all.name, change with Settings.set("name", value).
class Settings : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantMap all READ all NOTIFY changed)

public:
    explicit Settings(QObject *parent = nullptr);
    QVariantMap all() const { return SettingsFile::instance()->all(); }
    // The address of a file, for a picture. A name may hold signs that mean something else in an address, such as # and %.
    Q_INVOKABLE QString file(const QString &path) const { return path.isEmpty() ? QString() : QString::fromLatin1(QUrl::fromLocalFile(path).toEncoded()); }
    Q_INVOKABLE void set(const QString &key, const QVariant &value) {
        // Lists come from QML as script values, which a file cannot hold: saved like that they turn into nothing.
        SettingsFile::instance()->set(key, value.metaType() == QMetaType::fromType<QJSValue>() ? value.value<QJSValue>().toVariant() : value);
    }

signals:
    void changed();
};

// The part of them that every piece of glass needs: which glass, how strong, and day or night.
class Look : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString glass READ glass NOTIFY changed)
    Q_PROPERTY(bool night READ night NOTIFY changed)
    Q_PROPERTY(bool black READ black NOTIFY changed)
    Q_PROPERTY(bool blue READ blue NOTIFY changed)
    Q_PROPERTY(bool dim READ dim NOTIFY changed)
    Q_PROPERTY(int strength READ strength NOTIFY changed)
    Q_PROPERTY(QColor barTint READ barTint NOTIFY changed)

public:
    explicit Look(QObject *parent = nullptr);
    QString glass() const { return m_glass; }
    bool night() const { return m_night; }
    bool black() const { return m_glass == QLatin1String("black"); }
    bool blue() const { return m_glass == QLatin1String("blue"); }
    bool dim() const { return m_night || black(); }
    int strength() const { return m_strength; }
    QColor barTint() const;
    // How much a tint covers: 'least' on the clearest glass, 'more' of it as the glass gets stronger.
    Q_INVOKABLE double cover(double least, double more) const { return std::min(0.96, least + m_strength / 125.0 * more); }

signals:
    void changed();

private:
    void take();

    QString m_glass = QStringLiteral("clear");
    bool m_night = false;
    int m_strength = 50;
};
