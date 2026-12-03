// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "desktop.h"

#include <KWindowEffects>

#include <QClipboard>
#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QEvent>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QGuiApplication>
#include <QLocale>
#include <QPalette>
#include <QProcess>
#include <QStandardPaths>
#include <QSysInfo>
#include <QUrl>
#include <QWindow>

#include <pwd.h>
#include <unistd.h>

namespace {

const QString kLiteFlag = QStringLiteral("/etc/klevix/lite");

QMap<QString, QString> readOsRelease()
{
    QMap<QString, QString> values;
    for (const QString &path : {QStringLiteral("/etc/os-release"), QStringLiteral("/usr/lib/os-release")}) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
            continue;
        while (!file.atEnd()) {
            const QString line = QString::fromUtf8(file.readLine()).trimmed();
            const qsizetype eq = line.indexOf(QLatin1Char('='));
            if (eq <= 0 || line.startsWith(QLatin1Char('#')))
                continue;
            QString value = line.mid(eq + 1).trimmed();
            if (value.size() >= 2 && (value.startsWith(QLatin1Char('"')) || value.startsWith(QLatin1Char('\''))))
                value = value.mid(1, value.size() - 2);
            values.insert(line.left(eq), value);
        }
        break;
    }
    return values;
}

// Find key in a KDE ini file. Group names are written as "[A][B]" in the
// file; pass them as "A][B".
bool findInIni(const QString &path, const QString &group, const QString &key, QString *out)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return false;
    QString current;
    while (!file.atEnd()) {
        const QString line = QString::fromUtf8(file.readLine()).trimmed();
        if (line.isEmpty() || line.startsWith(QLatin1Char('#')))
            continue;
        if (line.startsWith(QLatin1Char('[')) && line.endsWith(QLatin1Char(']'))) {
            current = line.mid(1, line.size() - 2);
            continue;
        }
        if (current != group)
            continue;
        const qsizetype eq = line.indexOf(QLatin1Char('='));
        if (eq <= 0)
            continue;
        QString name = line.left(eq).trimmed();
        if (name.endsWith(QLatin1String("[$i]")))
            name.chop(4);
        if (name == key) {
            *out = line.mid(eq + 1).trimmed();
            return true;
        }
    }
    return false;
}

} // namespace

Desktop::Desktop(QObject *parent)
    : QObject(parent)
    , m_release(readOsRelease())
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    m_watcher.addPath(config);
    if (QFile::exists(config + QStringLiteral("/kdeglobals")))
        m_watcher.addPath(config + QStringLiteral("/kdeglobals"));
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &Desktop::reloadTheme);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this, config](const QString &path) {
        // KDE replaces the file on save; watch the new one.
        if (QFile::exists(path) && !m_watcher.files().contains(path))
            m_watcher.addPath(path);
        reloadTheme();
    });
    qApp->installEventFilter(this);
    reloadTheme();
}

bool Desktop::eventFilter(QObject *watched, QEvent *event)
{
    if (watched == qApp && event->type() == QEvent::ApplicationPaletteChange)
        reloadTheme();
    return QObject::eventFilter(watched, event);
}

QString Desktop::readConfig(const QString &file, const QString &group, const QString &key,
                            const QString &fallback) const
{
    QStringList paths = QStandardPaths::locateAll(QStandardPaths::GenericConfigLocation, file);
    for (const QString &dir : {QStringLiteral("/usr/share/klevix/xdg"), QStringLiteral("/etc/xdg")}) {
        const QString path = dir + QLatin1Char('/') + file;
        if (!paths.contains(path))
            paths.append(path);
    }
    QString value;
    for (const QString &path : std::as_const(paths)) {
        if (findInIni(path, group, key, &value))
            return value;
    }
    return fallback;
}

void Desktop::reloadTheme()
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    if (QFile::exists(config + QStringLiteral("/kdeglobals")) && !m_watcher.files().contains(config + QStringLiteral("/kdeglobals")))
        m_watcher.addPath(config + QStringLiteral("/kdeglobals"));

    // Klevix is dark unless the user picked a light colour scheme.
    const QString scheme = readConfig(QStringLiteral("kdeglobals"), QStringLiteral("General"), QStringLiteral("ColorScheme"));
    const bool dark = !scheme.contains(QLatin1String("Light"), Qt::CaseInsensitive);

    QColor accent(0xFF, 0x7A, 0x2F);
    const QStringList rgb = readConfig(QStringLiteral("kdeglobals"), QStringLiteral("General"), QStringLiteral("AccentColor"))
                                .split(QLatin1Char(','));
    if (rgb.size() >= 3) {
        const QColor c(rgb[0].toInt(), rgb[1].toInt(), rgb[2].toInt());
        if (c.isValid())
            accent = c;
    }
    const bool lite = QFile::exists(kLiteFlag);
    if (dark != m_dark || accent != m_accent || lite != m_lite) {
        m_dark = dark;
        m_accent = accent;
        m_lite = lite;
        Q_EMIT themeChanged();
    }
}

