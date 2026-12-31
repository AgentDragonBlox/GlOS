#pragma once
#include "kinds.h"
#include <QAbstractListModel>
#include <QCollator>
#include <QFileSystemWatcher>
#include <QSet>
#include <QTimer>
#include <atomic>
#include <memory>
#include <qqmlregistration.h>

struct Entry {
    QString path, name, where; // where: the folder below, for search
    bool folder = false, link = false;
    qint64 size = 0, time = 0;
    bool operator==(const Entry &) const = default;
};

// What is in a folder, kept up to date, with what the person picked.
// "trash:" is everything thrown away, on every disk. With words in 'find' it looks through the folders below as well.
class Folder : public QAbstractListModel {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(QString find READ find WRITE setFind NOTIFY findChanged)
    Q_PROPERTY(bool hidden READ hidden WRITE setHidden NOTIFY hiddenChanged)
    Q_PROPERTY(QString order READ order WRITE setOrder NOTIFY orderChanged)
    Q_PROPERTY(bool backwards READ backwards WRITE setBackwards NOTIFY orderChanged)
    Q_PROPERTY(QStringList only READ only WRITE setOnly NOTIFY onlyChanged) // "*.png" or "image/png"; "/" for folders alone
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(bool looking READ looking NOTIFY lookingChanged)
    Q_PROPERTY(QString problem READ problem NOTIFY problemChanged)
    Q_PROPERTY(QStringList picked READ picked NOTIFY pickedChanged)
    Q_PROPERTY(int at READ at WRITE setAt NOTIFY atChanged)
public:
    enum Role { Name = Qt::UserRole + 1, Path, IsFolder, Size, Time, Kind, Picture, Hidden, Picked, Where, Photo };
    explicit Folder(QObject *parent = nullptr);
    ~Folder() override;
    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_all.size(); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    void setPath(const QString &path);
    QString find() const { return m_find; }
    void setFind(const QString &find);
    bool hidden() const { return m_hidden; }
    void setHidden(bool on);
    QString order() const { return m_order; }
    void setOrder(const QString &order);
    bool backwards() const { return m_back; }
    void setBackwards(bool on);
    QStringList only() const { return m_only; }
    void setOnly(const QStringList &only);
    int count() const { return m_all.size(); }
    bool looking() const { return m_looking; }
    QString problem() const { return m_problem; }
    QStringList picked() const;
    int at() const { return m_at; }
    void setAt(int at);

    Q_INVOKABLE void pick(int row, bool add = false, bool range = false);
    Q_INVOKABLE void pickAll();
    Q_INVOKABLE void pickNone();
    Q_INVOKABLE void pickRows(const QList<int> &rows, bool add);
    Q_INVOKABLE void show(const QStringList &paths); // picks these as soon as they are here
    Q_INVOKABLE int startingWith(const QString &letters, int after) const;
    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE QVariantMap about(const QString &path) const;
    Q_INVOKABLE QString amount(const QString &folder) const; // "12 items"
    Q_INVOKABLE QString sizeWord(qreal size) const;
    Q_INVOKABLE QString peek(const QString &path) const; // the start of a text file, or nothing when it is not text
    Q_INVOKABLE static QString whole(const QString &said); // a path or link as someone gave it, as a full path
    Q_INVOKABLE bool isFolder(const QString &path) const;
    Q_INVOKABLE bool isThere(const QString &path) const;
    Q_INVOKABLE void again();

signals:
    void pathChanged(); void findChanged(); void hiddenChanged(); void onlyChanged(); void orderChanged(); void countChanged();
    void lookingChanged(); void problemChanged(); void pickedChanged(); void atChanged();
    void shown(int row);

private:
    void read(bool fresh);
    void take(QList<Entry> next, bool fresh);
    bool before(const Entry &a, const Entry &b) const;
    void tell(int from, int to) { if (from <= to) emit dataChanged(index(from), index(to), {Picked}); }
    QStringList m_only;
    QString m_path, m_find, m_order = QStringLiteral("name"), m_problem;
    bool m_hidden = false, m_back = false, m_looking = false;
    QList<Entry> m_all;
    QSet<QString> m_picked;
    QStringList m_wanted;
    int m_at = -1, m_from = -1;
    QFileSystemWatcher m_watcher;
    QTimer m_soon;
    QCollator m_words;
    std::shared_ptr<std::atomic<bool>> m_stop;
};

// The apps that can open a file, and the disks and sticks in this computer.
class Computer : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList disks READ disks NOTIFY disksChanged)
    Q_PROPERTY(QVariantMap layout READ layout NOTIFY layoutChanged) // how the disk of GlOS is divided, as glos-volumes says it
    Q_PROPERTY(QString changing READ changing NOTIFY changingChanged) // what is being done to it now: ask, shrink, grow, make or remove
public:
    using QObject::QObject;
    QVariantList disks() const { return m_disks; }
    QVariantMap layout() const { return m_layout; }
    QString changing() const { return m_changing; }
    Q_INVOKABLE void measure(); // the layout
    Q_INVOKABLE void change(const QStringList &what, const QString &word = {}); // asks for the password. changed() says how it went
    Q_INVOKABLE void look(); // for disks and sticks
    Q_INVOKABLE void connectDisk(const QString &device, const QString &word = {}); // word: the password of a locked one
    Q_INVOKABLE void eject(const QString &device);
    Q_INVOKABLE QVariantList appsFor(const QString &path) const;
    Q_INVOKABLE bool open(const QString &path);
    Q_INVOKABLE void openWith(const QString &path, const QString &app, bool always);
    Q_INVOKABLE static bool start(const QStringList &command);
    Q_INVOKABLE QVariantMap run(const QStringList &command) const; // short commands only: { ok, out }
signals:
    void disksChanged();
    void layoutChanged();
    void changingChanged();
    void changed(const QString &letter, const QString &problem); // both empty: the password was not given
    void said(const QString &problem);
    void connected(const QString &path); // empty: it did not open
    void locked(const QString &device, bool wrong); // it needs a password; wrong: another one than that
private:
    void now(const QString &doing) { if (doing != m_changing) { m_changing = doing; emit changingChanged(); } }
    QVariantList m_disks;
    QVariantMap m_layout;
    QString m_changing;
};
