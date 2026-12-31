#pragma once
#include <QQuickAsyncImageProvider>
#include <QThreadPool>
#include <atomic>

// What a program says about a file that it is given as /in. Empty when it did not work.
QByteArray shutIn(const QString &path, const QStringList &program, const std::atomic_bool *off = nullptr);

// The first page of a document or a moment from a film: image://still/<path>. Kept, so that it is drawn only once.
// Or, for printing, any page of a document: image://sheet/<page>/<path>.
class Stills : public QQuickAsyncImageProvider {
public:
    explicit Stills(bool sheets = false);
    ~Stills() override;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &wanted) override;

private:
    bool m_sheets;
    QThreadPool m_pool;
};
