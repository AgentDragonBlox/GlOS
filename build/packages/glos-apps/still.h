#pragma once
#include <QQuickAsyncImageProvider>
#include <QThreadPool>

// The first page of a document or a moment from a film: image://still/<path>. Kept, so that it is drawn only once.
class Stills : public QQuickAsyncImageProvider {
public:
    Stills();
    ~Stills() override;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &wanted) override;

private:
    QThreadPool m_pool;
};
