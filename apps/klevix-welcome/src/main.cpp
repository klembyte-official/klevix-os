// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "appmain.h"
#include "welcome.h"

#include <QtQml/qqmlextensionplugin.h>

#include <cstring>
#include <vector>

Q_IMPORT_QML_PLUGIN(org_klevix_uiPlugin)

int main(int argc, char **argv)
{
    // --first-run (autostart): open only once per user, and never on test
    // machines that carry /etc/klevix/no-welcome.
    std::vector<char *> args;
    bool firstRun = false;
    for (int i = 0; i < argc; ++i) {
        if (i > 0 && std::strcmp(argv[i], "--first-run") == 0)
            firstRun = true;
        else
            args.push_back(argv[i]);
    }
    if (firstRun && Welcome::skipFirstRun())
        return 0;
    args.push_back(nullptr);
    int count = int(args.size()) - 1;

    return Klevix::runApp(count, args.data(),
                          {QStringLiteral("org.klevix.welcome"), QStringLiteral("Welcome to Klevix"),
                           QStringLiteral("org.klevix.welcome"), QStringLiteral("Main")});
}
