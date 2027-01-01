#pragma once
#include <QHash>
#include <QObject>
#include <QRectF>
#include <QThreadPool>
#include <QVariant>
#include <atomic>
#include <memory>
#include <qqmlintegration.h>

// A document to read: how large its pages are, and its words with their places, for finding, selecting and copying.
// The pages themselves are drawn by image://sheet/. All reading is done by programs that are shut in, see still.cpp.
class PdfFile : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString how MEMBER m_how NOTIFY changed)          // "reading", "ready", "locked", "wrong" (the password) or "bad"
    Q_PROPERTY(QVariantList pages MEMBER m_pages NOTIFY changed) // { w, h } in points, as the page is seen
    Q_PROPERTY(int told MEMBER m_told NOTIFY wordsCame)          // how many pages have given their words
    Q_PROPERTY(QVariantList hits MEMBER m_hits NOTIFY hitsChanged) // { page, boxes }

public:
    explicit PdfFile(QObject *parent = nullptr);
    ~PdfFile() override;
    Q_INVOKABLE void open(const QString &path, const QString &password = {});
    Q_INVOKABLE void find(const QString &text);
    Q_INVOKABLE int wordAt(int page, qreal x, qreal y, bool near) const; // -1: none there
    Q_INVOKABLE int count(int page) const { return page >= 0 && page < m_words.size() ? int(m_words[page].size()) : 0; }
    Q_INVOKABLE QVariantList boxes(int page, int from, int to) const;
    Q_INVOKABLE QString text(int page, int word, int lastPage, int lastWord) const;
    Q_INVOKABLE QString linkAt(int page, qreal x, qreal y) const; // of the web, when it is written out
    Q_INVOKABLE void copy(const QString &text) const;

    struct Word { QRectF box; QString text; int line; };
    static QList<QList<Word>> parse(const QByteArray &said);
    static QVariantList search(const QList<QList<Word>> &pages, int first, const QString &what, int most);

signals:
    void changed();
    void wordsCame();
    void hitsChanged();

private:
    QThreadPool m_pool;
    std::shared_ptr<std::atomic_bool> m_off;
    QString m_how = QStringLiteral("reading"), m_path, m_find;
    QVariantList m_pages, m_hits;
    QList<QList<Word>> m_words;
    int m_told = 0;
};
