#include "picker.h"
#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QQmlComponent>
#include <QTemporaryFile>
#include <QTimeZone>
#include <QUrl>

using namespace Qt::StringLiterals;

// The shapes the portal sends: a filter is (name, [(0 for "*.png" or 1 for "image/png", word)]), a choice is (id, value).
struct Look { uint how = 0; QString word; };
struct Sieve { QString name; QList<Look> looks; };
struct Choice { QString id, value; };
struct Offer { QString id, label; QList<Choice> values; QString value; };
Q_DECLARE_METATYPE(Look) Q_DECLARE_METATYPE(Sieve) Q_DECLARE_METATYPE(Choice) Q_DECLARE_METATYPE(Offer)
QDBusArgument &operator<<(QDBusArgument &a, const Look &l) { a.beginStructure(); a << l.how << l.word; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Look &l) { a.beginStructure(); a >> l.how >> l.word; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const Sieve &s) { a.beginStructure(); a << s.name << s.looks; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Sieve &s) { a.beginStructure(); a >> s.name >> s.looks; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const Choice &c) { a.beginStructure(); a << c.id << c.value; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Choice &c) { a.beginStructure(); a >> c.id >> c.value; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const Offer &o) { a.beginStructure(); a << o.id << o.label << o.values << o.value; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Offer &o) { a.beginStructure(); a >> o.id >> o.label >> o.values >> o.value; a.endStructure(); return a; }

namespace {
constexpr auto Service = "org.freedesktop.impl.portal.desktop.glos";
template <class T> T from(const QVariant &v) { return v.canConvert<QDBusArgument>() ? qdbus_cast<T>(v.value<QDBusArgument>()) : v.value<T>(); }
// "*.[pP][nN][gG]" is how some apps say that capitals do not matter. We never let them matter.
QString simple(const QString &look) {
    QString out;
    for (int i = 0; i < look.size(); ++i)
        if (look[i] == u'[' && i + 3 < look.size() && look[i + 3] == u']' && look[i + 1].toLower() == look[i + 2].toLower()) { out += look[i + 1].toLower(); i += 3; }
        else out += look[i];
    return out;
}
}

QString Picker::pathOf(const QVariant &said) {
    QByteArray b = said.toByteArray();
    if (const auto end = b.indexOf('\0'); end >= 0) b.truncate(end);
    return QFile::decodeName(b);
}
QString Picker::plain(QString label) {
    label.replace(u"__"_s, u"\x1"_s).remove(u'_').replace(u"\x1"_s, u"_"_s);
    return label;
}
QList<Picker::Filter> Picker::filtersOf(const QVariant &said) {
    QList<Filter> all;
    for (const auto &s : from<QList<Sieve>>(said)) {
        Filter f{s.name, {}};
        for (const auto &l : s.looks) f.looks << (l.how == 0 ? simple(l.word) : l.word);
        all << f;
    }
    return all;
}

Picker::Picker(QQmlApplicationEngine *engine) : QObject(engine), m_engine(engine) {
    qDBusRegisterMetaType<Look>(); qDBusRegisterMetaType<QList<Look>>();
    qDBusRegisterMetaType<Sieve>(); qDBusRegisterMetaType<QList<Sieve>>();
    qDBusRegisterMetaType<Choice>(); qDBusRegisterMetaType<QList<Choice>>();
    qDBusRegisterMetaType<Offer>(); qDBusRegisterMetaType<QList<Offer>>();
    // It stays a while, so that a second question opens at once, and then makes room.
    m_idle.setSingleShot(true);
    m_idle.setInterval(120000);
    new PrintDoor(this, engine);
    connect(&m_idle, &QTimer::timeout, qApp, &QCoreApplication::quit);
    m_idle.start();
}
bool Picker::start() {
    auto bus = QDBusConnection::sessionBus();
    return bus.registerObject(u"/org/freedesktop/portal/desktop"_s, this, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAdaptors) && bus.registerService(QLatin1StringView(Service));
}

uint Picker::ask(const QDBusObjectPath &handle, const QVariantMap &wanted, const QVariantMap &options) {
    setDelayedReply(true);
    m_idle.stop();
    Asked a{message(), handle, options, nullptr};
    QQmlComponent files(m_engine, "GlOSApps", "Files");
    QObject *made = files.createWithInitialProperties({{u"wanted"_s, wanted}});
    a.window = qobject_cast<QWindow *>(made);
    if (!a.window) {
        qWarning("%s", qPrintable(files.errorString()));
        delete made;
        reply(a, 2, {});
        return 0;
    }
    connect(a.window, SIGNAL(answered(QVariant, int)), this, SLOT(answered(QVariant, int)));
    auto *h = new PickerHandle(a.window);
    connect(h, &PickerHandle::closed, this, [this, w = a.window] { if (w) QMetaObject::invokeMethod(w, "answered", Q_ARG(QVariant, QVariant()), Q_ARG(int, -1)); });
    connection().registerObject(handle.path(), h, QDBusConnection::ExportAllSlots);
    m_open << a;
    return 0;
}

