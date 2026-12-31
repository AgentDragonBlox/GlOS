#pragma once
#include <QString>
#include <utility>

// What kind of thing a file is, in plain words, and which picture it gets.
struct Kinds {
    static std::pair<QString, QString> of(const QString &path, bool folder);
};

