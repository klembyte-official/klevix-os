// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "appmain.h"

#include <QtQml/qqmlextensionplugin.h>

Q_IMPORT_QML_PLUGIN(org_klevix_uiPlugin)

int main(int argc, char **argv)
{
    return Klevix::runApp(argc, argv,
                          {QStringLiteral("org.klevix.center"), QStringLiteral("Klevix Center"),
                           QStringLiteral("org.klevix.center"), QStringLiteral("Main")});
}
