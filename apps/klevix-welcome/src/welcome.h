// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The small amount of system state Welcome needs beyond org.klevix.ui:
// whether the first run is over, and which Flatpak apps are already there.

#pragma once

#include <QObject>
#include <QQmlEngine>

class Welcome : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit Welcome(QObject *parent = nullptr);

    // ~/.config/klevix/welcome-done
    static QString doneFile();
    // True when autostart should not open the window.
    static bool skipFirstRun();

    // Remember that the first run is over (autostart stops opening Welcome).
    Q_INVOKABLE bool markDone() const;
    Q_INVOKABLE bool isDone() const;
    // A Flatpak app installed for the system or for this user.
    Q_INVOKABLE bool flatpakInstalled(const QString &appId) const;
};
