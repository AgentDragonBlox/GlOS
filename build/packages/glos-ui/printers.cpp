#include "printers.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusObjectPath>
#include <QFile>
#include <QPointer>
#include <QRegularExpression>
#include <QThreadPool>
#include <cups/cups.h>
#include <functional>

// Does something slow on another thread, and the rest back here, if this is still around by then.
template <typename Work, typename Then> void Printers::aside(Work work, Then then) {
    QThreadPool::globalInstance()->start([self = QPointer(this), work, then]() mutable {
        auto result = work();
        QMetaObject::invokeMethod(qApp, [self, then, result]() mutable { if (self) then(result); });
    });
}

namespace {
QStringList words(ipp_t *said, const char *name) {
    QStringList all;
    ipp_attribute_t *a = ippFindAttribute(said, name, IPP_TAG_ZERO);
    for (int i = 0; a && i < ippGetCount(a); ++i)
        if (const char *s = ippGetString(a, i, nullptr))
            all << QString::fromUtf8(s);
    return all;
}
int number(ipp_t *said, const char *name, int none = 0) {
    ipp_attribute_t *a = ippFindAttribute(said, name, IPP_TAG_ZERO);
    const ipp_tag_t tag = a ? ippGetValueTag(a) : IPP_TAG_ZERO;
    return tag == IPP_TAG_INTEGER || tag == IPP_TAG_ENUM ? ippGetInteger(a, 0) : none;
}

// Its inks, in the two ways that printers tell of them.
QVariantList inks(ipp_t *said) {
    QVariantList all;
    const auto add = [&](const QString &name, const QString &colour, const QString &kind, int level) {
        if (!kind.contains("waste", Qt::CaseInsensitive))
            all << QVariantMap{{"name", name}, {"colour", colour.toLower()}, {"level", qBound(-1, level, 100)}};
    };
    if (ipp_attribute_t *levels = ippFindAttribute(said, "marker-levels", IPP_TAG_INTEGER)) {
        const QStringList names = words(said, "marker-names"), colours = words(said, "marker-colors"), kinds = words(said, "marker-types");
        for (int i = 0; i < ippGetCount(levels); ++i)
            add(names.value(i), colours.value(i), kinds.value(i), ippGetInteger(levels, i));
        return all;
    }
    const QStringList names = words(said, "printer-supply-description");
    ipp_attribute_t *supply = ippFindAttribute(said, "printer-supply", IPP_TAG_STRING);
    for (int i = 0; supply && i < ippGetCount(supply); ++i) {
        int size = 0;
        const char *data = static_cast<const char *>(ippGetOctetString(supply, i, &size));
        QHash<QString, QString> part;
        for (const QString &one : QString::fromUtf8(data, size).split(';', Qt::SkipEmptyParts))
            part[one.section('=', 0, 0).trimmed().toLower()] = one.section('=', 1).trimmed();
        const int most = part.value("maxcapacity").toInt(), level = part.value("level").toInt();
        add(names.value(i), part.value("colorantname"), part.value("type"), most > 0 && level >= 0 ? level * 100 / most : -1);
    }
    return all;
}

QVariantMap answers(const QString &name) {
    cups_dest_t *dest = cupsGetNamedDest(CUPS_HTTP_DEFAULT, name.toUtf8(), nullptr);
    if (!dest)
        return {{"asked", true}, {"answers", false}};
    char path[1024];
    // The printer itself knows best. An older one only takes pages, so then the print service answers for it.
    http_t *line = cupsConnectDest(dest, CUPS_DEST_FLAGS_DEVICE, 5000, nullptr, path, sizeof path, nullptr, nullptr);
    const bool self = line;
    if (!line)
        line = cupsConnectDest(dest, CUPS_DEST_FLAGS_NONE, 3000, nullptr, path, sizeof path, nullptr, nullptr);
    QVariantMap is{{"asked", true}, {"answers", false}};
    if (line) {
        char uri[1024], host[256];
        httpGetHostname(line, host, sizeof host);
        httpAssembleURI(HTTP_URI_CODING_ALL, uri, sizeof uri, "ipp", nullptr, self ? host : "localhost", 0, path);
        ipp_t *ask = ippNewRequest(IPP_OP_GET_PRINTER_ATTRIBUTES);
        ippAddString(ask, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, uri);
        ippAddString(ask, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
        static const char *const wanted[] = {"printer-state", "printer-state-reasons", "marker-names", "marker-levels", "marker-colors", "marker-types", "printer-supply", "printer-supply-description",
                                             "color-supported", "sides-supported", "media-supported", "media-ready", "media-default", "printer-more-info"};
        ippAddStrings(ask, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", std::size(wanted), nullptr, wanted);
        ipp_t *said = cupsDoRequest(line, ask, path);
        if (said && ippGetStatusCode(said) < IPP_STATUS_REDIRECTION_OTHER_SITE) {
            bool stopped = false;
            const QString trouble = Printers::plain(words(said, "printer-state-reasons"), &stopped);
            ipp_attribute_t *colour = ippFindAttribute(said, "color-supported", IPP_TAG_BOOLEAN);
            is.insert({{"answers", true}, {"trouble", trouble}, {"stopped", stopped}, {"moving", number(said, "printer-state") == IPP_PSTATE_PROCESSING},
                       {"colour", colour && ippGetBoolean(colour, 0)}, {"sides", words(said, "sides-supported").contains("two-sided-long-edge")},
                       {"papers", words(said, "media-supported")}, {"loaded", words(said, "media-ready")}, {"paper", words(said, "media-default").value(0)},
                       {"inks", inks(said)}, {"page", self ? words(said, "printer-more-info").value(0) : QString()}});
        }
        ippDelete(said);
        httpClose(line);
    }
    cupsFreeDests(1, dest);
    return is;
}

ipp_t *service(ipp_op_t what) {
    ipp_t *ask = ippNewRequest(what);
    ippAddString(ask, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, "ipp://localhost/");
    ippAddString(ask, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
    return ask;
}
http_t *connected() { return httpConnect2(cupsServer(), ippPort(), nullptr, AF_UNSPEC, cupsEncryption(), 1, 3000, nullptr); }

struct Active { bool heard = false; QVariantList jobs; QHash<int, int> states; };

Active active(const QList<int> &before) {
    Active now;
    http_t *line = connected();
    if (!line)
        return now;
    ipp_t *ask = service(IPP_OP_GET_JOBS);
    ippAddBoolean(ask, IPP_TAG_OPERATION, "my-jobs", 1);
    static const char *const wanted[] = {"job-id", "job-name", "job-printer-uri", "job-state", "job-state-reasons", "job-impressions", "job-impressions-completed", "job-media-sheets-completed", "job-printer-state-reasons"};
    ippAddStrings(ask, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", std::size(wanted), nullptr, wanted);
    ipp_t *said = cupsDoRequest(line, ask, "/");
    now.heard = said != nullptr;
    QVariantMap job;
    const auto keep = [&] {
        // Stopped some time ago: then only the job knows of it.
        if (job.take("held").toBool() && !job["stopped"].toBool()) job.insert({{"trouble", "It is paused"}, {"stopped", true}, {"fix", "go"}});
        if (job.contains("id")) now.jobs << job;
        job.clear();
    };
    for (ipp_attribute_t *a = said ? ippFirstAttribute(said) : nullptr; a; a = ippNextAttribute(said)) {
        if (ippGetGroupTag(a) != IPP_TAG_JOB) { keep(); continue; }
        const QByteArray name = ippGetName(a);
        if (name.isEmpty()) { keep(); continue; }
        const auto list = [a] { QStringList all; for (int i = 0; i < ippGetCount(a); ++i) all << QString::fromUtf8(ippGetString(a, i, nullptr)); return all; };
        if (name == "job-id") job["id"] = ippGetInteger(a, 0);
        else if (name == "job-name") job["title"] = QString::fromUtf8(ippGetString(a, 0, nullptr));
        else if (name == "job-printer-uri") job["printer"] = QString::fromUtf8(ippGetString(a, 0, nullptr)).section('/', -1);
        else if (name == "job-state") { job["moving"] = ippGetInteger(a, 0) == IPP_JSTATE_PROCESSING; job["broken"] = ippGetInteger(a, 0) == IPP_JSTATE_STOPPED; }
        else if (name == "job-state-reasons") job["held"] = list().contains("printer-stopped");
        else if (name == "job-impressions" && ippGetValueTag(a) == IPP_TAG_INTEGER) job["pages"] = ippGetInteger(a, 0);
        else if ((name == "job-impressions-completed" || name == "job-media-sheets-completed") && ippGetValueTag(a) == IPP_TAG_INTEGER) job["page"] = qMax(job["page"].toInt(), ippGetInteger(a, 0));
        else if (name == "job-printer-state-reasons") { bool stopped = false; job["trouble"] = Printers::plain(list(), &stopped); job["stopped"] = stopped;
            // A warning may be about a tray that is not used. Whether it is more shows when no page comes any more.
            bool could = false; Printers::plain(list().replaceInStrings("-warning", ""), &could); job["could"] = could && !stopped;
            const QString all = list().join(' '); job["fix"] = all.contains("cups-pki-") ? "trust" : all.contains("paused") ? "go" : ""; }
    }
    keep();
    ippDelete(said);
    // What became of the ones that are gone.
    for (int id : before) {
        if (std::any_of(now.jobs.cbegin(), now.jobs.cend(), [id](const QVariant &j) { return j.toMap()["id"].toInt() == id; }))
            continue;
        ipp_t *ask = ippNewRequest(IPP_OP_GET_JOB_ATTRIBUTES);
        ippAddString(ask, IPP_TAG_OPERATION, IPP_TAG_URI, "job-uri", nullptr, QByteArray("ipp://localhost/jobs/" + QByteArray::number(id)));
        ippAddString(ask, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
        ipp_t *said = cupsDoRequest(line, ask, "/");
        now.states[id] = said ? number(said, "job-state") : 0;
        ippDelete(said);
    }
    httpClose(line);
    return now;
}

int collect(void *to, unsigned flags, cups_dest_t *dest) {
    const auto say = [dest](const char *name) { return QString::fromUtf8(cupsGetOption(name, dest->num_options, dest->options)); };
    const QString name = QString::fromUtf8(dest->name), says = say("printer-info");
    (*static_cast<std::function<void(QString, QVariantMap, bool, bool)> *>(to))(name, {{"name", name}, {"says", says.isEmpty() ? QString(name).replace('_', ' ') : says}, {"place", say("printer-location")}, {"model", say("printer-make-and-model")},
        {"cable", say("device-uri").contains(QRegularExpression("^usb:|usb|localhost.*:60\\d\\d\\d", QRegularExpression::CaseInsensitiveOption))}}, dest->is_default, flags & CUPS_DEST_FLAGS_REMOVED);
    return 1;
}
}

QString Printers::plain(const QStringList &reasons, bool *stopped) {
    struct Word { const char *begins; const char *says; bool stops; };
    static const Word all[] = {
        {"cups-pki", "This printer changed. Is it yours?", true},
        {"media-jam", "Paper is stuck", true}, {"media-empty", "Out of paper", true}, {"media-needed", "Put paper in", true}, {"input-tray-missing", "The paper tray is missing", true},
        {"cover-open", "A door is open", true}, {"door-open", "A door is open", true}, {"interlock-open", "A door is open", true},
        {"toner-empty", "Out of toner", true}, {"marker-supply-empty", "Out of ink", true}, {"marker-supply-missing", "An ink cartridge is missing", true}, {"marker-waste-full", "The waste box is full", true}, {"marker-waste-almost-full", "The waste box is nearly full", false},
        {"output-area-full", "The output tray is full", true}, {"output-tray-missing", "The output tray is missing", true},
        {"offline", "It does not answer", true}, {"timed-out", "It does not answer", true}, {"shutdown", "It is switched off", true}, {"paused", "It is paused", true}, {"moving-to-paused", "It is paused", true},
        {"cups-missing-filter", "This printer needs a driver", true}, {"cups-insecure-filter", "This printer needs a driver", true},
        {"toner-low", "Low on toner", false}, {"marker-supply-low", "Low on ink", false}, {"media-low", "Nearly out of paper", false}, {"output-area-almost-full", "The output tray is nearly full", false},
    };
    // What stops it comes first, whatever the order it was told in.
    for (const bool stops : {true, false})
        for (const Word &word : all)
            for (const QString &reason : reasons)
                if (word.stops == stops && reason.startsWith(QLatin1String(word.begins)) && !(stops && reason.endsWith("-report"))) {
                    if (stopped) *stopped = stops && !reason.endsWith("-warning");
                    return QString::fromLatin1(word.says);
                }
    if (stopped) *stopped = false;
    for (const QString &reason : reasons)
        if (reason.endsWith("-error")) {
            if (stopped) *stopped = true;
            return "Look at the printer";
        }
    return {};
}

Printers::Printers(QObject *parent) : QObject(parent) {
    m_soon.setSingleShot(true); m_soon.setInterval(150);
    m_next.setSingleShot(true); m_next.setInterval(1500);
    m_lease.setInterval(50 * 60 * 1000);
    connect(&m_soon, &QTimer::timeout, this, &Printers::readJobs);
    connect(&m_next, &QTimer::timeout, this, &Printers::readJobs);
    connect(&m_lease, &QTimer::timeout, this, &Printers::listen);
}

Printers::~Printers() { if (m_enough) *m_enough = 1; }

QVariantList Printers::all() const {
    QVariantList list;
    for (const QVariantMap &one : m_found) {
        QVariantMap is = one;
        is.insert(m_answers.value(one["name"].toString()));
        is["usual"] = one["name"].toString() == m_usual;
        list << is;
    }
    std::sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()["says"].toString().localeAwareCompare(b.toMap()["says"].toString()) < 0; });
    return list;
}

void Printers::setLooking(bool on) {
    if (on == m_looking)
        return;
    m_looking = on;
    if (!on) {
        if (m_enough) *m_enough = 1;
        m_enough.reset();
        emit lookingChanged();
        return;
    }
    m_enough = std::make_shared<int>(0);
    m_looked = false;
    m_seen.clear();
    QTimer::singleShot(3000, this, [this, mine = m_enough] {
        if (mine != m_enough)
            return;
        // Here the last time, and not any more.
        for (const QString &name : m_found.keys())
            if (!m_seen.contains(name)) forget(name);
        m_looked = true;
        emit allChanged();
    });
    QThreadPool::globalInstance()->start([self = QPointer(this), enough = m_enough] {
        std::function<void(QString, QVariantMap, bool, bool)> tell = [self, enough](QString name, QVariantMap is, bool usual, bool gone) {
            QMetaObject::invokeMethod(qApp, [=] {
                if (!self || self->m_enough != enough)
                    return;
                if (gone) { self->m_seen.remove(name); self->forget(name); }
                else { self->m_seen << name; self->m_found[name] = is; if (usual) self->m_usual = name; self->ask(name); }
                emit self->allChanged();
            });
        };
        cupsEnumDests(CUPS_DEST_FLAGS_NONE, -1, enough.get(), 0, 0, collect, &tell);
    });
    emit lookingChanged();
}

void Printers::forget(const QString &name) {
    m_answers.remove(name);
    if (m_found.remove(name)) emit allChanged();
}

void Printers::ask(const QString &name) {
    aside([name] { return answers(name); }, [this, name](const QVariantMap &is) {
        if (!m_found.contains(name) || m_answers.value(name) == is)
            return;
        m_answers[name] = is;
        emit allChanged();
    });
}

void Printers::choose(const QString &name) {
    m_usual = name;
    emit allChanged();
    aside([name] {
        cups_dest_t *all = nullptr;
        int count = cupsGetDests2(CUPS_HTTP_DEFAULT, &all);
        if (!cupsGetDest(name.toUtf8(), nullptr, count, all))
            count = cupsAddDest(name.toUtf8(), nullptr, count, &all);
        cupsSetDefaultDest(name.toUtf8(), nullptr, count, all);
        const bool done = cupsSetDests2(CUPS_HTTP_DEFAULT, count, all) == 0;
        cupsFreeDests(count, all);
        return done;
    }, [](bool) {});
}

void Printers::send(const QString &name, const QStringList &files, const QVariantMap &wishes, const QString &title) {
    aside([=]() -> int {
        cups_dest_t *dest = cupsGetNamedDest(CUPS_HTTP_DEFAULT, name.toUtf8(), nullptr);
        if (!dest)
            return 0;
        cups_dinfo_t *info = cupsCopyDestInfo(CUPS_HTTP_DEFAULT, dest);
        cups_option_t *options = nullptr;
        int count = 0, job = 0;
        for (auto it = wishes.cbegin(); it != wishes.cend(); ++it)
            count = cupsAddOption(it.key().toUtf8(), it.value().toString().toUtf8(), count, &options);
        const QByteArray called = title.toUtf8();
        bool well = info && cupsCreateDestJob(CUPS_HTTP_DEFAULT, dest, info, &job, called, count, options) == IPP_STATUS_OK;
        for (int i = 0; well && i < files.size(); ++i) {
            QFile file(files[i]);
            well = file.open(QIODevice::ReadOnly) &&
                   cupsStartDestDocument(CUPS_HTTP_DEFAULT, dest, info, job, called, CUPS_FORMAT_AUTO, count, options, i == files.size() - 1) == HTTP_STATUS_CONTINUE;
            while (well && !file.atEnd()) {
                const QByteArray part = file.read(65536);
                well = !part.isEmpty() && cupsWriteRequestData(CUPS_HTTP_DEFAULT, part.constData(), part.size()) == HTTP_STATUS_CONTINUE;
            }
            well = cupsFinishDestDocument(CUPS_HTTP_DEFAULT, dest, info) == IPP_STATUS_OK && well;
        }
        if (!well && job)
            cupsCancelDestJob(CUPS_HTTP_DEFAULT, dest, job);
        cupsFreeOptions(count, options);
        cupsFreeDestInfo(info);
        cupsFreeDests(1, dest);
        return well ? job : 0;
    }, [this](int job) { emit sent(job); });
}

void Printers::stop(int job) {
    aside([job] { return cupsCancelJob2(CUPS_HTTP_DEFAULT, nullptr, job, 0) == IPP_STATUS_OK; }, [this](bool) { readJobs(); });
}

// ---- The jobs. The print service sleeps until somebody prints, and must not be woken by looking.

void Printers::setWatching(bool on) {
    if (on == m_watching)
        return;
    m_watching = on;
    emit watchingChanged();
    QDBusConnection bus = QDBusConnection::systemBus();
    const QString unit = "/org/freedesktop/systemd1/unit/cups_2eservice", props = "org.freedesktop.DBus.Properties";
    if (!on) {
        bus.disconnect("org.freedesktop.systemd1", unit, props, "PropertiesChanged", this, SLOT(woke(QString, QVariantMap, QStringList)));
        setAwake(false);
        return;
    }
    bus.connect("org.freedesktop.systemd1", unit, props, "PropertiesChanged", this, SLOT(woke(QString, QVariantMap, QStringList)));
    for (const char *name : {"JobCreated", "JobState", "JobProgress", "JobCompleted", "PrinterStateChanged", "PrinterStopped"})
        bus.connect(QString(), QString(), "org.cups.cupsd.Notifier", name, this, SLOT(news()));
    bus.asyncCall(QDBusMessage::createMethodCall("org.freedesktop.systemd1", "/org/freedesktop/systemd1", "org.freedesktop.systemd1.Manager", "Subscribe"));
    QDBusMessage ask = QDBusMessage::createMethodCall("org.freedesktop.systemd1", unit, props, "Get");
    ask << "org.freedesktop.systemd1.Unit" << "ActiveState";
    auto *wait = new QDBusPendingCallWatcher(bus.asyncCall(ask), this);
    connect(wait, &QDBusPendingCallWatcher::finished, this, [this, wait] {
        wait->deleteLater();
        const QDBusPendingReply<QDBusVariant> said = *wait;
        if (m_watching && !said.isError()) setAwake(said.value().variant().toString() == "active");
    });
}

void Printers::woke(const QString &, const QVariantMap &changed, const QStringList &) {
    if (changed.contains("ActiveState"))
        setAwake(changed["ActiveState"].toString() == "active");
}

void Printers::setAwake(bool awake) {
    if (awake == m_awake)
        return;
    m_awake = awake;
    if (awake) { listen(); m_lease.start(); m_soon.start(); return; }
    m_lease.stop(); m_soon.stop(); m_next.stop();
    if (!m_jobs.isEmpty()) { m_jobs.clear(); emit jobsChanged(); }
}

// Asks the print service to say when something about a job changes, for an hour at a time.
void Printers::listen() {
    aside([] {
        http_t *line = connected();
        if (!line)
            return false;
        ipp_t *ask = service(IPP_OP_CREATE_PRINTER_SUBSCRIPTIONS);
        static const char *const events[] = {"job-created", "job-state-changed", "job-progress", "job-completed", "printer-state-changed"};
        ippAddStrings(ask, IPP_TAG_SUBSCRIPTION, IPP_TAG_KEYWORD, "notify-events", std::size(events), nullptr, events);
        ippAddString(ask, IPP_TAG_SUBSCRIPTION, IPP_TAG_URI, "notify-recipient-uri", nullptr, "dbus://");
        ippAddInteger(ask, IPP_TAG_SUBSCRIPTION, IPP_TAG_INTEGER, "notify-lease-duration", 3600);
        ippDelete(cupsDoRequest(line, ask, "/"));
        httpClose(line);
        return true;
    }, [](bool) {});
}

void Printers::news() { if (m_awake && !m_soon.isActive()) m_soon.start(); }

void Printers::readJobs() {
    if (!m_awake)
        return;
    if (m_reading) { m_again = true; return; }
    m_reading = true;
    QList<int> before;
    for (const QVariant &job : std::as_const(m_jobs)) before << job.toMap()["id"].toInt();
    aside([before] { return active(before); }, [this](Active now) {
        m_reading = false;
        if (!m_awake)
            return;
        if (now.heard) {
            const QVariantList was = m_jobs;
            QHash<int, Still> still;
            for (QVariant &one : now.jobs) {
                QVariantMap job = one.toMap();
                const int id = job["id"].toInt(), page = job["page"].toInt();
                Still s = m_still.value(id);
                if (!s.since.isValid() || s.page != page || !job["could"].toBool()) { s.page = page; s.since.start(); }
                if (job.take("could").toBool() && s.since.hasExpired(8000)) job["stopped"] = true;
                still[id] = s;
                one = job;
            }
            m_still = still;
            if (now.jobs != m_jobs) { m_jobs = now.jobs; emit jobsChanged(); }
            for (const QVariant &old : was)
                if (const int id = old.toMap()["id"].toInt(); now.states.contains(id) && now.states[id] != IPP_JSTATE_CANCELED)
                    emit ended(old.toMap(), now.states[id] != IPP_JSTATE_ABORTED);
        }
        if (std::exchange(m_again, false)) m_soon.start();
        else if (!m_jobs.isEmpty()) m_next.start(); // pages are only told when asked
    });
}
