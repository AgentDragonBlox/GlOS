#include "sums.h"
#include <QClipboard>
#include <QGuiApplication>
#include <QRegularExpression>
#include <cmath>
#include <quadmath.h>

using namespace Qt::StringLiterals;

namespace {
__extension__ typedef __float128 Real;
using Re = QRegularExpression;
Re re(const QString &s) { return Re(s, Re::CaseInsensitiveOption | Re::UseUnicodePropertiesOption); }
Real real(const char *s) { return strtoflt128(s, nullptr); }
const Real Pi = real("3.14159265358979323846264338327950288"), E = real("2.71828182845904523536028747135266250"), Dust = real("1e-29");

QString digits(Real v, const char *shape, int n) { char b[128]; quadmath_snprintf(b, sizeof b, shape, n, v); return QString::fromLatin1(b); }
QString show(Real v) { // the way people write numbers
    const Real m = fabsq(v);
    if (m == 0) return u"0"_s;
    const QString minus = v < 0 ? u"−"_s : QString();
    if (m >= 1e15 || m < real("1e-6")) {
        const QStringList p = digits(m, "%.*Qe", 8).split(u'e');
        QString n = p[0];
        while (n.endsWith(u'0')) n.chop(1);
        if (n.endsWith(u'.')) n.chop(1);
        return minus + n + u" × 10^"_s + QString::number(p[1].toInt()).replace(u'-', u'−');
    }
    QStringList p = digits(m, "%.*Qf", 10).split(u'.');
    while (p[1].endsWith(u'0')) p[1].chop(1);
    for (int i = p[0].size() - 3; i > 0; i -= 3) p[0].insert(i, u',');
    return minus + p[0] + (p[1].isEmpty() ? QString() : u'.' + p[1]);
}
Real shorten(Real v, int figures) { return real(digits(v, "%.*Qe", figures - 1).toLatin1().constData()); }

struct Unit { const char *kind; const char *size; const char16_t *name; const char16_t *one; const char16_t *match; };
const Unit Units[] = {
    {"Length", "1000", u"km", u"km", u"kilomet(?:re|er)s?|kms?"}, {"Length", "1609.344", u"miles", u"mile", u"miles?|mi"}, {"Length", "1", u"m", u"m", u"met(?:re|er)s?|m"}, {"Length", "0.01", u"cm", u"cm", u"centimet(?:re|er)s?|cms?"}, {"Length", "0.001", u"mm", u"mm", u"millimet(?:re|er)s?|mm"},
    {"Length", "0.3048", u"feet", u"foot", u"feet|foot|ft"}, {"Length", "0.0254", u"inches", u"inch", u"inch(?:es)?|in"}, {"Length", "0.9144", u"yards", u"yard", u"yards?|yds?"}, {"Length", "1852", u"nautical miles", u"nautical mile", u"nautical miles?|nmi"},
    {"Weight", "1", u"kg", u"kg", u"kilograms?|kilos?|kgs?"}, {"Weight", "0.001", u"g", u"g", u"grams?|g"}, {"Weight", "0.000001", u"mg", u"mg", u"milligrams?|mg"}, {"Weight", "0.45359237", u"pounds", u"pound", u"pounds?|lbs?"}, {"Weight", "0.028349523125", u"ounces", u"ounce", u"ounces?|oz"}, {"Weight", "6.35029318", u"stone", u"stone", u"stones?"}, {"Weight", "1000", u"tonnes", u"tonne", u"tonnes?"},
    {"Volume", "1", u"litres", u"litre", u"lit(?:re|er)s?|l"}, {"Volume", "0.001", u"ml", u"ml", u"millilit(?:re|er)s?|mls?"}, {"Volume", "0.01", u"cl", u"cl", u"centilit(?:re|er)s?|cl"}, {"Volume", "3.785411784", u"US gallons", u"US gallon", u"us gallons?|us gal"}, {"Volume", "4.54609", u"UK gallons", u"UK gallon", u"(?:uk|imperial) gallons?|uk gal"}, {"Volume", "0.2365882365", u"US cups", u"US cup", u"(?:us )?cups?"},
    {"Time", "86400", u"days", u"day", u"days?"}, {"Time", "604800", u"weeks", u"week", u"weeks?"}, {"Time", "3600", u"hours", u"hour", u"hours?|hrs?|h"}, {"Time", "60", u"minutes", u"minute", u"minutes?|mins?"}, {"Time", "1", u"seconds", u"second", u"seconds?|secs?|s"},
    {"Speed", "1", u"km/h", u"km/h", u"km/h|kmh|kph|km per hour"}, {"Speed", "1.609344", u"mph", u"mph", u"mph|miles per hour"}, {"Speed", "3.6", u"m/s", u"m/s", u"m/s|met(?:re|er)s per second"}, {"Speed", "1.852", u"knots", u"knot", u"knots?|kn"},
    {"File size", "1000000000", u"TB", u"TB", u"tb|terabytes?"}, {"File size", "1000000", u"GB", u"GB", u"gb|gigabytes?"}, {"File size", "1000", u"MB", u"MB", u"mb|megabytes?"}, {"File size", "1", u"KB", u"KB", u"kb|kilobytes?"},
    {"Temperature", "c", u"°C", u"°C", u"°?\\s?c(?:elsius)?|degrees c(?:elsius)?"}, {"Temperature", "f", u"°F", u"°F", u"°?\\s?f(?:ahrenheit)?|degrees f(?:ahrenheit)?"}};
const Unit *unit(const QString &word) {
    static const QList<Re> all = [] { QList<Re> l; for (const auto &x : Units) l << re(u"^(?:%1)$"_s.arg(QStringView(x.match))); return l; }();
    for (int i = 0; i < all.size(); ++i) if (all[i].match(word.trimmed()).hasMatch()) return &Units[i];
    return nullptr;
}

QString plain(const QString &text) { // words become signs
    static const QList<QPair<Re, QString>> swaps{
        {re(u"[\u00a0\u202f\u2009]"_s), u" "_s}, {re(u"(?<=\\d),(?=\\d{3}(?!\\d))"_s), u""_s}, {re(u"(?<=\\d),(?=\\d)"_s), u"."_s}, {re(u"[£$€₹]"_s), u""_s},
        {re(u"what(?:'s|’s| is)|how much is|\\bcalculate\\b|[?=]"_s), u" "_s}, {re(u"²"_s), u"^2"_s}, {re(u"³"_s), u"^3"_s}, {re(u"(\\d|\\)|%)\\s*x\\s*(?=[\\d(√])"_s), u"\\1×"_s},
        {re(u"^\\s*split (.+?) (?:by|between|into|among) (.+)"_s), u"(\\1)÷(\\2)"_s}, {re(u"^(.+?) split (?:by|between|into|among) (.+)"_s), u"(\\1)÷(\\2)"_s},
        {re(u"([\\d.]+\\s*(?:%|per ?cent)) (?:tip )?on (.+)"_s), u"\\1×(\\2)"_s}, {re(u"([\\d.]+)\\s*(?:%|per ?cent) off (.+)"_s), u"(\\2)−\\1%"_s},
        {re(u"\\bhalf of\\b|\\bhalf\\b"_s), u".5×"_s}, {re(u"\\b(?:a )?third of\\b"_s), u"1÷3×"_s}, {re(u"\\b(?:a )?quarter of\\b"_s), u".25×"_s}, {re(u"\\bdouble\\b|\\btwice\\b"_s), u"2×"_s},
        {re(u"\\b(?:the )?square root of\\b|\\bsqrt\\b|\\broot of\\b"_s), u"√"_s}, {re(u"\\bsquared\\b"_s), u"^2"_s}, {re(u"\\bcubed\\b"_s), u"^3"_s}, {re(u"\\bto the power of\\b|\\*\\*"_s), u"^"_s},
        {re(u"\\bplus\\b|\\band\\b"_s), u"+"_s}, {re(u"\\bminus\\b|\\bless\\b"_s), u"−"_s}, {re(u"\\bmultiplied by\\b|\\btimes\\b"_s), u"×"_s}, {re(u"\\bdivided by\\b|\\bover\\b"_s), u"÷"_s},
        {re(u"\\bper ?cent\\b"_s), u"%"_s}, {re(u"\\bof\\b"_s), u"×"_s}, {re(u"\\bpi\\b"_s), u"π"_s}, {re(u"[*·]"_s), u"×"_s}, {re(u"[/:]"_s), u"÷"_s}, {re(u"[-–]"_s), u"−"_s}};
    QString s = u' ' + text.toLower() + u' ';
    for (const auto &[from, to] : swaps) s.replace(from, to);
    return s;
}

struct Worker {
    QStringList tok;
    int i = 0;
    const char *bad = nullptr;
    bool percent = false; // is what we have a bare percentage?
    QString shown;
    Real full = 0;

