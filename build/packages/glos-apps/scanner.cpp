#include "scanner.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QMutex>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QPointer>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QThreadPool>
#include <csignal>
using namespace Qt::StringLiterals;

namespace {
QMutex lock;
QImage growing; // for ScanPicture

const QRegularExpression Colour(u"colou?r"_s, QRegularExpression::CaseInsensitiveOption), Grey(u"gr[ae]y"_s, QRegularExpression::CaseInsensitiveOption),
    Feeder(u"adf|feeder"_s, QRegularExpression::CaseInsensitiveOption);

QString words(int code) { // scanimage ends with what SANE said
    switch (code) {
    case 3: return u"The scanner is busy"_s;
    case 6: return u"The paper is stuck"_s;
    case 7: return u"There is no paper in the feeder"_s;
    case 8: return u"The lid is open"_s;
    case 11: return u"This scanner may not be used"_s;
    default: return u"The scanner does not answer"_s;
    }
}
QImage open(const QVariantMap &page) {
    QImage i(page[u"file"_s].toString());
    const int dots = i.dotsPerMeterX();
    if (const int turn = page[u"turn"_s].toInt()) { i = i.transformed(QTransform().rotate(turn)); i.setDotsPerMeterX(dots); i.setDotsPerMeterY(dots); }
    return i;
}
}

QImage ScanPicture::requestImage(const QString &, QSize *size, const QSize &wanted) {
    QMutexLocker held(&lock);
    const QImage i = growing;
    held.unlock();
    if (size) *size = i.size();
    return i.isNull() || wanted.isEmpty() ? i : i.scaled(wanted, Qt::KeepAspectRatio, Qt::FastTransformation);
}

Scanner::Scanner(QObject *parent) : QObject(parent) {
    m_watch.setInterval(120);
    connect(&m_watch, &QTimer::timeout, this, &Scanner::read);
    connect(&m_scan, &QProcess::readyReadStandardOutput, this, [this] { while (m_scan.canReadLine()) { m_scan.readLine(); keep(); } }); // a page is there
    connect(&m_scan, &QProcess::finished, this, [this](int code, QProcess::ExitStatus how) { done(how == QProcess::NormalExit ? code : 1); });
    connect(&m_scan, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) done(1); });
    m_scan.setStandardErrorFile(QProcess::nullDevice());
}
Scanner::~Scanner() {
    m_scan.disconnect(this);
    // Told to stop, scanimage lets go of the scanner; killed, it may leave it hanging.
    if (m_scan.state() != QProcess::NotRunning) { kill(pid_t(m_scan.processId()), SIGINT); if (!m_scan.waitForFinished(2500)) m_scan.kill(); m_scan.waitForFinished(500); }
}

// Two looks side by side: the scanners of today, on the network or by cable, answer within a second or two. The older ones take longer.
void Scanner::look() {
    if (m_looks) return;
    m_all.clear();
    QByteArray old;
    if (QFile f(u"/etc/sane.d/dll.conf"_s); f.open(QIODevice::ReadOnly)) for (const QByteArray &line : f.readAll().split('\n'))
        if (const QByteArray w = line.trimmed(); !w.isEmpty() && !w.startsWith('#') && w != "airscan" && w != "escl" && w != "net" && w != "v4l") old += w + '\n';
    for (const auto &[kind, list] : {std::pair{u"/new"_s, QByteArray("airscan\n")}, std::pair{u"/old"_s, old}}) {
        QDir(m_dir.path()).mkpath(m_dir.path() + kind);
        QFile f(m_dir.path() + kind + u"/dll.conf"_s);
        if (f.open(QIODevice::WriteOnly)) f.write(list);
        f.close();
        auto *p = new QProcess(this);
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        if (!env.contains(u"SANE_CONFIG_DIR"_s)) env.insert(u"SANE_CONFIG_DIR"_s, m_dir.path() + kind + u':');
        p->setProcessEnvironment(env);
        p->setStandardErrorFile(QProcess::nullDevice());
        ++m_looks;
        connect(p, &QProcess::finished, this, [this, p] {
            --m_looks;
            for (const QString &line : QString::fromUtf8(p->readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts)) {
                QStringList is = line.split(u'\t');
                if (is.size() < 3) continue;
                const bool plain = is[1] == u"eSCL" || is[1] == u"WSD" || is[1] == u"Noname" || is[2].startsWith(is[1], Qt::CaseInsensitive);
                const QString says = (plain ? is[2] : is[1] + u' ' + is[2]).replace(u'_', u' ').simplified();
                if (std::none_of(m_all.cbegin(), m_all.cend(), [&](const QVariant &a) { return a.toMap()[u"says"_s] == says; })) m_all << QVariantMap{{u"name"_s, is[0]}, {u"says"_s, says}};
            }
            p->deleteLater();
            if (m_name.isEmpty() && !m_all.isEmpty()) setName(m_all[0].toMap()[u"name"_s].toString());
            emit allChanged();
        });
        connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { --m_looks; p->deleteLater(); emit allChanged(); } });
        p->start(u"scanimage"_s, {u"-f"_s, u"%d\t%v\t%m%n"_s});
    }
    emit allChanged();
}

