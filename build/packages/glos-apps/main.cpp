#include "load.h"
#include "picker.h"
#include "scanner.h"
#include "still.h"
#include "winapps.h"
#include <QGuiApplication>
#include <QFileInfo>
#include <QQmlApplicationEngine>
#include <csignal>

// One program for all GlOS apps. The name it is started by says which one: glos-files, glos-calculator and so on.
// glos-picker is Files too, for when another app wants a file.
int main(int argc, char **argv) {
    const QString name = QFileInfo(QString::fromLocal8Bit(argv[0])).fileName();
    const QString page = name.section(u'-', 1, 1);
    signal(SIGPIPE, SIG_IGN);
    // Three small things that the script behind Windows apps asks.
    if (page == u"windows" && argc > 1 && !qstrcmp(argv[1], "--vulkan")) return puts(WinApps::vulkan() ? "yes" : "no") < 0;
    if (page == u"windows" && argc > 3 && !qstrcmp(argv[1], "--icon")) return QCoreApplication(argc, argv), WinApps::saveIcon(QString::fromLocal8Bit(argv[2]), QString::fromLocal8Bit(argv[3]));
    if (page == u"windows" && argc > 4 && !qstrcmp(argv[1], "--link")) return QCoreApplication(argc, argv), WinApps::link(QString::fromLocal8Bit(argv[2]), QString::fromLocal8Bit(argv[3]), QString::fromLocal8Bit(argv[4]));
    // The look for other Qt apps is not for this one, but it is for what this one starts.
    const QByteArray theme = qgetenv("QT_QPA_PLATFORMTHEME");
    qunsetenv("QT_QPA_PLATFORMTHEME");
    QGuiApplication app(argc, argv);
    if (!theme.isEmpty()) qputenv("QT_QPA_PLATFORMTHEME", theme);
    app.setApplicationName(name);
    app.setDesktopFileName(name);
    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.addImageProvider(QStringLiteral("app"), new AppArt);
    engine.addImageProvider(QStringLiteral("still"), new Stills);
    engine.addImageProvider(QStringLiteral("sheet"), new Stills(true));
    engine.addImageProvider(QStringLiteral("scan"), new ScanPicture);
    if (page == u"picker") {
        app.setQuitOnLastWindowClosed(false);
        return (new Picker(&engine))->start() ? app.exec() : 1;
    }
    engine.loadFromModule("GlOSApps", page.isEmpty() ? QStringLiteral("Files") : page.at(0).toUpper() + page.mid(1));
    return app.exec();
}