    void wrong(const char *why) { if (!bad) bad = why; }
    QString now() const { return tok.value(i); }
    static bool sign(const QString &t) { return t.size() == 1 && u"+−×÷^(√"_s.contains(t); }
    static bool maker(const QString &t) { return t == u"sin" || t == u"cos" || t == u"tan" || t == u"ln" || t == u"log"; }
    Real use(const QString &f, Real v) {
        if (f == u"√") { if (v < 0) wrong("none"); return v < 0 ? 0 : sqrtq(v); }
        if (f == u"ln" || f == u"log") { if (v <= 0) { wrong("none"); return 0; } return f == u"ln" ? logq(v) : log10q(v); }
        const Real turn = fmodq(v, 360) * Pi / 180;
        const Real s = sinq(turn), c = cosq(turn);
        const auto clean = [](Real x) { return fabsq(x) < Dust ? Real(0) : x; };
        if (f == u"sin") return clean(s);
        if (f == u"cos") return clean(c);
        if (clean(c) == 0) { wrong("none"); return 0; }
        return clean(s / c);
    }
    Real atom() {
        const QString k = now();
        const int at = i++;
        percent = false;
        if (k == u"(") {
            const Real v = sum();
            if (now() == u")") ++i;
            else if (i < tok.size()) wrong("sum");
            percent = false;
            return v;
        }
        if (k == u"π") return Pi;
        if (k == u"e") return E;
        if (k == u"√" || maker(k)) { const Real v = use(k, power()); percent = false; return v; }
        if (!k.isEmpty() && (k[0].isDigit() || k[0] == u'.')) return (at == 0 || (at == 1 && tok[0] == u"−")) && !shown.isEmpty() && k == shown ? full : real(k.toLatin1().constData());
        wrong("sum");
        return 0;
    }
    Real power() {
        if (now() == u"−") { ++i; return -power(); }
        if (now() == u"+") { ++i; return power(); }
        Real v = atom();
        if (now() == u"^") {
            ++i;
            const Real by = power();
            if (v == 0 && by < 0) wrong("zero");
            v = powq(v, by);
            percent = false;
        }
        while (now() == u"%") { ++i; v /= 100; percent = true; }
        return v;
    }
    Real term() {
        Real v = power();
        bool alone = percent;
        while (i < tok.size() && now() != u"+" && now() != u"−" && now() != u")" && !bad) {
            if (now() == u"÷") {
                ++i;
                const Real by = power();
                if (by == 0) { wrong("zero"); break; }
                v /= by;
            } else {
                if (now() == u"×") ++i;
                else if (now() == u"%" || now() == u"^") { wrong("sum"); break; }
                else if (now()[0].isDigit() && tok[i - 1][0].isDigit()) { wrong("sum"); break; } // "5 5" is a slip, not 25
                v *= power();
            }
            alone = false;
        }
        percent = alone;
        return v;
    }
    Real sum() {
        Real v = term();
        while ((now() == u"+" || now() == u"−") && !bad) {
            const bool plus = tok[i++] == u"+";
            const Real r = term(), by = percent ? v * r : r, was = v;
            v = plus ? v + by : v - by;
            if (fabsq(v) < Dust * fabsq(was)) v = 0; // the dust of 33 digits
            percent = false;
        }
        return v;
    }
};
struct Got { Real v = 0; const char *bad = nullptr; bool empty = false; QStringList tok; };
Got work(const QString &text, const QString &shown = {}, Real full = 0) {
    static const Re word = re(u"\\d+(?:\\.\\d*)?|\\.\\d+|sin|cos|tan|ln|log|[π√e+−×÷^%()]"_s);
    QString s = plain(text);
    Worker w;
    for (auto it = word.globalMatch(s); it.hasNext();) w.tok << it.next().captured();
    if (!s.remove(word).trimmed().isEmpty()) return {0, "words", false, w.tok};
    while (!w.tok.isEmpty() && (Worker::sign(w.tok.last()) || Worker::maker(w.tok.last()))) w.tok.removeLast(); // not finished yet: show how far it is
    if (w.tok.isEmpty()) return {0, nullptr, true, {}};
    if (w.tok.size() > 400) return {0, "long", false, {}};
    w.shown = shown; w.full = full;
    Real v = w.sum();
    if (w.i < w.tok.size()) w.wrong("sum");
    if (!w.bad && isnanq(v)) w.bad = "none";
    if (!w.bad && (isinfq(v) || fabsq(v) >= real("1e1000"))) w.bad = "big";
    if (fabsq(v) < Dust) v = v == 0 || w.tok.size() > 1 ? 0 : v;
    return {v, w.bad, false, w.tok};
}
QString read(const QStringList &tok) { // the sum again, in signs
    QString s;
    bool value = false; // did something come before that a sign can go between?
    for (const auto &t : tok) {
        const bool sign = t == u"+" || t == u"−" || t == u"×" || t == u"÷";
        if (sign && value) { s += u' ' + t + u' '; value = false; continue; }
        if (value && t != u")" && t != u"%" && t != u"^") s += u' ';
        s += t[0] == u'.' ? u'0' + t : t;
        value = !sign && t != u"(" && t != u"√" && t != u"^" && !Worker::maker(t);
    }
    static const Re one = re(u"(?<![a-z√])\\((\\d[\\d.]*)\\)"_s), square = re(u"\\^2(?![\\d.])"_s);
    return s.replace(one, u"\\1"_s).replace(square, u"²"_s);
}
}

