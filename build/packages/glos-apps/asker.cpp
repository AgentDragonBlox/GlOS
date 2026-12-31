#include "asker.h"
#include <QJsonDocument>
#include <QJsonObject>

Asker::Asker(QObject *parent) : QObject(parent) {}
Asker::~Asker() { stop(); }

void Asker::stop() {
    if (!m_work) return;
    QProcess *old = m_work;
    m_work = nullptr;
    old->disconnect(this);
    connect(old, &QProcess::finished, old, &QObject::deleteLater);
    old->setParent(nullptr);
    old->terminate();
    if (old->state() == QProcess::NotRunning) old->deleteLater();
    m_busy = false;
    emit busyChanged();
}

void Asker::ask(const QStringList &command, const QVariantMap &say) {
    stop();
    if (command.isEmpty()) return;
    m_rest.clear();
    m_work = new QProcess(this);
    m_busy = true;
    connect(m_work, &QProcess::readyReadStandardOutput, this, [this] {
        m_rest += m_work->readAllStandardOutput();
        for (qsizetype end; (end = m_rest.indexOf('\n')) >= 0;) {
            const QJsonDocument line = QJsonDocument::fromJson(m_rest.left(end));
            m_rest.remove(0, end + 1);
            if (line.isObject()) emit said(line.object().toVariantMap());
            if (!m_work) return; // the answer asked for something else
        }
    });
    const auto over = [this](QProcess *work) {
        if (work != m_work) return;
        m_work->deleteLater();
        m_work = nullptr;
        m_busy = false;
        emit busyChanged();
        emit done();
    };
    connect(m_work, &QProcess::finished, this, [over, work = m_work] { over(work); });
    connect(m_work, &QProcess::errorOccurred, this, [over, work = m_work](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) over(work); });
    m_work->start(command.first(), command.mid(1));
    m_work->write(QJsonDocument(QJsonObject::fromVariantMap(say)).toJson(QJsonDocument::Compact) + '\n');
    m_work->closeWriteChannel();
    emit busyChanged();
}
