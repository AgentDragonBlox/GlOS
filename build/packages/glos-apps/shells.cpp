#include "shells.h"
#include <QDir>
#include <QFile>
#include <QSet>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

QStringList Shells::history() {
    QFile f(QDir::homePath() + u"/.bash_history"_s);
    if (!f.open(QIODevice::ReadOnly)) return {};
    if (f.size() > 300000) f.seek(f.size() - 300000);
    QStringList all;
    QSet<QString> seen;
    const auto lines = f.readAll().split('\n');
    for (auto l = lines.crbegin(); l != lines.crend() && all.size() < 1000; ++l) {
        const QString s = QString::fromUtf8(*l);
        if (s.trimmed().isEmpty() || s.startsWith(u'#') || seen.contains(s)) continue;
        seen << s;
        all << s;
    }
    return all;
}
bool Shells::exists(const QString &command) {
    static const QSet<QString> own{u"alias"_s, u"bg"_s, u"bind"_s, u"break"_s, u"builtin"_s, u"case"_s, u"command"_s, u"declare"_s, u"disown"_s, u"eval"_s, u"exec"_s, u"fg"_s, u"for"_s, u"if"_s, u"jobs"_s, u"local"_s, u"popd"_s, u"printf"_s, u"pushd"_s, u"read"_s, u"set"_s, u"shopt"_s, u"test"_s, u"trap"_s, u"type"_s, u"ulimit"_s, u"umask"_s, u"unalias"_s, u"unset"_s, u"until"_s, u"wait"_s, u"while"_s};
    return own.contains(command) || (!command.isEmpty() && !QStandardPaths::findExecutable(command).isEmpty());
}
QString Shells::complete(const QString &folder, const QString &words, const QString &what) {
    if (words.contains(u'"') || words.contains(u'\'')) return {};
    // the last name, where "\ " is a space inside it
    int from = words.size();
    while (from > 0 && !(words[from - 1] == u' ' && (from < 2 || words[from - 2] != u'\\'))) --from;
    QString name = words.mid(from);
    if (name.startsWith(u'-') || (name.isEmpty() && from > 0)) return {};
    name.replace(u"\\ "_s, u" "_s);
    const int cut = name.lastIndexOf(u'/');
    QString in = cut < 0 ? QString() : name.left(cut + 1);
    const QString start = name.mid(cut + 1);
    if (in.startsWith(u"~/"_s)) in = QDir::homePath() + in.mid(1);
    QDir d(in.startsWith(u'/') ? in : folder + u'/' + in);
    auto filter = QDir::AllEntries | QDir::NoDotAndDotDot;
    if (what == u"folders") filter = QDir::Dirs | QDir::NoDotAndDotDot;
    if (start.startsWith(u'.')) filter |= QDir::Hidden;
    for (const auto &i : d.entryInfoList(filter, QDir::Name | QDir::IgnoreCase)) {
        const QString n = i.fileName();
        if (!n.startsWith(start) || n == start || n.contains(u'\n') || (what == u"py" && !i.isDir() && !n.endsWith(u".py"_s))) continue;
        QString rest;
        for (const QChar c : n.mid(start.size())) { if (u" \"'\\$`&|;<>()*?[]{}!#~"_s.contains(c)) rest += u'\\'; rest += c; }
        return rest;
    }
    return {};
}
