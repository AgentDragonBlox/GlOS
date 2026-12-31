#pragma once
#include <QDBusMessage>
#include <QElapsedTimer>
#include <QSet>
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariant>
#include <memory>
#include <qqmlintegration.h>

// The printers around this computer and what they are printing. They are found as long as somebody looks:
// nothing is added or kept, a printer is there when it is there. All talk with them happens beside the window's own work.
class Printers : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool looking MEMBER m_looking WRITE setLooking NOTIFY lookingChanged)
    Q_PROPERTY(bool watching MEMBER m_watching WRITE setWatching NOTIFY watchingChanged) // tells of jobs, without waking the print service
    Q_PROPERTY(bool looked MEMBER m_looked NOTIFY allChanged)                            // long enough to say that there is none
    // { name, says, place, model, usual, asked, answers, colour, sides, papers, paper, inks: [{ name, colour, level }], page, trouble, stopped }
    Q_PROPERTY(QVariantList all READ all NOTIFY allChanged)
    Q_PROPERTY(QVariantList jobs MEMBER m_jobs NOTIFY jobsChanged) // { id, printer, says, title, page, pages, moving, trouble, stopped, fix }

public:
    explicit Printers(QObject *parent = nullptr);
    ~Printers() override;

    void setLooking(bool on);
    void setWatching(bool on);
    QVariantList all() const;

    Q_INVOKABLE void forget(const QString &name); // off the list, until it is found again
    Q_INVOKABLE void ask(const QString &name);    // how it is and what it can do
    Q_INVOKABLE void choose(const QString &name); // the usual one from now on
    Q_INVOKABLE void send(const QString &name, const QStringList &files, const QVariantMap &wishes, const QString &title);
    Q_INVOKABLE void stop(int job);

    // What a printer says about itself, in plain words. Empty when all is well.
    static QString plain(const QStringList &reasons, bool *stopped);

signals:
    void lookingChanged();
    void watchingChanged();
    void allChanged();
    void jobsChanged();
    void sent(int job); // 0 when it did not work
    void ended(const QVariantMap &job, bool printed);

public slots:
    void news(); // from the print service: something about a job changed
    void woke(const QString &face, const QVariantMap &changed, const QStringList &);

private:
    template <typename Work, typename Then> void aside(Work work, Then then);
    void listen();
    void readJobs();
    void setAwake(bool awake);

    bool m_looking = false, m_watching = false, m_looked = false, m_awake = false, m_reading = false, m_again = false;
    std::shared_ptr<int> m_enough; // ends the looking
    QHash<QString, QVariantMap> m_found, m_answers;
    QSet<QString> m_seen; // in this look
    QString m_usual;
    QVariantList m_jobs;
    struct Still { int page = -1; QElapsedTimer since; };
    QHash<int, Still> m_still; // since when no page came, by job
    QTimer m_soon, m_next, m_lease;
};
