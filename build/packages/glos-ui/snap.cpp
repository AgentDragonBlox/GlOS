#include "snap.h"

#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QGuiApplication>
#include <QImage>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QSaveFile>
#include <QStandardPaths>
#include <QThreadPool>

void Snap::keep(const QVariant &picture, const QRectF &part, qreal round) {
    const QImage all = picture.value<QImage>();
    const QRect cut = QRect(QPoint(qRound(part.left() * all.width()), qRound(part.top() * all.height())),
                            QPoint(qRound(part.right() * all.width()) - 1, qRound(part.bottom() * all.height()) - 1)) & all.rect();
    if (cut.isEmpty()) {
        emit kept({});
        return;
    }
    QImage out = all.copy(cut);
    out.setDevicePixelRatio(1);
    if (round > 0) { // nothing of the scenery in the corners of a window
        out = out.convertToFormat(QImage::Format_ARGB32_Premultiplied);
        QImage shape(out.size(), QImage::Format_ARGB32_Premultiplied);
        shape.fill(Qt::transparent);
        QPainter draw(&shape);
        draw.setRenderHint(QPainter::Antialiasing);
        QPainterPath path;
        path.addRoundedRect(QRectF(shape.rect()), round, round);
        draw.fillPath(path, Qt::white);
        draw.end();
        QPainter clip(&out);
        clip.setCompositionMode(QPainter::CompositionMode_DestinationIn);
        clip.drawImage(0, 0, shape);
    } else {
        out = out.convertToFormat(QImage::Format_RGB32);
    }
    QGuiApplication::clipboard()->setImage(out);

    // Writing the file takes a moment, so that happens aside.
    QThreadPool::globalInstance()->start([out, self = QPointer<Snap>(this)] {
        const QString folder = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + QStringLiteral("/Screenshots");
        const QString name = folder + QStringLiteral("/Screenshot ") + QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH.mm.ss"));
        QString file = name + QStringLiteral(".png");
        for (int i = 2; QFile::exists(file); ++i)
            file = name + QStringLiteral(" (%1).png").arg(i);
        QDir().mkpath(folder);
        QSaveFile to(file);
        const bool good = to.open(QIODevice::WriteOnly) && out.save(&to, "PNG", 80) && to.commit();
        QMetaObject::invokeMethod(qApp, [self, file, good] { if (self) emit self->kept(good ? file : QString()); }, Qt::QueuedConnection);
    });
}
