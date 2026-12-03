// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "welcome.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>

Welcome::Welcome(QObject *parent)
    : QObject(parent)
{
}

QString Welcome::doneFile()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
        + QStringLiteral("/klevix/welcome-done");
}

bool Welcome::skipFirstRun()
{
    return QFile::exists(doneFile()) || QFile::exists(QStringLiteral("/etc/klevix/no-welcome"));
}

bool Welcome::markDone() const
{
    const QString path = doneFile();
    if (QFile::exists(path))
        return true;
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    file.write("1\n");
    file.close();

    // Hide the first-run autostart entry for this user, so later sign-ins do
    // not even start the program (a user entry with Hidden=true overrides
    // the one in /etc/xdg/autostart).
    const QString autostart = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                              + QStringLiteral("/autostart");
    QDir().mkpath(autostart);
    QFile hidden(autostart + QStringLiteral("/org.klevix.welcome-autostart.desktop"));
    if (hidden.open(QIODevice::WriteOnly | QIODevice::Truncate))
        hidden.write("[Desktop Entry]\nType=Application\nName=Welcome to Klevix\nHidden=true\n");
    return true;
}

bool Welcome::isDone() const
{
    return QFile::exists(doneFile());
}

bool Welcome::flatpakInstalled(const QString &appId) const
{
    if (appId.isEmpty() || appId.contains(QLatin1Char('/')))
        return false;
    const QString user = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
        + QStringLiteral("/flatpak/app/") + appId + QStringLiteral("/current");
    return QFile::exists(QStringLiteral("/var/lib/flatpak/app/") + appId + QStringLiteral("/current"))
        || QFile::exists(user);
}
