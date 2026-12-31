#pragma once
#include <QFile>
#include <QImage>
#include <QObject>
#include <QProcess>
#include <QQuickImageProvider>
#include <QTemporaryDir>
#include <QTimer>
#include <QVariant>
#include <qqmlintegration.h>

// The scanners around this computer, and the pages that came out of them. The scanning itself is done by SANE's scanimage;
// a page can be watched while it grows.
class Scanner : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QVariantList all MEMBER m_all NOTIFY allChanged) // { name, says }
    Q_PROPERTY(bool looking READ looking NOTIFY allChanged)
    Q_PROPERTY(QString name MEMBER m_name WRITE setName NOTIFY canChanged)
    Q_PROPERTY(QVariantMap can MEMBER m_can NOTIFY canChanged)       // { asked, answers, colour, feeder, glass }
    Q_PROPERTY(bool busy MEMBER m_busy NOTIFY busyChanged)
    Q_PROPERTY(bool saving MEMBER m_saving NOTIFY busyChanged)
    Q_PROPERTY(int grown MEMBER m_grown NOTIFY grew)                 // counts up while the page in the scanner grows: image://scan/<grown>
    Q_PROPERTY(qreal part MEMBER m_part NOTIFY grew)                 // how much of it is there, 0 to 1
    Q_PROPERTY(qreal ratio MEMBER m_ratio NOTIFY grew)               // its width by its height
    Q_PROPERTY(QVariantList pages MEMBER m_pages NOTIFY pagesChanged) // { file, turn, ratio }
    Q_PROPERTY(QString trouble MEMBER m_trouble NOTIFY busyChanged)

public:
    explicit Scanner(QObject *parent = nullptr);
    ~Scanner() override;
    bool looking() const { return m_looks > 0; }
    void setName(const QString &name);

    Q_INVOKABLE void look();
    Q_INVOKABLE void scan(bool colour, int fine, bool feeder);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void turn(int page);
    Q_INVOKABLE void drop(int page);
    Q_INVOKABLE void save(const QString &kind); // "pdf", or "jpg" with a file for every page

signals:
    void allChanged();
    void canChanged();
    void busyChanged();
    void grew();
    void pagesChanged();
    void saved(const QStringList &files); // empty when it did not work

private:
    void ask();
    void read();
    void keep();
    void done(int code);
    QTemporaryDir m_dir;
    QVariantList m_all, m_pages;
    QVariantMap m_can;
    QString m_name, m_trouble;
    QStringList m_modes, m_sources;
    QList<int> m_dots;
    int m_most = 0, m_looks = 0, m_grown = 0, m_run = 0, m_next = 1, m_dpi = 200, m_before = 0;
    qreal m_part = 0, m_ratio = 0.707;
    bool m_busy = false, m_saving = false, m_stopped = false, m_feeder = false;
    QProcess *m_asking = nullptr, m_scan;
    QTimer m_watch;
    // The page that is coming in
    QFile m_file;
    QByteArray m_rest;
    QImage m_image;
    int m_rows = 0, m_line = 0, m_bits = 0;
};

// What of the page is there so far.
class ScanPicture : public QQuickImageProvider {
public:
    ScanPicture() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &wanted) override;
};
