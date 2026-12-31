// Runs a helper that answers with lines of JSON, without holding up the window.
#pragma once
#include <QObject>
#include <QProcess>
#include <QVariantMap>
#include <qqmlintegration.h>

class Asker : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    explicit Asker(QObject *parent = nullptr);
    ~Asker() override;
    bool busy() const { return m_busy; }
    Q_INVOKABLE void ask(const QStringList &command, const QVariantMap &say = {}); // say: goes to it as one line. What ran before ends
    Q_INVOKABLE void stop();

signals:
    void busyChanged();
    void said(const QVariantMap &what);
    void done();

private:
    QProcess *m_work = nullptr;
    QByteArray m_rest;
    bool m_busy = false;
};
