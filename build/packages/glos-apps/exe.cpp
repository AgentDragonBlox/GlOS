#include "exe.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QProcess>
#include <QRegularExpression>
#include <QtEndian>

using namespace Qt::StringLiterals;

namespace {
// Reads numbers from a place in the file. Past the end there are only noughts.
struct Bytes {
    const QByteArray &all;
    QFile *file = nullptr; // with one, only the parts that are asked for are read from it
    quint16 two(quint64 at) const { const QByteArray d = part(at, 2); return d.isEmpty() ? 0 : qFromLittleEndian<quint16>(d.constData()); }
    quint32 four(quint64 at) const { const QByteArray d = part(at, 4); return d.isEmpty() ? 0 : qFromLittleEndian<quint32>(d.constData()); }
    QByteArray part(quint64 at, quint64 size) const {
        const quint64 most = file ? file->size() : all.size();
        if (at > most || size > most - at) return {};
        if (!file) return QByteArray::fromRawData(all.constData() + at, qsizetype(size));
        const QByteArray d = file->seek(qint64(at)) ? file->read(qint64(size)) : QByteArray();
        return quint64(d.size()) == size ? d : QByteArray(); // the file can shrink while it is read
    }
};

struct Resources {
    Bytes b;
    quint64 base = 0; // where they start in the file
    QList<std::array<quint32, 4>> sections; // address, size, place in the file, size there

    quint64 place(quint32 address) const {
        for (const auto &s : sections)
            if (address >= s[0] && address - s[0] < s[3]) return quint64(s[2]) + (address - s[0]);
        return 0;
    }
    // A folder is 16 bytes and then 8 for each entry: a number or a name, and where it goes.
    QList<std::pair<quint32, quint32>> entries(quint32 at) const {
        QList<std::pair<quint32, quint32>> out;
        const int n = qMin(b.two(base + at + 12) + b.two(base + at + 14), 4096);
        for (int i = 0; i < n; ++i) out << std::pair{b.four(base + at + 16 + 8 * i), b.four(base + at + 20 + 8 * i)};
        return out;
    }
    QByteArray leaf(quint32 to) const { // the first language there is
        for (int deep = 0; deep < 3 && (to & 0x80000000u); ++deep) {
            const auto inside = entries(to & 0x7fffffffu);
            if (inside.isEmpty()) return {};
            to = inside.first().second;
        }
        if (to & 0x80000000u) return {};
        const quint64 at = place(b.four(base + to));
        const quint32 size = b.four(base + to + 4);
        return at && size < 32u << 20 ? b.part(at, size) : QByteArray();
    }
    bool find(quint32 pe) { // whether there are any
        const quint16 count = qMin<quint16>(b.two(pe + 6), 96), optional = b.two(pe + 20), magic = b.two(pe + 24);
        for (int i = 0; i < count; ++i) {
            const quint64 at = quint64(pe) + 24 + optional + 40 * i;
            sections << std::array<quint32, 4>{b.four(at + 12), b.four(at + 8), b.four(at + 20), b.four(at + 16)};
        }
        const quint32 where = b.four(quint64(pe) + 24 + (magic == 0x20b ? 112 : 96) + 16);
        return where && (base = place(where));
    }
    quint32 kind(quint32 id) const {
        for (const auto &[which, to] : entries(0)) if (which == id && (to & 0x80000000u)) return to & 0x7fffffffu;
        return 0;
    }
};

QString told(const QByteArray &version, const char *key) {
    QByteArray wide;
    for (const char *c = key; *c; ++c) wide += QByteArray(c, 1) + QByteArray(1, '\0');
    wide += QByteArray(2, '\0');
    qsizetype at = version.indexOf(wide);
    if (at < 0) return {};
    at = (at + wide.size() + 3) & ~qsizetype(3);
    QString out;
    for (; at + 1 < version.size() && out.size() < 200; at += 2) {
        const char16_t c = qFromLittleEndian<quint16>(version.constData() + at);
        if (!c) break;
        out += QChar(c);
    }
    static const QRegularExpression odd(u"[\\p{C}\\s]+"_s);
    return out.replace(odd, u" "_s).trimmed();
}

// The largest and most colourful picture of the first icon.
QImage picture(const Resources &res) {
    const quint32 groups = res.kind(14), icons = res.kind(3);
    if (!groups || !icons) return {};
    const auto all = res.entries(groups);
    if (all.isEmpty()) return {};
    const QByteArray group = res.leaf(all.first().second);
    const Bytes g{group};
    int best = -1, most = 0;
    for (int i = 0, n = qMin<int>(g.two(4), 64); i < n && 6 + 14 * (i + 1) <= group.size(); ++i) {
        const int wide = quint8(group[6 + 14 * i]) ? quint8(group[6 + 14 * i]) : 256, score = wide * 64 + qMin<int>(g.two(6 + 14 * i + 6), 32);
        if (score > most) { most = score; best = i; }
    }
    if (best < 0) return {};
    const quint16 number = g.two(6 + 14 * best + 12);
    for (const auto &[which, to] : res.entries(icons)) {
        if (which != number) continue;
        const QByteArray data = res.leaf(to);
        if (data.isEmpty()) return {};
        if (data.startsWith("\x89PNG")) return QImage::fromData(data, "PNG");
        // An icon file with this one picture in it.
        QByteArray one("\0\0\1\0\1\0", 6);
        one += group.mid(6 + 14 * best, 8);
        quint32 size = qToLittleEndian(quint32(data.size())), at = qToLittleEndian(22u);
        one.append(reinterpret_cast<const char *>(&size), 4).append(reinterpret_cast<const char *>(&at), 4).append(data);
        return QImage::fromData(one, "ICO");
    }
    return {};
}
}

