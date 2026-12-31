// Answers sums for the search of the desktop with the same code as Calculator: a line in, a line of JSON out.
#include "sums.h"
#include <QJsonDocument>
#include <QJsonObject>
#include <QTextStream>

int main() {
    using namespace Qt::StringLiterals;
    QTextStream in(stdin), out(stdout);
    const Sums sums;
    for (QString line; in.readLineInto(&line);) {
        QVariantMap answer = sums.ask(line);
        answer.insert(u"asked"_s, line);
        out << QJsonDocument(QJsonObject::fromVariantMap(answer)).toJson(QJsonDocument::Compact) << Qt::endl;
    }
}
