// glos-set: changes a setting of the desktop from a shortcut or a script. For example: glos-set glass blue
#include "settings.h"

#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <cstdio>

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    const QStringList words = app.arguments().mid(1);
    SettingsFile *file = SettingsFile::instance();
    if (words.isEmpty()) {
        std::fputs(QJsonDocument(QJsonObject::fromVariantMap(file->all())).toJson().constData(), stdout);
        return 0;
    }
    if (words.size() % 2) {
        std::fputs("Use: glos-set name value [name value ...]\n", stderr);
        return 2;
    }
    for (qsizetype i = 0; i < words.size(); i += 2) {
        // true, 50 and "text" are taken as such, anything else is text.
        const QJsonDocument value = QJsonDocument::fromJson("[" + words[i + 1].toUtf8() + "]");
        file->set(words[i], value.isArray() ? value.array().at(0).toVariant() : QVariant(words[i + 1]));
    }
    return file->save() ? 0 : 1;
}