QString Exe::tidy(QString name) {
    static const QRegularExpression extra(u"\\([^()]*\\b(x64|x86|amd64|win ?(32|64)|(32|64)[- ]?bit)\\b[^()]*\\)|\\b(web ?|online |offline )?(setup|install(er|ation|shield)?|wizard|bootstrapper)\\b|\\(?\\b(x64|x86|amd64|win ?(32|64)|(32|64)[- ]?bit|windows)\\b\\)?|\\bv?\\d+(\\.\\d+)+\\w*\\b"_s, QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression edges(u"^[\\s\\-_.,()]+|[\\s\\-_.,(]+$"_s), many(u"\\s{2,}"_s), ends(u"[\\s\\-]+(for|version|package)$"_s, QRegularExpression::CaseInsensitiveOption);
    name = name.replace(extra, u" "_s).replace(u"()"_s, u""_s).replace(many, u" "_s).trimmed();
    return name.replace(edges, u""_s).replace(ends, u""_s).left(60).trimmed();
}
QString Exe::idOf(const QString &name) {
    static const QRegularExpression rest(u"[^a-z0-9]+"_s), edges(u"^-+|-+$"_s);
    QString id = name.normalized(QString::NormalizationForm_KD).toLower().replace(u"+"_s, u"p"_s).replace(rest, u"-"_s).replace(edges, u""_s).left(40);
    // A name without any of those letters still needs one of its own.
    return id.isEmpty() ? u"app-"_s + QString::fromLatin1(QCryptographicHash::hash(name.toUtf8(), QCryptographicHash::Sha256).toHex().left(10)) : id;
}

Exe Exe::parse(const QByteArray &all, const QString &fileName) {
    Exe out;
    const Bytes b{all};
    QString base = fileName.section(u'/', -1);
    base = base.left(base.lastIndexOf(u'.')).replace(u'_', u' ');
    const auto finish = [&](const QString &told) {
        out.name = tidy(told);
        if (out.name.isEmpty()) { // files are often called foo-1.2-setup
            out.name = tidy(QString(base).replace(QRegularExpression(u"(?<=\\D)[-.\\s]+v?\\d+(\\.\\d+)*(?=\\D|$)"_s), u" "_s).replace(u'.', u' '));
            if (out.name.isEmpty()) out.name = base.trimmed().isEmpty() ? u"Windows app"_s : base.trimmed().left(60);
        }
        out.id = idOf(out.name);
        return out;
    };
    if (all.startsWith("\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1")) {
        if (!fileName.endsWith(u".msi"_s, Qt::CaseInsensitive)) return out; // Word and Excel once kept their files like this too
        out.msi = true; out.what = Setup;
        return finish({});
    }
    if (!all.startsWith("MZ")) return out;
    const quint32 pe = b.four(0x3c);
    if (b.part(pe, 4) != QByteArray("PE\0\0", 4)) { out.what = TooOld; return finish({}); }
    const quint16 machine = b.two(pe + 4);
    if (b.two(pe + 22) & 0x2000) return out; // a library
    out.what = machine == 0x8664 || machine == 0x014c ? App : machine == 0xaa64 || machine == 0x01c4 ? Arm : Nothing;
    if (out.what == Nothing) return out;

    Resources res{b, 0, {}};
    QString product, does;
    QByteArray manifest;
    if (res.find(pe)) {
        if (const quint32 at = res.kind(16)) if (const auto all16 = res.entries(at); !all16.isEmpty()) {
            const QByteArray version = res.leaf(all16.first().second);
            product = told(version, "ProductName"); does = told(version, "FileDescription");
            out.maker = told(version, "CompanyName"); out.version = told(version, "ProductVersion");
        }
        if (const quint32 at = res.kind(24)) if (const auto all24 = res.entries(at); !all24.isEmpty()) manifest = res.leaf(all24.first().second);
        out.icon = picture(res);
    }
    // One that installs gives itself away by its name, by what made it, or by asking for the administrator.
    static const QRegularExpression says(u"\\b(set ?up|install(er|ation)?|wizard)\\b"_s, QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression called(u"(set-?up|install)(?!ed)"_s, QRegularExpression::CaseInsensitiveOption);
    const auto has = [&](const char *mark) { return all.contains(mark); };
    if (called.match(base).hasMatch() || says.match(product).hasMatch() || says.match(does).hasMatch() || has("Nullsoft.NSIS") || has("NullsoftInst") || has("Inno Setup") || has("JR.Inno.Setup")
        || has(".wixburn") || has("InstallShield") || has("WiseMain") || (manifest.contains("requireAdministrator") && all.size() < 60 * 1024 * 1024))
        out.what = Setup;
    // Tools that make installers sometimes leave their own name.
    static const QRegularExpression tools(u"^(inno setup|nsis|nullsoft|installshield|microsoft.{0,3} windows.{0,3} operating system|7-zip sfx|setup/uninstall)$"_s, QRegularExpression::CaseInsensitiveOption);
    if (tools.match(product).hasMatch()) product.clear();
    return finish(!tidy(product).isEmpty() ? product : does);
}

std::pair<QString, QString> Exe::link(const QByteArray &all) {
    const Bytes b{all};
    if (b.four(0) != 0x4c || b.four(4) != 0x00021401) return {};
    const quint32 flags = b.four(0x14);
    const auto wide = [&](quint64 at, int most) {
        QString out;
        for (; out.size() < most; at += 2) { const quint16 c = b.two(at); if (!c) break; out += QChar(c); }
        return out;
    };
    quint64 at = 0x4c;
    if (flags & 1) at += 2 + b.two(at);
    QString target, picture;
    if (flags & 2) {
        const quint32 size = b.four(at), head = b.four(at + 4);
        if (b.four(at + 8) & 1) {
            if (head >= 0x24 && b.four(at + 28)) target = wide(at + b.four(at + 28), 1000);
            else {
                const QByteArray rest = b.part(at + b.four(at + 16), qMin<quint64>(1000, all.size() - qMin<quint64>(all.size(), at + b.four(at + 16))));
                target = QString::fromLocal8Bit(rest.left(rest.indexOf('\0')));
            }
        }
        at += size;
    }
    for (int i = 2; i <= 6; ++i) { // name, path from here, folder, words, picture
        if (!(flags & (1u << i))) continue;
        const int n = b.two(at);
        at += 2;
        if (i == 6) picture = flags & 0x80 ? wide(at, n) : QString::fromLocal8Bit(b.part(at, n));
        at += flags & 0x80 ? 2 * n : n;
    }
    return {target, picture};
}
QString Exe::inside(const QString &c, const QString &windows) {
    if (!windows.startsWith(u"c:\\"_s, Qt::CaseInsensitive)) return {};
    const QString root = QFileInfo(c).canonicalFilePath();
    if (root.isEmpty()) return {};
    QString at = root;
    for (const QString &part : windows.mid(3).split(u'\\', Qt::SkipEmptyParts)) {
        if (part == u"." || part == u".." || part.contains(u'/')) return {};
        if (QFileInfo::exists(at + u'/' + part)) { at += u'/' + part; continue; }
        const QStringList all = QDir(at).entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
        const auto same = std::find_if(all.begin(), all.end(), [&](const QString &n) { return !n.compare(part, Qt::CaseInsensitive); });
        if (same == all.end()) return {};
        at += u'/' + *same;
    }
    const QFileInfo f(at);
    return f.isFile() && f.canonicalFilePath().startsWith(root + u'/') ? f.canonicalFilePath() : QString();
}

QImage Exe::face(const QString &path) {
    QFile f(path);
    if (!QFileInfo(path).isFile() || !f.open(QIODevice::ReadOnly)) return {};
    const QByteArray none;
    const Bytes b{none, &f};
    const quint32 pe = b.four(0x3c);
    if (b.two(0) != 0x5a4d || b.four(pe) != 0x4550) return {};
    Resources res{b, 0, {}};
    return res.find(pe) ? picture(res) : QImage();
}
Exe Exe::read(const QString &path) {
    QFile f(path);
    if (!QFileInfo(path).isFile() || !f.open(QIODevice::ReadOnly)) return {};
    // Installers can be gigabytes. What they say about themselves is near the start; the rest is only mapped, not read.
    const qint64 size = f.size(), most = 64 << 20;
    QByteArray all;
    if (const uchar *p = f.map(0, qMin(size, most))) all = QByteArray(reinterpret_cast<const char *>(p), qMin(size, most)); // a copy, as the file can shrink while it is read
    else all = f.read(most);
    Exe out = parse(all, path);
    if (!out.msi) return out;
    QProcess file;
    file.setProcessEnvironment([] { auto e = QProcessEnvironment::systemEnvironment(); e.insert(u"LC_ALL"_s, u"C.UTF-8"_s); return e; }());
    file.start(u"file"_s, {u"-b"_s, u"--"_s, path});
    if (!file.waitForFinished(4000)) return out;
    const QString said = QString::fromUtf8(file.readAllStandardOutput());
    static const QRegularExpression subject(u"Subject: (.*?), (Author|Keywords|Comments|Template|Last)"_s), author(u"Author: (.*?), (Keywords|Comments|Template|Last|Revision|Create|Name)"_s);
    if (const QString n = tidy(subject.match(said).captured(1)); !n.isEmpty()) { out.name = n; out.id = idOf(n); }
    out.maker = author.match(said).captured(1).trimmed().left(100);
    return out;
}