void Scanner::setName(const QString &name) {
    if (name == m_name || m_busy) return;
    m_name = name; m_can.clear(); m_trouble.clear(); m_modes.clear(); m_sources.clear(); m_dots.clear(); m_most = 0;
    emit canChanged();
    emit busyChanged();
    ask();
}

void Scanner::ask() {
    if (m_asking) { m_asking->disconnect(this); m_asking->kill(); m_asking->deleteLater(); }
    m_asking = new QProcess(this);
    m_asking->setStandardErrorFile(QProcess::nullDevice());
    connect(m_asking, &QProcess::finished, this, [this](int code) {
        const QString said = QString::fromUtf8(m_asking->readAllStandardOutput());
        m_asking->deleteLater(); m_asking = nullptr;
        const auto list = [&](const char *name) {
            const auto m = QRegularExpression(u"^\\s+--%1[ =]\\[?=?\\(?([^\\n]*?)\\)?\\]? \\["_s.arg(QLatin1StringView(name)), QRegularExpression::MultilineOption).match(said);
            return m.captured(1).split(u'|', Qt::SkipEmptyParts);
        };
        m_modes = list("mode"); m_sources = list("source");
        const QStringList dots = list("resolution");
        if (dots.size() == 1 && dots[0].contains(u".."_s)) m_most = dots[0].section(u".."_s, 1).section(QRegularExpression(u"[^\\d]"_s), 0, 0).toInt();
        else for (const QString &d : dots) if (const int n = d.section(QRegularExpression(u"[^\\d]"_s), 0, 0).toInt()) m_dots << n;
        m_can = {{u"asked"_s, true}, {u"answers"_s, code == 0}, {u"colour"_s, !m_modes.filter(Colour).isEmpty()}, {u"feeder"_s, !m_sources.filter(Feeder).isEmpty()},
            {u"glass"_s, m_sources.isEmpty() || m_sources.filter(Feeder).size() < m_sources.size()}};
        if (code) m_trouble = words(code);
        emit canChanged();
        emit busyChanged();
    });
    m_asking->start(u"scanimage"_s, {u"-d"_s, m_name, u"-A"_s});
}

void Scanner::scan(bool colour, int fine, bool feeder) {
    if (m_busy || m_name.isEmpty()) return;
    QStringList with{u"-d"_s, m_name, u"--format=pnm"_s};
    const QStringList modes = m_modes.filter(colour ? Colour : Grey);
    if (!modes.isEmpty()) with << u"--mode"_s << modes[0];
    m_dpi = m_most ? qMin(fine, m_most) : fine;
    if (!m_dots.isEmpty()) m_dpi = *std::min_element(m_dots.cbegin(), m_dots.cend(), [&](int a, int b) { return qAbs(a - fine) < qAbs(b - fine); });
    if (m_most || !m_dots.isEmpty()) with << u"--resolution"_s << QString::number(m_dpi);
    QStringList from = m_sources.filter(Feeder);
    if (feeder) { if (const QStringList one = from.filter(QRegularExpression(u"^(?!.*(duplex|both))"_s, QRegularExpression::CaseInsensitiveOption)); !one.isEmpty()) from = one; }
    else { const QStringList feeders = from; from.clear(); for (const QString &s : m_sources) if (!feeders.contains(s)) from << s; }
    if (!from.isEmpty()) with << u"--source"_s << from[0];
    if (!feeder || m_sources.filter(Feeder).isEmpty()) with << u"--batch-count=1"_s;
    m_feeder = feeder;
    ++m_run; m_next = 1; m_before = int(m_pages.size()); m_stopped = false; m_trouble.clear(); m_busy = true;
    with << u"--batch=%1/%2-%d.pnm"_s.arg(m_dir.path()).arg(m_run) << u"--batch-print"_s;
    m_part = 0; m_rows = 0; m_rest.clear(); m_image = {};
    { QMutexLocker held(&lock); growing = {}; }
    emit grew();
    emit busyChanged();
    m_scan.start(u"scanimage"_s, with);
    m_watch.start();
}
void Scanner::stop() {
    if (!m_busy) return;
    m_stopped = true;
    if (m_scan.state() != QProcess::NotRunning) kill(pid_t(m_scan.processId()), SIGINT);
}

