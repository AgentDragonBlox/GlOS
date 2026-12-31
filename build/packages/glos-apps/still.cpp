#include "still.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QImage>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <atomic>
#include <memory>
using namespace Qt::StringLiterals;

namespace {
QImage make(const QString &path, const std::atomic_bool &off) {
    const QFileInfo file(path);
    if (!file.isFile() || !file.isReadable() || file.size() == 0) return {};
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/glos/stills/"_s;
    const QByteArray about = path.toUtf8() + '\n' + QByteArray::number(file.lastModified().toMSecsSinceEpoch()) + '\n' + QByteArray::number(file.size());
    const QString kept = dir + QString::fromLatin1(QCryptographicHash::hash(about, QCryptographicHash::Sha1).toHex()) + u".png"_s;
    if (QImage i; i.load(kept)) return i;
    if (off) return {};

    // A file from anywhere may try to break the program that reads it. So that one runs shut in: it sees this file
    // and the programs, and nothing else; no other files, no network.
    QStringList how{u"--unshare-all"_s, u"--die-with-parent"_s, u"--new-session"_s, u"--clearenv"_s, u"--ro-bind"_s, u"/usr"_s, u"/usr"_s, u"--ro-bind-try"_s, u"/etc/fonts"_s, u"/etc/fonts"_s,
        u"--symlink"_s, u"usr/lib"_s, u"/lib"_s, u"--symlink"_s, u"usr/lib"_s, u"/lib64"_s, u"--proc"_s, u"/proc"_s, u"--dev"_s, u"/dev"_s, u"--tmpfs"_s, u"/tmp"_s, u"--ro-bind"_s, file.canonicalFilePath(), u"/in"_s};
    if (file.suffix().compare(u"pdf"_s, Qt::CaseInsensitive) == 0) how << u"/usr/bin/pdftoppm"_s << u"-png"_s << u"-singlefile"_s << u"-scale-to"_s << u"640"_s << u"/in"_s;
    else how << u"/usr/bin/ffmpegthumbnailer"_s << u"-i"_s << u"/in"_s << u"-o"_s << u"-"_s << u"-c"_s << u"png"_s << u"-s"_s << u"640"_s << u"-t"_s << u"12"_s;
    QProcess p;
    p.setStandardErrorFile(QProcess::nullDevice());
    p.start(u"bwrap"_s, how);
    for (int i = 0; i < 80 && !p.waitForFinished(100); ++i) if (off || p.state() == QProcess::NotRunning) break;
    if (p.state() != QProcess::NotRunning) { p.kill(); p.waitForFinished(1000); return {}; }
    const QByteArray png = p.readAllStandardOutput();
    QImage i;
    if (p.exitCode() != 0 || !i.loadFromData(png, "png")) return {};
    QDir().mkpath(dir);
    if (QSaveFile f(kept); f.open(QIODevice::WriteOnly) && f.write(png) == png.size()) f.commit();
    // Only the newest are worth their room.
    if (const auto all = QDir(dir).entryInfoList({u"*.png"_s}, QDir::Files, QDir::Time); all.size() > 1500) for (int n = 1000; n < all.size(); ++n) QFile::remove(all[n].filePath());
    return i;
}

class Answer : public QQuickImageResponse {
public:
    Answer(const QString &path, const QSize &wanted, QThreadPool *pool) {
        pool->start([this, path, wanted, off = m_off] {
            QImage i = make(path, *off);
            if (!i.isNull() && !wanted.isEmpty() && (i.width() > wanted.width() || i.height() > wanted.height())) i = i.scaled(wanted, Qt::KeepAspectRatio, Qt::SmoothTransformation);
            m_image = i;
            emit finished(); // Qt keeps this answer until then, cancelled or not
        });
    }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? u"no picture"_s : QString(); }
    void cancel() override { *m_off = true; }

private:
    QImage m_image;
    std::shared_ptr<std::atomic_bool> m_off = std::make_shared<std::atomic_bool>(false);
};
}

Stills::Stills() { m_pool.setMaxThreadCount(2); }
Stills::~Stills() { m_pool.clear(); m_pool.waitForDone(); }
QQuickImageResponse *Stills::requestImageResponse(const QString &id, const QSize &wanted) { return new Answer(QUrl::fromPercentEncoding(id.toUtf8()), wanted, &m_pool); }
