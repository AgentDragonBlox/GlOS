#pragma once
#include <QObject>
#include <QVariant>
#include <memory>
#include <atomic>
#include <qqmlregistration.h>

// What is inside a packed file, without taking it out.
class Pack : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString how READ how NOTIFY changed) // "", "reading", "ready" or "bad"
public:
    struct Entry { QString name; qint64 size = 0; bool folder = false; };
    using QObject::QObject;
    ~Pack() override { *m_off = true; }
    QString how() const { return m_how; }

    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void shut();
    Q_INVOKABLE QVariantList inside(const QString &folder) const; // what lies in this folder of it, "" for the top
    Q_INVOKABLE void view(const QString &name); // takes this one file to where it is thrown away later, and says viewed

    static QString lonely(const QString &path); // the program for a file that was only made smaller, such as letter.txt.gz, or nothing
    static QString pattern(const QString &name); // for bsdtar, which reads names as patterns
    static QList<Entry> parse(const QByteArray &list);

signals:
    void changed();
    void viewed(const QString &file, const QString &problem);

private:
    QString m_path, m_how;
    QList<Entry> m_all;
    std::shared_ptr<std::atomic_bool> m_off = std::make_shared<std::atomic_bool>(false);
};
