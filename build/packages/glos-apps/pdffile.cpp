#include "pdffile.h"
#include "still.h"
#include <QClipboard>
#include <QGuiApplication>
#include <QRegularExpression>
#include <QXmlStreamReader>
using namespace Qt::StringLiterals;

PdfFile::PdfFile(QObject *parent) : QObject(parent) { m_pool.setMaxThreadCount(1); }
PdfFile::~PdfFile() { if (m_off) *m_off = true; m_pool.clear(); m_pool.waitForDone(); }

void PdfFile::open(const QString &path, const QString &password) {
    if (m_off) *m_off = true;
    m_off = std::make_shared<std::atomic_bool>(false);
    m_path = path; m_how = u"reading"_s; m_pages.clear(); m_words.clear(); m_told = 0;
    emit changed();
    m_pool.start([this, off = m_off, path, password] {
        const QStringList key = password.isEmpty() ? QStringList() : QStringList{u"-upw"_s, password};
        QByteArray wrong;
        const QString said = QString::fromUtf8(shutIn(path, QStringList{u"/usr/bin/pdfinfo"_s} + key + QStringList{u"-f"_s, u"1"_s, u"-l"_s, u"99999"_s, u"/in"_s}, off.get(), &wrong));
        static const QRegularExpression size(u"^Page\\s+(\\d+) (size|rot):\\s+([\\d.]+)(?: x ([\\d.]+))?"_s, QRegularExpression::MultilineOption);
        QVariantList pages;
        QSet<int> turned;
        QList<QSizeF> sizes;
        for (auto i = size.globalMatch(said); i.hasNext();) {
            const auto m = i.next();
            if (m.captured(2) == u"size") sizes << QSizeF(qBound(1.0, m.captured(3).toDouble(), 20000.0), qBound(1.0, m.captured(4).toDouble(), 20000.0));
            else if (m.captured(3).toInt() % 180 == 90) turned << m.captured(1).toInt() - 1;
        }
        for (int i = 0; i < sizes.size(); ++i) { const QSizeF s = turned.contains(i) ? sizes[i].transposed() : sizes[i]; pages << QVariantMap{{u"w"_s, s.width()}, {u"h"_s, s.height()}}; }
        const QString how = !pages.isEmpty() ? u"ready"_s : wrong.contains("password") ? (password.isEmpty() ? u"locked"_s : u"wrong"_s) : u"bad"_s;
        if (*off) return;
        Stills::know(path, password, turned);
        QMetaObject::invokeMethod(this, [this, off, how, pages] { if (*off) return; m_how = how; m_pages = pages; m_words.resize(pages.size()); emit changed(); });
        // The words come after it, a hundred pages at a time.
        for (int from = 0; from < pages.size() && !*off; from += 100) {
            const auto words = parse(shutIn(path, QStringList{u"/usr/bin/pdftotext"_s} + key + QStringList{u"-bbox-layout"_s, u"-f"_s, QString::number(from + 1), u"-l"_s, QString::number(qMin<qsizetype>(from + 100, pages.size())), u"/in"_s, u"-"_s}, off.get()));
            QMetaObject::invokeMethod(this, [this, off, words, from] {
                if (*off) return;
                for (int i = 0; i < words.size() && from + i < m_words.size(); ++i) m_words[from + i] = words[i];
                m_told = int(qMin<qsizetype>(from + 100, m_pages.size()));
                emit wordsCame();
                if (!m_find.isEmpty() && m_hits.size() < 2000) { m_hits += search(words, from, m_find, 2000 - int(m_hits.size())); emit hitsChanged(); }
            });
        }
    });
}

QList<QList<PdfFile::Word>> PdfFile::parse(const QByteArray &said) {
    QList<QList<Word>> pages;
    QXmlStreamReader x(said);
    int line = 0;
    while (!x.atEnd()) {
        if (x.readNext() != QXmlStreamReader::StartElement) continue;
        if (x.name() == "page"_L1) { pages << QList<Word>(); line = 0; }
        else if (x.name() == "line"_L1) ++line;
        else if (x.name() == "word"_L1 && !pages.isEmpty()) {
            const auto a = x.attributes();
            const QPointF from(a.value("xMin"_L1).toDouble(), a.value("yMin"_L1).toDouble()), to(a.value("xMax"_L1).toDouble(), a.value("yMax"_L1).toDouble());
            pages.last() << Word{QRectF(from, to).normalized(), x.readElementText(), line};
        }
    }
    return pages;
}