QString Desktop::userName() const
{
    const struct passwd *pw = getpwuid(getuid());
    return pw ? QString::fromLocal8Bit(pw->pw_name) : qEnvironmentVariable("USER");
}

QString Desktop::realName() const
{
    const struct passwd *pw = getpwuid(getuid());
    if (!pw || !pw->pw_gecos)
        return userName();
    const QString gecos = QString::fromLocal8Bit(pw->pw_gecos).section(QLatin1Char(','), 0, 0).trimmed();
    return gecos.isEmpty() ? userName() : gecos;
}

QString Desktop::hostName() const
{
    return QSysInfo::machineHostName();
}

QString Desktop::kernel() const
{
    return QSysInfo::kernelVersion();
}

bool Desktop::launch(const QString &desktopId) const
{
    QString id = desktopId;
    if (id.endsWith(QLatin1String(".desktop")))
        id.chop(8);
    if (hasProgram(QStringLiteral("kstart")))
        return QProcess::startDetached(QStringLiteral("kstart"), {QStringLiteral("--application"), id});
    const QString file = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop"));
    if (file.isEmpty())
        return false;
    return QProcess::startDetached(QStringLiteral("kioclient"), {QStringLiteral("exec"), file});
}

bool Desktop::openSettings(const QString &module) const
{
    if (hasProgram(QStringLiteral("systemsettings")))
        return QProcess::startDetached(QStringLiteral("systemsettings"), {module});
    return QProcess::startDetached(QStringLiteral("kcmshell6"), {module});
}

bool Desktop::openUrl(const QString &url) const
{
    const QUrl u(url);
    // Only secure web pages: URLs here often come from store data (untrusted),
    // so never http, local files or anything that could run a program.
    if (!u.isValid() || u.scheme() != QLatin1String("https") || u.host().isEmpty())
        return false;
    return QDesktopServices::openUrl(u);
}

bool Desktop::startDetached(const QString &program, const QStringList &args) const
{
    return QProcess::startDetached(program, args);
}

bool Desktop::hasProgram(const QString &name) const
{
    return !QStandardPaths::findExecutable(name).isEmpty();
}

bool Desktop::fileExists(const QString &path) const
{
    return QFile::exists(path);
}

QString Desktop::readFile(const QString &path) const
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};
    return QString::fromUtf8(file.read(1 << 20));
}

bool Desktop::writeDataFile(const QString &name, const QString &text) const
{
    const QString base = QFileInfo(name).fileName();
    if (base.isEmpty() || base.startsWith(QLatin1Char('.')))
        return false;
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/klevix");
    QDir().mkpath(dir);
    QSaveFile file(dir + QLatin1Char('/') + base);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text))
        return false;
    file.write(text.toUtf8());
    return file.commit();
}

void Desktop::copyText(const QString &text) const
{
    QGuiApplication::clipboard()->setText(text);
}

void Desktop::blurBehind(QWindow *window, bool enable) const
{
    if (window && QGuiApplication::platformName() != QLatin1String("offscreen"))
        KWindowEffects::enableBlurBehind(window, enable && !m_lite);
}

QString Desktop::formatBytes(double bytes) const
{
    return QLocale().formattedDataSize(qint64(bytes), 1, QLocale::DataSizeTraditionalFormat);
}

QString Desktop::formatDuration(double seconds) const
{
    const qint64 s = qint64(seconds);
    const qint64 days = s / 86400, hours = (s % 86400) / 3600, minutes = (s % 3600) / 60;
    if (days > 0)
        return QStringLiteral("%1 d %2 h").arg(days).arg(hours);
    if (hours > 0)
        return QStringLiteral("%1 h %2 min").arg(hours).arg(minutes);
    return QStringLiteral("%1 min").arg(minutes);
}
