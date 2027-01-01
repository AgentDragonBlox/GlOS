#include "still.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QImage>
#include <QMutex>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <atomic>
#include <memory>
using namespace Qt::StringLiterals;

// A file from anywhere may try to break the program that reads it. So that one runs shut in: it sees this file
// and the programs, and nothing else; no other files, no network.
QByteArray shutIn(const QString &path, const QStringList &program, const std::atomic_bool *off, QByteArray *wrong) {
    QStringList how{u"--unshare-all"_s, u"--die-with-parent"_s, u"--new-session"_s, u"--clearenv"_s, u"--ro-bind"_s, u"/usr"_s, u"/usr"_s, u"--ro-bind-try"_s, u"/etc/fonts"_s, u"/etc/fonts"_s,
        u"--symlink"_s, u"usr/lib"_s, u"/lib"_s, u"--symlink"_s, u"usr/lib"_s, u"/lib64"_s, u"--proc"_s, u"/proc"_s, u"--dev"_s, u"/dev"_s, u"--tmpfs"_s, u"/tmp"_s, u"--ro-bind"_s, QFileInfo(path).canonicalFilePath(), u"/in"_s};
    QProcess p;
    if (!wrong) p.setStandardErrorFile(QProcess::nullDevice());
    p.start(u"bwrap"_s, how + program);
    for (int i = 0; i < 80 && !p.waitForFinished(100); ++i) if ((off && *off) || p.state() == QProcess::NotRunning) break;
    if (p.state() != QProcess::NotRunning) { p.kill(); p.waitForFinished(1000); return {}; }
    if (wrong) *wrong = p.readAllStandardError();
    return p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0 ? p.readAllStandardOutput() : QByteArray();
}

namespace {
struct Known { QString password; QSet<int> turned; };
QHash<QString, Known> known;
QMutex knowing;

// One page of a document, as wide as it is shown, or as the window for printing needs it: <page>/<path>
QImage sheet(const QString &id, int wide, const std::atomic_bool &off) {
    const QString page = QString::number(id.section(u'/', 0, 0).toInt()), path = u'/' + id.section(u'/', 1, -1, QString::SectionSkipEmpty);
    QImage i;
    if (off) return i;
    Known k;
    { const QMutexLocker lock(&knowing); k = known.value(path); }
    QStringList how{u"/usr/bin/pdftoppm"_s, u"-f"_s, page, u"-l"_s, page, u"-singlefile"_s};
    if (!k.password.isEmpty()) how << u"-upw"_s << k.password;
    // It measures a page before it turns it, so the width of a turned one is its height.
    if (const bool turned = k.turned.contains(page.toInt() - 1); wide > 0) how << (turned ? u"-scale-to-y"_s : u"-scale-to-x"_s) << QString::number(qMin(wide, 4000)) << (turned ? u"-scale-to-x"_s : u"-scale-to-y"_s) << u"-1"_s;
    else how << u"-scale-to"_s << u"1100"_s;
    i.loadFromData(shutIn(path, how << u"/in"_s, &off), "ppm");
    return i;
}
QImage make(const QString &path, const std::atomic_bool &off) {
    const QFileInfo file(path);
    if (!file.isFile() || !file.isReadable() || file.size() == 0) return {};
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/glos/stills/"_s;
    const QByteArray about = path.toUtf8() + '\n' + QByteArray::number(file.lastModified().toMSecsSinceEpoch()) + '\n' + QByteArray::number(file.size());
    const QString kept = dir + QString::fromLatin1(QCryptographicHash::hash(about, QCryptographicHash::Sha1).toHex()) + u".png"_s;
    if (QImage i; i.load(kept)) return i;
    if (off) return {};

    const bool pdf = file.suffix().compare(u"pdf"_s, Qt::CaseInsensitive) == 0;
    const QByteArray png = shutIn(path, pdf ? QStringList{u"/usr/bin/pdftoppm"_s, u"-png"_s, u"-singlefile"_s, u"-scale-to"_s, u"640"_s, u"/in"_s}
        : QStringList{u"/usr/bin/ffmpegthumbnailer"_s, u"-i"_s, u"/in"_s, u"-o"_s, u"-"_s, u"-c"_s, u"png"_s, u"-s"_s, u"640"_s, u"-t"_s, u"12"_s}, &off);
    QImage i;
    if (png.isEmpty() || !i.loadFromData(png, "png")) return {};
    QDir().mkpath(dir);
    if (QSaveFile f(kept); f.open(QIODevice::WriteOnly) && f.write(png) == png.size()) f.commit();
    // Only the newest are worth their room.
    if (const auto all = QDir(dir).entryInfoList({u"*.png"_s}, QDir::Files, QDir::Time); all.size() > 1500) for (int n = 1000; n < all.size(); ++n) QFile::remove(all[n].filePath());
    return i;
}

class Answer : public QQuickImageResponse {
public:
    Answer(const QString &path, const QSize &wanted, bool sheets, QThreadPool *pool) {
        pool->start([this, path, wanted, sheets, off = m_off] {
            QImage i = sheets ? sheet(path, wanted.width(), *off) : make(path, *off);
            if (!sheets && !i.isNull() && !wanted.isEmpty() && (i.width() > wanted.width() || i.height() > wanted.height())) i = i.scaled(wanted, Qt::KeepAspectRatio, Qt::SmoothTransformation);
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

Stills::Stills(bool sheets) : m_sheets(sheets) { m_pool.setMaxThreadCount(2); }
void Stills::know(const QString &path, const QString &password, const QSet<int> &turned) { const QMutexLocker lock(&knowing); known[path] = {password, turned}; }
Stills::~Stills() { m_pool.clear(); m_pool.waitForDone(); }
QQuickImageResponse *Stills::requestImageResponse(const QString &id, const QSize &wanted) { return new Answer(QUrl::fromPercentEncoding(id.toUtf8()), wanted, m_sheets, &m_pool); }
