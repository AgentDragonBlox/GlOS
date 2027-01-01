#pragma once
#include "safe.h"
#include <QObject>
#include <QThreadPool>
#include <QUrl>
#include <QVariant>
#include <memory>
#include <qqmlregistration.h>

// Does the work on files for the Files app, one job after the other and away from the window, and remembers how to undo it.
class Mover : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(qreal share READ share NOTIFY changed)
    Q_PROPERTY(QString doing READ doing NOTIFY changed)
    Q_PROPERTY(QString undoName READ undoName NOTIFY changed)
public:
    explicit Mover(QObject *parent = nullptr);
    ~Mover() override;
    bool busy() const { return m_jobs > 0; }
    qreal share() const { return m_share; }
    QString doing() const { return m_doing; }
    QString undoName() const { return m_past.isEmpty() ? QString() : m_past.last().name; }

    // What to do when a name is taken: "both" keeps both, "replace" sends the old one to the trash, "skip" leaves the new one.
    Q_INVOKABLE QStringList clashes(const QStringList &paths, const QString &folder) const;
    Q_INVOKABLE void copy(const QStringList &paths, const QString &folder, const QString &answer = QStringLiteral("both"));
    Q_INVOKABLE void move(const QStringList &paths, const QString &folder, const QString &answer = QStringLiteral("both"));
    Q_INVOKABLE void trash(const QStringList &paths);
    Q_INVOKABLE void putBack(const QStringList &paths);
    Q_INVOKABLE void eraseForGood(const QStringList &paths);
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void rename(const QString &path, const QString &name);
    Q_INVOKABLE void makeFolder(const QString &folder);
    Q_INVOKABLE void unpack(const QString &path, const QStringList &chosen = {}); // all of it, or only these things in it
    Q_INVOKABLE void pack(const QStringList &paths);
    Q_INVOKABLE void undo();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE bool sameDisk(const QString &a, const QString &b) const;
    Q_INVOKABLE QString nameProblem(const QString &name) const; // why a name cannot be used, or nothing

    // The clipboard, in the way other file programs understand too.
    Q_INVOKABLE void hold(const QStringList &paths, bool cut);
    Q_INVOKABLE QVariantMap held() const;
    Q_INVOKABLE void letGo();
    Q_INVOKABLE static QStringList paths(const QList<QUrl> &urls, const QString &ours = {}); // ours: the same as text, for when Qt finds no portal to ask
    Q_INVOKABLE static QString uris(const QStringList &paths);
    void wait() { m_pool.waitForDone(); }

signals:
    void changed();
    void finished(const QStringList &made, const QString &problem); // what to select now, and what went wrong

private:
    struct Past { // how to go back: things to move home, things to throw away, things to fetch from the trash
        QString name;
        QList<Safe::Step> home, trashed;
        QStringList made;
        bool empty() const { return home.isEmpty() && trashed.isEmpty() && made.isEmpty(); }
    };
    struct Result { QStringList made; QStringList wrong; Past past; };
    void run(const QString &doing, std::function<Result(Safe::Watch &)> work, bool remember = true);
    void carry(const QStringList &paths, const QString &folder, const QString &answer, bool move);
    QThreadPool m_pool;
    QList<Past> m_past;
    std::shared_ptr<Safe::Watch> m_watch;
    int m_jobs = 0;
    qreal m_share = 0;
    QString m_doing;
};
