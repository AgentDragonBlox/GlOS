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
    connect(&m_idle, &QTimer::timeout, qApp, &QCoreApplication::quit);
    m_idle.start();
}
bool Picker::start() {
    auto bus = QDBusConnection::sessionBus();
    return bus.registerObject(u"/org/freedesktop/portal/desktop"_s, this, QDBusConnection::ExportAllSlots) && bus.registerService(QLatin1StringView(Service));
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
