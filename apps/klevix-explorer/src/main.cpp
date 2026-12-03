// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "appmain.h"

#include <QtQml/qqmlextensionplugin.h>

Q_IMPORT_QML_PLUGIN(org_klevix_uiPlugin)

int main(int argc, char **argv)
{
    // Every start opens a new window in the one running process.
    Klevix::AppInfo info{QStringLiteral("org.klevix.explorer"), QStringLiteral("Klevix Explorer"),
                         QStringLiteral("org.klevix.explorer"), QStringLiteral("Main")};
    info.windowPerStart = true;
    return Klevix::runApp(argc, argv, info);
}
