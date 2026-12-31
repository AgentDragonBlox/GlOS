#include "paper.h"
#include "still.h"
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QImageReader>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QRegularExpression>
#include <QAbstractTextDocumentLayout>
#include <QTextDocument>
using namespace Qt::StringLiterals;

namespace {
struct Laid { QString file; int pages = 0; bool wide = false; };

Laid picture(const QString &path, const QString &to, const QSizeF &size) {
    QImageReader from(path);
    from.setAutoTransform(true);
    // More than a printer can show only takes memory.
    if (const QSize s = from.size(); s.isValid() && qMax(s.width(), s.height()) > 5200) from.setScaledSize(s.scaled(5200, 5200, Qt::KeepAspectRatio));
    const QImage image = from.read();
    if (image.isNull()) return {};
    const bool wide = image.width() > image.height();
    QPdfWriter pdf(to);
    pdf.setPageLayout(QPageLayout(QPageSize(size, QPageSize::Millimeter), wide ? QPageLayout::Landscape : QPageLayout::Portrait, QMarginsF(6, 6, 6, 6), QPageLayout::Millimeter));
    pdf.setResolution(300);
    QPainter paint(&pdf);
    if (!paint.isActive()) return {};
    paint.setRenderHint(QPainter::SmoothPixmapTransform);
    const QSizeF room = QSizeF(pdf.width(), pdf.height()), is = QSizeF(image.size()).scaled(room, Qt::KeepAspectRatio);
    paint.drawImage(QRectF(QPointF((room.width() - is.width()) / 2, (room.height() - is.height()) / 2), is), image);
    return {to, 1, wide};
}

Laid words(const QString &path, const QString &to, const QSizeF &size) {
    QFile f(path);
    if (f.size() > 8'000'000 || !f.open(QIODevice::ReadOnly)) return {};
    QPdfWriter pdf(to);
    pdf.setPageLayout(QPageLayout(QPageSize(size, QPageSize::Millimeter), QPageLayout::Portrait, QMarginsF(18, 18, 18, 18), QPageLayout::Millimeter));
    pdf.setResolution(300);
    QTextDocument text;
    text.setDocumentMargin(0);
    text.setDefaultFont(QFont(u"JetBrains Mono"_s, 10));
    text.documentLayout()->setPaintDevice(&pdf);
    text.setPageSize(QSizeF(pdf.width(), pdf.height()));
    text.setPlainText(QString::fromUtf8(f.readAll()));
    const int pages = text.pageCount();
    QPainter paint(&pdf);
    if (!paint.isActive()) return {};
    for (int i = 0; i < pages; ++i) {
        if (i) pdf.newPage();
        paint.save();
        paint.translate(0, -i * pdf.height());
        text.drawContents(&paint, QRectF(0, i * pdf.height(), pdf.width(), pdf.height()));
        paint.restore();
    }
    return {to, pages, false};
}

Laid document(const QString &path) {
    const QString said = QString::fromUtf8(shutIn(path, {u"/usr/bin/pdfinfo"_s, u"/in"_s}));
    static const QRegularExpression many(u"^Pages:\\s+(\\d+)"_s, QRegularExpression::MultilineOption), large(u"^Page size:\\s+([\\d.]+) x ([\\d.]+)"_s, QRegularExpression::MultilineOption), turned(u"^Page rot:\\s+(\\d+)"_s, QRegularExpression::MultilineOption);
    const auto size = large.match(said);
    return {path, many.match(said).captured(1).toInt(), (size.captured(1).toDouble() > size.captured(2).toDouble()) != (turned.match(said).captured(1).toInt() % 180 == 90)};
}
}

Paper::Paper(QObject *parent) : QObject(parent) { m_pool.setMaxThreadCount(1); }
Paper::~Paper() { m_pool.clear(); m_pool.waitForDone(); }
void Paper::setFiles(const QStringList &files) { if (files == m_files) return; m_files = files; emit filesChanged(); lay(); }
void Paper::setSize(const QSizeF &size) { if (size == m_size) return; m_size = size; emit filesChanged(); lay(); }

void Paper::lay() {
    if (m_files.isEmpty() || m_size.isEmpty()) return;
    m_busy = true;
    emit sheetsChanged();
    m_pool.clear();
    m_pool.start([this, turn = ++m_turn, files = m_files, size = m_size, dir = m_dir.path()] {
        QStringList ready;
        QVariantList sheets;
        for (int i = 0; i < files.size(); ++i) {
            const QString end = QFileInfo(files[i]).suffix().toLower(), to = dir + u"/%1-%2.pdf"_s.arg(turn).arg(i);
            const Laid one = end == u"pdf" ? document(files[i]) : QImageReader(files[i]).canRead() ? picture(files[i], to, size) : words(files[i], to, size);
            if (one.pages < 1) continue;
            ready << one.file;
            for (int n = 1; n <= one.pages && sheets.size() < 5000; ++n) sheets << QVariantMap{{u"file"_s, one.file}, {u"page"_s, n}, {u"wide"_s, one.wide}};
        }
        QMetaObject::invokeMethod(this, [this, turn, ready, sheets] {
            if (turn != m_turn) return;
            m_ready = ready; m_sheets = sheets; m_busy = false;
            emit sheetsChanged();
        });
    });
}
