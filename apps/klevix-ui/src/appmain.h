// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Shared start-up for the Klevix apps: Inter as the UI font, the Klevix
// control style, one running process per user (a second start hands its
// arguments to the first and quits), and an offscreen screenshot mode the
// build uses to check every page.
//
// Positional arguments (paths or URLs; relative paths are made absolute) are
// available to QML as the context property `startArguments`. Apps that set
// `windowPerStart` open a new window for every start instead of raising the
// one they have: the root QML type then needs a `startArguments` property
// (each window gets its own), and QML can open more windows with
// `klevixWindows.open([paths])`.

#pragma once

#include <QString>

namespace Klevix {

struct AppInfo {
    QString id;          // "klevix-center": desktop file name and instance key
    QString displayName; // "Klevix Center"
    QString qmlModule;   // "org.klevix.center"
    QString qmlType;     // "Main"
    bool windowPerStart = false; // a new window for every start (one process)
};

int runApp(int argc, char **argv, const AppInfo &info);

} // namespace Klevix
