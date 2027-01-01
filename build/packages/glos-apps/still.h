#pragma once
#include <QQuickAsyncImageProvider>
#include <QSet>
#include <QThreadPool>
#include <atomic>

// What a program says about a file that it is given as /in. Empty when it did not work; 'wrong' gets what it complained about.
QByteArray shutIn(const QString &path, const QStringList &program, const std::atomic_bool *off = nullptr, QByteArray *wrong = nullptr);

// The first page of a document or a moment from a film: image://still/<path>. Kept, so that it is drawn only once.
// Or, for reading and printing, any page of a document: image://sheet/<page>/<path>, as wide as sourceSize says.
class Stills : public QQuickAsyncImageProvider {
public:
    explicit Stills(bool sheets = false);
    ~Stills() override;
    static void know(const QString &path, const QString &password, const QSet<int> &turned); // what it takes to draw the pages of this document
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &wanted) override;

private:
    bool m_sheets;
    QThreadPool m_pool;
};
