// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "appmain.h"

#include <QCommandLineParser>
#include <QDir>
#include <QFileInfo>
#include <QFont>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <functional>
#include <memory>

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

// A path from the command line, made absolute against this process's working
// directory (the running instance has its own). URLs other than local files
// ("trash:/") stay as they are.
QString absoluteArgument(const QString &arg)
{
    if (arg.startsWith(QLatin1Char('~')))
        return QDir::homePath() + arg.mid(1);
    if (!QFileInfo::exists(arg) && arg.contains(QLatin1Char(':'))) {
        const QUrl url(arg);
        if (url.isValid() && !url.scheme().isEmpty())
            return url.isLocalFile() ? url.toLocalFile() : arg;
    }
    return QDir::cleanPath(QDir::current().absoluteFilePath(arg));
}

} // namespace

// Opens the windows of a window-per-start app; QML reaches it as
// `klevixWindows`. Windows are deleted when they are closed.
class WindowFactory : public QObject
{
    Q_OBJECT

public:
    WindowFactory(QQmlEngine *engine, const AppInfo &info)
        : m_component(engine, info.qmlModule, info.qmlType)
    {
    }

    ~WindowFactory() override
    {
        for (const QPointer<QQuickWindow> &window : std::as_const(m_windows))
            delete window.data();
    }

    QQuickWindow *create(const QStringList &args, const QString &page = {})
    {
        if (m_component.isError()) {
            qWarning().noquote() << m_component.errorString();
            return nullptr;
        }
        QObject *object = m_component.createWithInitialProperties({{QStringLiteral("startArguments"), args}});
        auto *window = qobject_cast<QQuickWindow *>(object);
        if (!window) {
            if (object)
                qWarning().noquote() << m_component.errorString();
            delete object;
            return nullptr;
        }
        if (!page.isEmpty())
            window->setProperty("currentPage", page);
        m_windows.append(window);
        connect(window, &QWindow::visibleChanged, this, [this, window](bool visible) {
            if (!visible) {
                m_windows.removeAll(window);
                window->deleteLater();
            }
        });
        window->show();
        window->raise();
        window->requestActivate();
        return window;
    }

    Q_INVOKABLE void open(const QStringList &args) { create(args); }

private:
    QQmlComponent m_component;
    QList<QPointer<QQuickWindow>> m_windows;
};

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
    parser.addPositionalArgument(QStringLiteral("paths"), QStringLiteral("Files, folders or URLs to open."),
                                 QStringLiteral("[paths...]"));
    parser.process(app);
    const QString page = parser.value(pageOption);
    const bool screenshots = parser.isSet(shotOption);
    QStringList startArguments;
    for (const QString &arg : parser.positionalArguments())
        startArguments.append(absoluteArgument(arg));

    // One process per user: hand the page (or the paths to open in a new
    // window) to the running one and quit. The socket lives in the user's
    // private runtime directory (only they can reach it); /tmp would let
    // another user take or poke it.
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
            if (info.windowPerStart)
                probe.write("open "
                            + QJsonDocument(QJsonObject{{QStringLiteral("paths"), QJsonArray::fromStringList(startArguments)},
                                                        {QStringLiteral("page"), page}})
                                  .toJson(QJsonDocument::Compact)
                            + '\n');
            else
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
    engine.rootContext()->setContextProperty(QStringLiteral("startArguments"), startArguments);
    QQuickWindow *window = nullptr;
    std::unique_ptr<WindowFactory> windows;
    if (info.windowPerStart) {
        windows = std::make_unique<WindowFactory>(&engine, info);
        engine.rootContext()->setContextProperty(QStringLiteral("klevixWindows"), windows.get());
        window = windows->create(startArguments, page);
        if (!window)
            return 1;
    } else {
        QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                         []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
        engine.loadFromModule(info.qmlModule, info.qmlType);
        if (engine.rootObjects().isEmpty())
            return 1;
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
        if (!window)
            return 1;
        if (!page.isEmpty())
            window->setProperty("currentPage", page);
    }

    WindowFactory *factory = windows.get();
    QObject::connect(&server, &QLocalServer::newConnection, &app, [&server, window, factory]() {
        while (QLocalSocket *socket = server.nextPendingConnection()) {
            auto handled = std::make_shared<bool>(false);
            auto handle = [socket, window, factory, handled]() {
                if (*handled || !socket->canReadLine())
                    return;
                *handled = true;
                const QString line = QString::fromUtf8(socket->readLine()).trimmed();
                if (factory && line.startsWith(QLatin1String("open "))) {
                    const QJsonObject message = QJsonDocument::fromJson(line.mid(5).toUtf8()).object();
                    QStringList args;
                    for (const QJsonValue &value : message.value(QStringLiteral("paths")).toArray())
                        args.append(value.toString());
                    factory->create(args, message.value(QStringLiteral("page")).toString());
                } else if (!factory && line.startsWith(QLatin1String("activate"))) {
                    const QString requested = line.mid(8).trimmed();
                    if (!requested.isEmpty())
                        window->setProperty("currentPage", requested);
                    window->show();
                    window->raise();
                    window->requestActivate();
                }
                socket->disconnectFromServer();
            };
            // The line may already be there (the other start writes and quits).
            QObject::connect(socket, &QLocalSocket::readyRead, socket, handle);
            QObject::connect(socket, &QLocalSocket::disconnected, socket, [socket, handle]() {
                handle();
                socket->deleteLater();
            });
            handle();
        }
    });

    if (screenshots)
        screenshotPages(window, parser.value(shotOption), parser.value(delayOption).toInt());

    const int code = app.exec();
    windows.reset(); // close the windows while the engine still exists
    return code;
}

} // namespace Klevix

#include "appmain.moc"
