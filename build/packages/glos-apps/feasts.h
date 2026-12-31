#pragma once
#include <QDate>
#include <QList>
#include <QPair>
#include <QString>
#include <QVariantList>

// Public holidays, from the lists that come with KDE's calendar. Nothing is fetched.
namespace Feasts {
QList<QPair<QDate, QString>> of(const QString &country, int year); // country: "gb"; empty: the one the clock is set to
QString here(); // the country of the clock's time zone, or empty
QVariantList countries(); // { code, name }, by name
}
