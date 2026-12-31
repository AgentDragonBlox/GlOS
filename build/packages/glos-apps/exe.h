#pragma once
#include <QByteArray>
#include <QImage>
#include <QString>

// What a Windows program says about itself, read from the file without running it.
// The file can come from anywhere, so nothing in it is believed before it is checked against the size of the file.
struct Exe {
    enum What { Nothing, App, Setup, TooOld, Arm }; // not a Windows program; one to use; one that installs; for Windows 3 or DOS; for another processor
    What what = Nothing;
    bool msi = false;
    QString name, maker, version;
    QString id; // the name for its own place: small letters, digits and "-"
    QImage icon;

    static Exe read(const QString &path);
    static QImage face(const QString &path); // only its picture. Quick enough for a folder full of large ones
    static Exe parse(const QByteArray &all, const QString &fileName);
    static QString tidy(QString name); // "Foo Setup 1.2 (x64)" → "Foo"
    static QString idOf(const QString &name);

    // A shortcut of Windows (.lnk): the program it starts and where its picture is, as places in Windows.
    static std::pair<QString, QString> link(const QByteArray &all);
    // Where "C:\\Program Files\\Foo\\foo.exe" is, below the folder that stands for C:. Nothing outside of it is found. Capitals do not matter to Windows.
    static QString inside(const QString &c, const QString &windows);
};