QVariantList PdfFile::search(const QList<QList<Word>> &pages, int first, const QString &what, int most) {
    QVariantList hits;
    const QString need = what.simplified();
    if (need.isEmpty()) return hits;
    for (int p = 0; p < pages.size() && hits.size() < most; ++p) {
        QString all;
        QList<int> starts;
        for (const Word &w : pages[p]) { starts << int(all.size()); all += w.text + u' '; }
        for (qsizetype at = 0; hits.size() < most && (at = all.indexOf(need, at, Qt::CaseInsensitive)) >= 0; at += need.size()) {
            QVariantList boxes;
            const qsizetype end = at + need.size();
            for (auto i = std::upper_bound(starts.cbegin(), starts.cend(), at) - starts.cbegin() - 1; i < starts.size() && starts[i] < end; ++i) {
                // Only a part of a word: about as much of its width.
                const Word &w = pages[p][i];
                const qreal n = qMax<qsizetype>(1, w.text.size()), a = qMax<qsizetype>(0, at - starts[i]) / n, b = qMin<qreal>(n, end - starts[i]) / n;
                const bool tall = w.box.height() > w.box.width() * 1.5 && n > 1; // written downwards
                boxes << (tall ? QRectF(w.box.x(), w.box.y() + a * w.box.height(), w.box.width(), (b - a) * w.box.height()) : QRectF(w.box.x() + a * w.box.width(), w.box.y(), (b - a) * w.box.width(), w.box.height()));
            }
            hits << QVariantMap{{u"page"_s, first + p}, {u"boxes"_s, boxes}};
        }
    }
    return hits;
}
void PdfFile::find(const QString &text) {
    m_find = text.simplified();
    m_hits = search(m_words, 0, m_find, 2000);
    emit hitsChanged();
}

int PdfFile::wordAt(int page, qreal x, qreal y, bool near) const {
    if (page < 0 || page >= m_words.size()) return -1;
    int best = -1;
    qreal least = 1e18;
    for (int i = 0; i < m_words[page].size(); ++i) {
        const QRectF &b = m_words[page][i].box;
        if (b.adjusted(-1, -1, 1, 1).contains(x, y)) return i;
        // Above all, the same line; then what is nearest in it.
        const qreal dx = qMax(0.0, qMax(b.left() - x, x - b.right())), dy = qMax(0.0, qMax(b.top() - y, y - b.bottom())), far = dx * dx + dy * dy * 40;
        if (far < least) { least = far; best = i; }
    }
    return near ? best : -1;
}
QVariantList PdfFile::boxes(int page, int from, int to) const {
    QVariantList all;
    if (page < 0 || page >= m_words.size()) return all;
    const auto &words = m_words[page];
    QRectF now;
    int line = -1;
    for (int i = qMax(0, from); i <= to && i < words.size(); ++i) {
        if (words[i].line != line) { if (!now.isNull()) all << now; now = words[i].box; line = words[i].line; }
        else now |= words[i].box;
    }
    if (!now.isNull()) all << now;
    return all;
}
QString PdfFile::text(int page, int word, int lastPage, int lastWord) const {
    QString all;
    for (int p = qMax(0, page); p <= lastPage && p < m_words.size(); ++p) {
        const auto &words = m_words[p];
        int line = -1;
        for (int i = p == page ? qMax(0, word) : 0; i < words.size() && (p < lastPage || i <= lastWord); ++i) {
            if (!all.isEmpty()) all += words[i].line == line ? u' ' : u'\n';
            all += words[i].text; line = words[i].line;
        }
    }
    return all;
}
QString PdfFile::linkAt(int page, qreal x, qreal y) const {
    const int i = wordAt(page, x, y, false);
    if (i < 0) return {};
    static const QRegularExpression link(u"(?:https?://|www\\.)[^\\s<>\"]+"_s, QRegularExpression::CaseInsensitiveOption), end(u"[.,;:!?)\\]}'\u201d\u2019]+$"_s);
    QString l = link.match(m_words[page][i].text).captured(0).remove(end);
    return l.startsWith("www."_L1, Qt::CaseInsensitive) ? u"https://"_s + l : l;
}
void PdfFile::copy(const QString &text) const { if (!text.isEmpty()) QGuiApplication::clipboard()->setText(text); }