// Takes in what has been added to the page since the last time.
void Scanner::read() {
    if (!m_file.isOpen()) {
        const QString name = u"%1/%2-%3.pnm"_s.arg(m_dir.path()).arg(m_run).arg(m_next);
        m_file.setFileName(QFile::exists(name + u".part"_s) ? name + u".part"_s : name);
        if (!m_file.exists() || !m_file.open(QIODevice::ReadOnly)) return;
        m_rest.clear(); m_image = {}; m_rows = 0;
    }
    m_rest += m_file.readAll();
    if (m_image.isNull()) {
        static const QRegularExpression head(u"^P([456])\\s+(?:#[^\\n]*\\n)*(\\d+)\\s+(\\d+)(?:\\s+(\\d+))?\\s"_s);
        const auto m = head.match(QString::fromLatin1(m_rest.left(400)));
        if (!m.hasMatch()) return;
        const int kind = m.captured(1).toInt(), w = m.captured(2).toInt(), h = m.captured(3).toInt();
        // Lines have no size of the most white in them, so there the header ends after the height.
        const qsizetype from = kind == 4 ? m.capturedEnd(3) + 1 : m.capturedEnd();
        if (w < 1 || h < 1 || w > 30000 || h > 60000 || m.captured(4).toInt() > 255) return;
        m_image = QImage(w, h, kind == 6 ? QImage::Format_RGB888 : kind == 5 ? QImage::Format_Grayscale8 : QImage::Format_Mono);
        if (m_image.isNull()) return;
        m_bits = kind;
        if (kind == 4) m_image.setColorTable({qRgb(255, 255, 255), qRgb(0, 0, 0)});
        kind == 4 ? m_image.fill(0) : m_image.fill(Qt::white);
        m_line = kind == 6 ? w * 3 : kind == 5 ? w : (w + 7) / 8;
        m_rest.remove(0, from);
    }
    const int rows = int(qMin<qsizetype>(m_image.height() - m_rows, m_rest.size() / m_line));
    if (rows < 1) return;
    for (int i = 0; i < rows; ++i) memcpy(m_image.scanLine(m_rows + i), m_rest.constData() + qsizetype(i) * m_line, size_t(m_line));
    m_rows += rows;
    m_rest.remove(0, qsizetype(rows) * m_line);
    m_part = double(m_rows) / m_image.height();
    m_ratio = double(m_image.width()) / m_image.height();
    const QImage seen = m_image.scaled(900, 1300, Qt::KeepAspectRatio, Qt::FastTransformation);
    { QMutexLocker held(&lock); growing = seen; }
    ++m_grown;
    emit grew();
}

void Scanner::keep() { // the page is whole
    read();
    m_file.close();
    QFile::remove(u"%1/%2-%3.pnm"_s.arg(m_dir.path()).arg(m_run).arg(m_next));
    const QString to = u"%1/%2-%3.jpg"_s.arg(m_dir.path()).arg(m_run).arg(m_next++);
    if (m_image.isNull() || m_rows < 1) return;
    if (m_rows < m_image.height()) m_image = m_image.copy(0, 0, m_image.width(), m_rows);
    // A feeder gives the longest sheet it can take. What is empty below a usual one goes.
    if (const int usual = qRound(297 / 25.4 * m_dpi); m_feeder && m_image.height() > usual + 4) {
        const QImage tail = m_image.copy(0, usual, m_image.width(), m_image.height() - usual).scaled(64, 64, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8);
        bool empty = true;
        for (int y = 0; empty && y < tail.height(); ++y) for (int x = 0; x < tail.width(); ++x) if (tail.constScanLine(y)[x] < 232) { empty = false; break; }
        if (empty) m_image = m_image.copy(0, 0, m_image.width(), usual);
    }
    m_image.setDotsPerMeterX(qRound(m_dpi / 0.0254)); m_image.setDotsPerMeterY(qRound(m_dpi / 0.0254));
    if (!m_image.save(to, "jpg", 92)) { m_trouble = u"There is no room on the disk"_s; m_image = {}; return; }
    m_pages << QVariantMap{{u"file"_s, to}, {u"turn"_s, 0}, {u"ratio"_s, double(m_image.width()) / m_image.height()}};
    m_image = {}; m_rows = 0; m_part = 0;
    emit pagesChanged();
}