static QVariantMap wantedOf(const QString &title, const QVariantMap &o, const QString &button) {
    QVariantMap w{{u"title"_s, title}, {u"button"_s, o.contains(u"accept_label"_s) ? Picker::plain(o[u"accept_label"_s].toString()) : button}, {u"folder"_s, Picker::pathOf(o.value(u"current_folder"_s))}};
    QVariantList filters;
    const auto all = Picker::filtersOf(o.value(u"filters"_s));
    for (const auto &f : all) filters << QVariantMap{{u"name"_s, f.name}, {u"looks"_s, f.looks}};
    w[u"filters"_s] = filters;
    if (o.contains(u"current_filter"_s)) {
        const auto now = from<Sieve>(o[u"current_filter"_s]).name;
        for (int i = 0; i < all.size(); ++i) if (all[i].name == now) w[u"filter"_s] = i;
    }
    return w;
}
uint Picker::OpenFile(const QDBusObjectPath &handle, const QString &, const QString &, const QString &title, const QVariantMap &options, QVariantMap &) {
    const bool folder = options.value(u"directory"_s).toBool(), many = options.value(u"multiple"_s).toBool();
    auto w = wantedOf(title, options, folder ? u"Choose"_s : u"Open"_s);
    w[u"does"_s] = folder ? u"folder"_s : u"open"_s;
    w[u"many"_s] = many;
    return ask(handle, w, options);
}
uint Picker::SaveFile(const QDBusObjectPath &handle, const QString &, const QString &, const QString &title, const QVariantMap &options, QVariantMap &) {
    auto w = wantedOf(title, options, u"Save"_s);
    w[u"does"_s] = u"save"_s;
    w[u"name"_s] = options.value(u"current_name"_s).toString();
    if (const auto file = pathOf(options.value(u"current_file"_s)); !file.isEmpty()) {
        w[u"folder"_s] = QFileInfo(file).path();
        if (w[u"name"_s].toString().isEmpty()) w[u"name"_s] = QFileInfo(file).fileName();
    }
    return ask(handle, w, options);
}
uint Picker::SaveFiles(const QDBusObjectPath &handle, const QString &, const QString &, const QString &title, const QVariantMap &options, QVariantMap &) {
    auto w = wantedOf(title, options, u"Save here"_s);
    w[u"does"_s] = u"folder"_s;
    return ask(handle, w, options);
}

void Picker::answered(const QVariant &paths, int filter) {
    for (qsizetype i = 0; i < m_open.size(); ++i) {
        if (m_open[i].window != sender()) continue;
        const Asked a = m_open.takeAt(i);
        QStringList uris;
        for (const auto &p : paths.toStringList()) {
            if (a.options.contains(u"files"_s)) { // a folder for several files: every one gets a name that is free
                for (const auto &f : from<QList<QByteArray>>(a.options[u"files"_s])) {
                    const QString name = QFileInfo(pathOf(f)).fileName(), base = QFileInfo(name).completeBaseName(), end = QFileInfo(name).suffix();
                    QString to = p + u'/' + name;
                    for (int n = 2; QFileInfo::exists(to) || uris.contains(QString::fromUtf8(QUrl::fromLocalFile(to).toEncoded())); ++n) to = u"%1/%2 %3%4"_s.arg(p, base).arg(n).arg(end.isEmpty() ? QString() : u'.' + end);
                    uris << QString::fromUtf8(QUrl::fromLocalFile(to).toEncoded());
                }
            } else uris << QString::fromUtf8(QUrl::fromLocalFile(p).toEncoded());
        }
        QVariantMap results{{u"uris"_s, uris}, {u"writable"_s, true}};
        const auto sieves = from<QList<Sieve>>(a.options.value(u"filters"_s));
        if (filter >= 0 && filter < sieves.size()) results[u"current_filter"_s] = QVariant::fromValue(sieves[filter]);
        if (a.options.contains(u"choices"_s)) { // extra questions of the app, answered the way it had them
            QList<Choice> said;
            for (const auto &o : from<QList<Offer>>(a.options[u"choices"_s])) said << Choice{o.id, o.value.isEmpty() && !o.values.isEmpty() ? o.values.first().id : o.value};
            results[u"choices"_s] = QVariant::fromValue(said);
        }
        reply(a, uris.isEmpty() ? 1 : 0, uris.isEmpty() ? QVariantMap() : results);
        a.window->deleteLater();
        return;
    }
}
void Picker::reply(const Asked &a, uint code, const QVariantMap &results) {
    auto bus = QDBusConnection::sessionBus();
    bus.send(a.call.createReply({code, results}));
    bus.unregisterObject(a.handle.path());
    if (m_open.isEmpty()) m_idle.start();
}
void Picker::rest(bool on) { if (!on) m_idle.stop(); else if (m_open.isEmpty()) m_idle.start(); }

