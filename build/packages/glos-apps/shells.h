#pragma once
#include <QObject>
#include <QStringList>
#include <qqmlregistration.h>

// Small things the Terminal wants to know while you type.
class Shells : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE static QStringList history(); // the newest first, each line once
    Q_INVOKABLE static bool exists(const QString &command);
    Q_INVOKABLE static QString complete(const QString &folder, const QString &words, const QString &what); // the rest of the name being typed
};