void Scanner::done(int code) {
    if (!m_busy) return;
    m_watch.stop();
    m_file.close();
    m_image = {}; m_rest.clear(); m_part = 0;
    m_busy = false;
    if (m_pages.size() == m_before && !m_stopped && m_trouble.isEmpty()) m_trouble = words(code);
    for (const QString &f : QDir(m_dir.path()).entryList({u"*.part"_s, u"*.pnm"_s})) QFile::remove(m_dir.filePath(f));
    emit grew();
    emit busyChanged();
}

void Scanner::turn(int page) {
    if (page < 0 || page >= m_pages.size()) return;
    QVariantMap p = m_pages[page].toMap();
    p[u"turn"_s] = (p[u"turn"_s].toInt() + 90) % 360; p[u"ratio"_s] = 1 / p[u"ratio"_s].toDouble();
    m_pages[page] = p;
    emit pagesChanged();
}
void Scanner::drop(int page) {
    if (page < 0 || page >= m_pages.size()) return;
    QFile::remove(m_pages.takeAt(page).toMap()[u"file"_s].toString());
    emit pagesChanged();
}

void Scanner::save(const QString &kind) {
    if (m_saving || m_busy || m_pages.isEmpty()) return;
    m_saving = true;
    emit busyChanged();
    const QString dir = QStandardPaths::writableLocation(kind == u"pdf" ? QStandardPaths::DocumentsLocation : QStandardPaths::PicturesLocation);
    const QString name = dir + u"/Scan "_s + QDateTime::currentDateTime().toString(u"yyyy-MM-dd HH.mm"_s);
    QThreadPool::globalInstance()->start([me = QPointer(this), kind, dir, name, pages = m_pages] {
        QDir().mkpath(dir);
        const auto free = [&](const QString &end) { QString to = name + end; for (int n = 2; QFile::exists(to); ++n) to = name + u" (%1)"_s.arg(n) + end; return to; };
        QStringList files;
        bool well = true;
        if (kind == u"pdf") {
            const QString to = free(u".pdf"_s);
            QPdfWriter pdf(to);
            pdf.setTitle(QFileInfo(to).completeBaseName());
            pdf.setResolution(300);
            QPainter paint;
            for (int i = 0; well && i < pages.size(); ++i) {
                const QImage image = open(pages[i].toMap());
                if (image.isNull()) { well = false; break; }
                const QSizeF mm(image.width() * 1000. / image.dotsPerMeterX(), image.height() * 1000. / image.dotsPerMeterX());
                pdf.setPageLayout(QPageLayout(QPageSize(mm, QPageSize::Millimeter, {}, QPageSize::ExactMatch), QPageLayout::Portrait, QMarginsF()));
                if (i == 0) well = paint.begin(&pdf); else pdf.newPage();
                if (well) paint.drawImage(QRectF(0, 0, pdf.width(), pdf.height()), image);
            }
            well = paint.end() && well && QFileInfo(to).size() > 0;
            files << to;
        } else for (int i = 0; well && i < pages.size(); ++i) {
            const QString to = free(pages.size() > 1 ? u" page %1.jpg"_s.arg(i + 1) : u".jpg"_s);
            const QVariantMap p = pages[i].toMap();
            well = p[u"turn"_s].toInt() ? open(p).save(to, "jpg", 92) : QFile::copy(p[u"file"_s].toString(), to);
            files << to;
        }
        if (!well) { for (const QString &f : files) QFile::remove(f); files.clear(); }
        QMetaObject::invokeMethod(qApp, [me, files] {
            if (!me) return;
            me->m_saving = false;
            me->m_trouble = files.isEmpty() ? u"It could not be saved"_s : QString();
            emit me->busyChanged();
            emit me->saved(files);
        });
    });
}
