#pragma once

#include <QObject>
#include <QRectF>
#include <QVariant>
#include <qqmlintegration.h>

// Keeps a picture of the screen, or a part of it: on the clipboard, and as a file in Pictures.
class Snap : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;
    // part: where in the picture, from 0 to 1. round: the corners, in dots of the picture.
    Q_INVOKABLE void keep(const QVariant &picture, const QRectF &part, qreal round);

signals:
    void kept(const QString &file); // empty when it could not be saved
};