uint PrintDoor::PreparePrint(const QDBusObjectPath &, const QString &, const QString &, const QString &, const QVariantMap &settings, const QVariantMap &page, const QVariantMap &, QVariantMap &results) {
    // Apps say Letter or A4 by the language they are in. What counts is where the computer is.
    static const QList<QLocale::Territory> letter{QLocale::UnitedStates, QLocale::Canada, QLocale::Mexico, QLocale::Philippines, QLocale::Chile, QLocale::Colombia, QLocale::Venezuela, QLocale::CostaRica,
        QLocale::Guatemala, QLocale::ElSalvador, QLocale::Nicaragua, QLocale::Panama, QLocale::PuertoRico, QLocale::DominicanRepublic};
    QVariantMap sheet = page;
    const double wide = page.value(u"Width"_s).toDouble(), high = page.value(u"Height"_s).toDouble();
    if (wide < 1 || high < 1 || (qAbs(wide - 210) < 1 && qAbs(high - 297) < 1) || (qAbs(wide - 215.9) < 1 && qAbs(high - 279.4) < 1)) {
        const bool us = letter.contains(QTimeZone::systemTimeZone().territory());
        for (const auto &key : {u"PPDName"_s, u"Name"_s, u"DisplayName"_s}) sheet.remove(key);
        sheet[u"Name"_s] = us ? u"na_letter"_s : u"iso_a4"_s;
        sheet[u"PPDName"_s] = sheet[u"DisplayName"_s] = us ? u"Letter"_s : u"A4"_s;
        sheet[u"Width"_s] = us ? 215.9 : 210.; sheet[u"Height"_s] = us ? 279.4 : 297.;
        for (const auto &key : {u"MarginTop"_s, u"MarginBottom"_s, u"MarginLeft"_s, u"MarginRight"_s}) if (!sheet.contains(key)) sheet[key] = 6.35;
        if (!sheet.contains(u"Orientation"_s)) sheet[u"Orientation"_s] = u"portrait"_s;
    }
    static uint token = 0;
    results = {{u"settings"_s, settings}, {u"page-setup"_s, sheet}, {u"token"_s, ++token}};
    return 0;
}

uint PrintDoor::Print(const QDBusObjectPath &handle, const QString &, const QString &, const QString &title, const QDBusUnixFileDescriptor &pages, const QVariantMap &, const QDBusMessage &call, QVariantMap &) {
    call.setDelayedReply(true);
    m_picker->rest(false);
    Asked a{call, handle.path(), {}, nullptr};
    const auto no = [&] { QDBusConnection::sessionBus().send(call.createReply({2u, QVariantMap()})); if (!a.file.isEmpty()) QFile::remove(a.file); if (m_open.isEmpty()) m_picker->rest(true); return 0u; };
    QFile from;
    QTemporaryFile to(QDir::tempPath() + u"/glos-print-XXXXXX.pdf"_s);
    if (!pages.isValid() || !from.open(pages.fileDescriptor(), QIODevice::ReadOnly) || !to.open()) return no();
    for (QByteArray part; !(part = from.read(1 << 20)).isEmpty();) if (to.write(part) != part.size()) return no();
    to.close();
    to.setAutoRemove(false);
    a.file = to.fileName();
    QQmlComponent print(m_engine, "GlOSApps", "Print");
    QObject *made = print.createWithInitialProperties({{u"given"_s, QVariantMap{{u"file"_s, a.file}, {u"title"_s, title}}}});
    a.window = qobject_cast<QWindow *>(made);
    if (!a.window) { qWarning("%s", qPrintable(print.errorString())); delete made; return no(); }
    connect(a.window, SIGNAL(finished(bool)), this, SLOT(finished(bool)));
    auto *h = new PickerHandle(a.window);
    connect(h, &PickerHandle::closed, a.window, [w = a.window] { if (w) w->close(); });
    QDBusConnection::sessionBus().registerObject(a.handle, h, QDBusConnection::ExportAllSlots);
    m_open << a;
    return 0;
}

void PrintDoor::finished(bool sent) {
    for (qsizetype i = 0; i < m_open.size(); ++i) {
        if (m_open[i].window != sender()) continue;
        const Asked a = m_open.takeAt(i);
        auto bus = QDBusConnection::sessionBus();
        bus.send(a.call.createReply({sent ? 0u : 1u, QVariantMap()}));
        bus.unregisterObject(a.handle);
        QFile::remove(a.file);
        a.window->deleteLater();
        if (m_open.isEmpty()) m_picker->rest(true);
        return;
    }
}