QVariantMap Sums::ask(const QString &text) const {
    const auto bad = [](const QString &why, const QString &hint) { return QVariantMap{{u"ok"_s, false}, {u"why"_s, why}, {u"hint"_s, hint}}; };
    const auto no = [&](const char *b) {
        const QByteArray w(b);
        if (w == "zero") return bad(u"You can’t divide by zero"_s, u"Change the last number"_s);
        if (w == "words") return bad(u"That isn’t a sum yet"_s, u"Try “20% of 85”"_s);
        if (w == "none") return bad(u"That has no answer"_s, u"Try another number"_s);
        if (w == "big") return bad(u"That is too big to show"_s, u"Try a smaller number"_s);
        if (w == "long") return bad(u"That sum is too long"_s, u"Do it in two parts"_s);
        return bad(u"Something is missing"_s, u"Check the signs and brackets"_s);
    };
    if (text.size() > 1000) return no("long");
    if (text.trimmed().isEmpty()) return {{u"ok"_s, true}, {u"empty"_s, true}, {u"value"_s, u"0"_s}};

    static const Re many = re(u"^\\s*how many (.+?) (?:is|are|are in|is in|are there in|in) (.*\\d.*?)\\s*\\??\\s*$"_s), lead = re(u"^\\s*(?:what(?:'s|’s| is)|how much is|convert)\\s+"_s),
                    change = re(u"^\\s*(.*?[\\d.)π%²])\\s*([°a-z][°a-z/ ]*?)\\s+(?:in|to|into|as)\\s+([°a-z][°a-z/ ]*?)\\s*\\??\\s*$"_s);
    QString s = text;
    s.replace(many, u"\\2 in \\1"_s).remove(lead);
    if (const auto m = change.match(s); m.hasMatch()) if (const Unit *p = unit(m.captured(2)), *q = unit(m.captured(3)); p && q) {
        const Got r = work(m.captured(1), m_shown, m_full);
        if (r.bad) return no(r.bad);
        const QString a = QString(QStringView(p->name)), b = QString(QStringView(q->name)), kind = QString::fromLatin1(p->kind);
        if (qstrcmp(p->kind, q->kind) != 0) return bad(u"Those don’t match"_s, a + u" is "_s + kind.toLower() + u", "_s + b + u" is "_s + QString::fromLatin1(q->kind).toLower());
        const bool heat = kind == u"Temperature";
        const auto conv = [&](Real v) -> Real { return p == q ? v : heat ? (*p->size == 'c' ? v * 9 / 5 + 32 : (v - 32) * 5 / 9) : v * real(p->size) / real(q->size); };
        const Real v = conv(r.v), whole = roundq(v);
        const int figures = fabsq(v) < 1 ? 7 : int(floorq(log10q(fabsq(v)))) + 1;
        const Real out = fabsq(v - whole) < real("1e-20") ? whole : v == 0 ? v : shorten(v, qBound(7, figures + 2, 17));
        const QString shown = show(out), name = shown == u"1" ? QString(QStringView(q->one)) : b;
        return {{u"ok"_s, true}, {u"value"_s, shown}, {u"unit"_s, name}, {u"head"_s, heat ? a + u" to "_s + b : u"1 "_s + QStringView(p->one) + u" is "_s + show(shorten(conv(1), 4)) + u' ' + b}, {u"sub"_s, kind}};
    }
    const Got r = work(text, m_shown, m_full);
    if (r.bad) return no(r.bad);
    static const Re makers = re(u"sin|cos|tan|ln|log"_s), letters = re(u"[a-z]"_s);
    const bool words = QString(text).remove(makers).contains(letters);
    return {{u"ok"_s, true}, {u"empty"_s, r.empty}, {u"value"_s, show(r.v)}, {u"head"_s, words ? read(r.tok) : u"Words work too"_s}, {u"sub"_s, words ? u"Read as a sum"_s : u"Try “20% of 85”"_s}};
}

void Sums::keep(const QString &text) {
    const Got r = work(text, m_shown, m_full);
    m_shown.clear();
    if (r.bad || r.empty || ask(text).contains(u"unit"_s)) return;
    m_full = fabsq(r.v);
    m_shown = show(m_full).remove(u',');
}

QString Sums::tidy(const QString &text) {
    QString s = text;
    static const Re over = re(u"(?<=[\\d)%\\s])/(?=[\\d\\s(]|$)"_s), less = re(u"(?:(?<=[\\d)%(×÷+√^\\s])|^)-(?=[\\d\\s(.π√]|$)"_s);
    return s.replace(u'*', u'×').replace(over, u"÷"_s).replace(less, u"−"_s);
}

void Sums::copy(const QString &text) { QGuiApplication::clipboard()->setText(text); }
