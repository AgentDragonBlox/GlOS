#pragma once
#include <QObject>
#include <QSizeF>
#include <QTemporaryDir>
#include <QThreadPool>
#include <QVariant>
#include <qqmlintegration.h>

// Files made ready for a printer. Documents stay as they are; pictures and plain words are laid out on sheets first.
class Paper : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QStringList files MEMBER m_files WRITE setFiles NOTIFY filesChanged)
    Q_PROPERTY(QSizeF size MEMBER m_size WRITE setSize NOTIFY filesChanged) // of a sheet, in millimetres
    Q_PROPERTY(QStringList ready MEMBER m_ready NOTIFY sheetsChanged)       // what goes to the printer
    Q_PROPERTY(QVariantList sheets MEMBER m_sheets NOTIFY sheetsChanged)    // { file, page, wide }
    Q_PROPERTY(bool busy MEMBER m_busy NOTIFY sheetsChanged)

public:
    explicit Paper(QObject *parent = nullptr);
    ~Paper() override;
    void setFiles(const QStringList &files);
    void setSize(const QSizeF &size);

signals:
    void filesChanged();
    void sheetsChanged();

private:
    void lay();
    QTemporaryDir m_dir;
    QThreadPool m_pool;
    QStringList m_files, m_ready;
    QVariantList m_sheets;
    QSizeF m_size;
    bool m_busy = false;
    int m_turn = 0;
};
