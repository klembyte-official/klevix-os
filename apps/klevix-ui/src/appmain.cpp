// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "appmain.h"

#include <QCommandLineParser>
#include <QDir>
#include <QFont>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>

#include <unistd.h>

namespace Klevix {

namespace {

// Offscreen mode for the build: show every page in turn and save a PNG of each.
void screenshotPages(QQuickWindow *window, const QString &dir, int delayMs)
{
    QDir().mkpath(dir);
    const QStringList pages = window->property("pageKeys").toStringList();
    auto queue = std::make_shared<QStringList>(pages.isEmpty() ? QStringList{QStringLiteral("main")} : pages);
    auto step = std::make_shared<std::function<void()>>();
    *step = [window, dir, delayMs, queue, step]() {
        if (queue->isEmpty()) {
            QGuiApplication::exit(0);
            return;
        }
        const QString key = queue->takeFirst();
        if (key != QLatin1String("main"))
            window->setProperty("currentPage", key);
        QTimer::singleShot(delayMs, window, [window, dir, key, step]() {
            const QImage image = window->grabWindow();
            const QString file = dir + QLatin1Char('/') + key + QStringLiteral(".png");
            if (image.isNull() || !image.save(file))
                qWarning("klevix: could not save %s", qPrintable(file));
            (*step)();
        });
    };
    (*step)();
}

} // namespace

int runApp(int argc, char **argv, const AppInfo &info)
{
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationName(info.id);
    QGuiApplication::setApplicationDisplayName(info.displayName);
    QGuiApplication::setOrganizationName(QStringLiteral("klevix"));
    QGuiApplication::setDesktopFileName(info.id);
    QGuiApplication::setWindowIcon(QIcon::fromTheme(info.id, QIcon(QStringLiteral(":/qt/qml/org/klevix/ui/assets/klevix-appicon.svg"))));

    QCommandLineParser parser;
    parser.setApplicationDescription(info.displayName);
    parser.addHelpOption();
    const QCommandLineOption pageOption(QStringLiteral("page"), QStringLiteral("Open this page."), QStringLiteral("name"));
    const QCommandLineOption shotOption(QStringLiteral("screenshot"),
                                        QStringLiteral("Save a PNG of every page into this directory, then quit."),
                                        QStringLiteral("dir"));
    const QCommandLineOption delayOption(QStringLiteral("screenshot-delay"), QStringLiteral("Milliseconds per page."),
                                         QStringLiteral("ms"), QStringLiteral("900"));
    parser.addOptions({pageOption, shotOption, delayOption});
    parser.process(app);
    const QString page = parser.value(pageOption);
    const bool screenshots = parser.isSet(shotOption);

    // One instance per user: hand the page to the running one and quit.
    // The socket lives in the user's private runtime directory (only they can
    // reach it); /tmp would let another user take or poke it.
    QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (runtime.isEmpty())
        runtime = QDir::tempPath();
    const QString serverName = runtime + QLatin1Char('/') + info.id + QLatin1Char('-') + QString::number(getuid()) + QStringLiteral(".socket");
    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    if (!screenshots) {
        QLocalSocket probe;
        probe.connectToServer(serverName);
        if (probe.waitForConnected(300)) {
            probe.write((QStringLiteral("activate ") + page).toUtf8() + '\n');
            probe.waitForBytesWritten(300);
            return 0;
        }
        QLocalServer::removeServer(serverName);
        server.listen(serverName);
    }

    // Outside Plasma (or before its platform theme loads) use the Klevix icons,
    // and look for icon themes in the XDG data directories.
    QStringList iconPaths = QIcon::themeSearchPaths();
    const QStringList dataDirs = QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
    for (const QString &dir : dataDirs) {
        if (!iconPaths.contains(dir + QStringLiteral("/icons")))
            iconPaths.append(dir + QStringLiteral("/icons"));
    }
    QIcon::setThemeSearchPaths(iconPaths);
    if (QIcon::themeName().isEmpty() || QIcon::themeName() == QLatin1String("hicolor"))
        QIcon::setThemeName(QStringLiteral("Klevix-dark"));
    QIcon::setFallbackThemeName(QStringLiteral("breeze-dark"));

    QQuickStyle::setStyle(QStringLiteral("Basic"));
    QFont font(QStringLiteral("Inter"));
    font.setPointSizeF(10);
    font.setHintingPreference(QFont::PreferNoHinting);
    QGuiApplication::setFont(font);

    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule(info.qmlModule, info.qmlType);
    if (engine.rootObjects().isEmpty())
        return 1;
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    if (!window)
        return 1;
    if (!page.isEmpty())
        window->setProperty("currentPage", page);

    QObject::connect(&server, &QLocalServer::newConnection, window, [&server, window]() {
        while (QLocalSocket *socket = server.nextPendingConnection()) {
            QObject::connect(socket, &QLocalSocket::readyRead, window, [socket, window]() {
                const QString line = QString::fromUtf8(socket->readLine()).trimmed();
                if (line.startsWith(QLatin1String("activate"))) {
                    const QString requested = line.mid(8).trimmed();
                    if (!requested.isEmpty())
                        window->setProperty("currentPage", requested);
                    window->show();
                    window->raise();
                    window->requestActivate();
                }
                socket->deleteLater();
            });
        }
    });

    if (screenshots)
        screenshotPages(window, parser.value(shotOption), parser.value(delayOption).toInt());

    return app.exec();
}

} // namespace Klevix
