// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Shared start-up for the Klevix apps: Inter as the UI font, the Klevix
// control style, one running instance per user (a second start hands its
// arguments to the first and quits), and an offscreen screenshot mode the
// build uses to check every page.

#pragma once

#include <QString>

namespace Klevix {

struct AppInfo {
    QString id;          // "klevix-center": desktop file name and instance key
    QString displayName; // "Klevix Center"
    QString qmlModule;   // "org.klevix.center"
    QString qmlType;     // "Main"
};

int runApp(int argc, char **argv, const AppInfo &info);

} // namespace Klevix
