#pragma once
#include <QObject>
#include <QVariantMap>
#include <qqmlregistration.h>

// Works out sums as people write them: signs, words, percentages and units. Worked with 33 digits, so 0.1 + 0.2 is 0.3.
class Sums : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    // { ok, empty, value, unit, head, sub, words } or { ok: false, why, hint }
    Q_INVOKABLE QVariantMap ask(const QString &text) const;
    // The answer that the next sum may go on with: a third stays a third, however few digits of it are shown.
    Q_INVOKABLE void keep(const QString &text);
    Q_INVOKABLE static QString tidy(const QString &text); // * and / become × and ÷; the length stays the same
    Q_INVOKABLE static void copy(const QString &text); // to the clipboard

private:
    QString m_shown;
    __extension__ typedef __float128 Real;
    Real m_full = 0;
};
