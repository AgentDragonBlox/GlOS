#include "feasts.h"
#include "days.h"
#include <KHolidays/Holiday>
#include <KHolidays/HolidayRegion>
#include <QHash>
#include <QLocale>
#include <QTimeZone>
using namespace Qt::StringLiterals;
using KHolidays::HolidayRegion;

namespace Feasts {
QString here() { return QLocale::territoryToCode(QTimeZone::systemTimeZone().territory()).toLower(); }

static QString region(const QString &country) {
    static QHash<QString, QString> known;
    if (const auto i = known.constFind(country); i != known.cend()) return *i;
    // The part of a country that most people live in comes first; its holidays are close enough for the other parts.
    static const QHash<QString, QString> first{{u"gb"_s, u"gb-eaw_en-gb"_s}, {u"au"_s, u"au-nsw_en-gb"_s}, {u"de"_s, u"de_de"_s}, {u"ca"_s, u"ca_en-gb"_s}, {u"it"_s, u"it_it"_s}, {u"es"_s, u"es_es"_s}};
    QString code = first.value(country);
    if (code.isEmpty() || !HolidayRegion::isValid(code)) {
        code.clear();
        for (const QString &c : HolidayRegion::regionCodes()) {
            if (c.section(u'_', 0, 0) != country || c.contains(u"nameday"_s)) continue;
            if (code.isEmpty() || (c.section(u'_', 1).startsWith(u"en"_s) && !code.section(u'_', 1).startsWith(u"en"_s))) code = c;
        }
    }
    return known[country] = code;
}

QList<QPair<QDate, QString>> of(const QString &country, int year) {
    static QHash<QString, QList<QPair<QDate, QString>>> kept;
    const QString code = region(country.isEmpty() ? here() : country), key = code + QString::number(year);
    if (const auto i = kept.constFind(key); i != kept.cend()) return *i;
    QList<QPair<QDate, QString>> out;
    if (code.isEmpty()) { // nowhere we know: the few days that need no country
        const auto few = Days::holidays(year);
        for (auto i = few.cbegin(); i != few.cend(); ++i) out.append({i.key(), i.value()});
    } else {
        for (const auto &h : HolidayRegion(code).rawHolidays(QDate(year, 1, 1), QDate(year, 12, 31))) {
            if (!h.categoryList().contains(u"public"_s)) continue;
            QString name = h.name().trimmed();
            if (name.endsWith(u" holiday"_s)) name.chop(8);
            name.replace(u"New Years "_s, u"New Year's "_s);
            for (int d = 0; d < qMax(1, h.duration()); ++d) if (const QDate day = h.observedStartDate().addDays(d); day.year() == year && !out.contains(QPair(day, name))) out.append({day, name});
        }
    }
    std::sort(out.begin(), out.end());
    return kept[key] = out;
}

QVariantList countries() {
    QHash<QString, QString> found;
    for (const QString &c : HolidayRegion::regionCodes()) {
        const QString code = c.section(u'_', 0, 0).section(u'-', 0, 0);
        if (code.size() != 2 || found.contains(code) || region(code).isEmpty()) continue;
        if (const auto land = QLocale::codeToTerritory(code); land != QLocale::AnyTerritory) found[code] = QLocale::territoryToString(land);
    }
    QVariantList out;
    for (auto i = found.cbegin(); i != found.cend(); ++i) out << QVariantMap{{u"code"_s, i.key()}, {u"name"_s, i.value()}};
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()[u"name"_s].toString().localeAwareCompare(b.toMap()[u"name"_s].toString()) < 0; });
    return out;
}
}
