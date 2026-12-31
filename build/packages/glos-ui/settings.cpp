#include "settings.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>

SettingsFile *SettingsFile::instance() {
    static auto *one = new SettingsFile; // lives as long as the program
    return one;
}

SettingsFile::SettingsFile() {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/glos");
    QDir().mkpath(dir);
    m_file = dir + QStringLiteral("/settings.json");
    // The folder is watched too: saving replaces the file, which ends a watch on the file itself.
    m_watcher.addPath(dir);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &SettingsFile::read);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &SettingsFile::read);
    // A slider changes many times a second; the file needs only where it ends up.
    m_later.setSingleShot(true);
    m_later.setInterval(150);
    connect(&m_later, &QTimer::timeout, this, &SettingsFile::save);
    if (qApp)
        connect(qApp, &QCoreApplication::aboutToQuit, this, [this] { if (!m_waiting.isEmpty()) save(); });
    read();
}

void SettingsFile::read() {
    QFile file(m_file);
    if (!file.open(QIODevice::ReadOnly))
        return;
    if (!m_watcher.files().contains(m_file))
        m_watcher.addPath(m_file);
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject()) // half written or broken: keep what we have
        return;
    QVariantMap next = document.object().toVariantMap();
    next.insert(m_waiting);
    if (next == m_all)
        return;
    m_all = next;
    emit changed();
}

void SettingsFile::set(const QString &key, const QVariant &value) {
    if (m_all.value(key) == value && m_all.contains(key))
        return;
    m_all.insert(key, value);
    m_waiting.insert(key, value);
    if (!m_later.isActive())
        m_later.start();
    emit changed();
}

bool SettingsFile::save() {
    // Read again first, so a change another program just made is kept.
    QVariantMap next;
    QFile old(m_file);
    if (old.open(QIODevice::ReadOnly)) {
        const QByteArray text = old.readAll();
        const QJsonDocument document = QJsonDocument::fromJson(text);
        if (document.isObject())
            next = document.object().toVariantMap();
        else if (!text.trimmed().isEmpty()) // never throw away a file we cannot read
            QFile::copy(m_file, m_file + QStringLiteral(".broken"));
    }
    next.insert(m_waiting);
    QSaveFile file(m_file);
    if (!file.open(QIODevice::WriteOnly) || file.write(QJsonDocument(QJsonObject::fromVariantMap(next)).toJson()) < 0 || !file.commit())
        return false;
    m_waiting.clear();
    return true;
}

Settings::Settings(QObject *parent) : QObject(parent) {
    connect(SettingsFile::instance(), &SettingsFile::changed, this, &Settings::changed);
}

Look::Look(QObject *parent) : QObject(parent) {
    connect(SettingsFile::instance(), &SettingsFile::changed, this, &Look::take);
    take();
}

// The tint of the taskbar and of what pops up from it.
QColor Look::barTint() const {
    const double k = m_strength / 125.0;
    if (black())
        return QColor::fromRgbF(4 / 255.f, 6 / 255.f, 10 / 255.f, cover(0.34, 0.50));
    if (blue())
        return m_night ? QColor::fromRgbF(6 / 255.f, 58 / 255.f, 138 / 255.f, cover(0.24, 0.40)) : QColor::fromRgbF(0, 80 / 255.f, 184 / 255.f, cover(0.24, 0.40));
    const double a = 0.08 + k * 0.25 + std::max(0.0, k - 0.5) * 0.9;
    return m_night ? QColor::fromRgbF(8 / 255.f, 28 / 255.f, 60 / 255.f, a) : QColor::fromRgbF(4 / 255.f, 58 / 255.f, 116 / 255.f, a);
}

void Look::take() {
    const QVariantMap &all = SettingsFile::instance()->all();
    static const QStringList known{QStringLiteral("clear"), QStringLiteral("blue"), QStringLiteral("black")};
    const QString glass = all.value(QStringLiteral("glass")).toString();
    const QString next = known.contains(glass) ? glass : known.first();
    const bool night = all.value(QStringLiteral("night"), false).toBool();
    const int strength = std::clamp(all.value(QStringLiteral("strength"), 50).toInt(), 0, 100);
    if (next == m_glass && night == m_night && strength == m_strength)
        return;
    m_glass = next;
    m_night = night;
    m_strength = strength;
    emit changed();
}
