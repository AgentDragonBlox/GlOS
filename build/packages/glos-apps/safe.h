#pragma once
#include <QList>
#include <QString>
#include <atomic>
#include <functional>

// Copying, moving and throwing away, with one rule above all: nothing is ever lost.
//  - No step overwrites anything. If a name is taken, the caller has to say what should happen.
//  - A copy is made under a hidden name and gets its real name only when it is whole.
//  - The original of a move to another disk goes away only after the copy is whole and written to the disk.
//  - What is replaced goes to the trash.
namespace Safe {

struct Watch { // how far it is, and whether to stop
    std::atomic<bool> stop = false;
    qint64 all = 0, done = 0;
    std::function<void(qint64, qint64)> tell;
};
struct Step { QString from, to; };

QString word(int error); // a system error in plain words
bool there(const QString &path); // also true for a link that points nowhere
bool inside(const QString &path, const QString &folder); // the folder itself counts
QString freeName(const QString &path); // "Notes 2.txt" when "Notes.txt" is taken
qint64 weigh(const QString &path, const Watch *watch = nullptr);

// All of these give an empty text when they worked, or say what went wrong.
QString place(const QString &from, const QString &to); // rename on the same disk; 'EXDEV' when it is another one
QString copyWhole(const QString &from, const QString &to, Watch &watch);
QString moveWhole(const QString &from, const QString &to, Watch &watch);
QString toTrash(const QString &path, QString *now);
QString fromTrash(const QString &path, const QString &to); // and forgets the note the trash kept about it
QString trashedFrom(const QString &path); // where something in the trash came from
QString erase(const QString &path); // for good
QStringList trashFolders();
QString hidden(const QString &folder); // a name for something that is not finished
bool unfinished(const QString &name);
}
