# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Klevix Settings: the everyday settings, with links into KDE System
# Settings for the details. System changes go through the klevix CLI.

set_source_files_properties(qml/Router.qml qml/MigrateState.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

klevix_flat_qml(SETTINGS_QML
    qml/Main.qml
    qml/Router.qml
    qml/Cli.qml
    qml/MigrateState.qml
    qml/RowGroup.qml
    qml/KcmRow.qml
    qml/PageIntro.qml
    qml/QuickTile.qml
    qml/SpecRow.qml
    qml/SettingsSearch.qml
    qml/pages/SystemPage.qml
    qml/pages/AppearancePage.qml
    qml/pages/DisplayPage.qml
    qml/pages/SoundPage.qml
    qml/pages/BluetoothPage.qml
    qml/pages/NetworkPage.qml
    qml/pages/RemoteDesktopPage.qml
    qml/pages/PowerPage.qml
    qml/pages/AppsPage.qml
    qml/pages/MigratePage.qml
    qml/pages/AccountsPage.qml
    qml/pages/PrivacyPage.qml
    qml/pages/UpdatesPage.qml
    qml/pages/AccessibilityPage.qml
    qml/pages/AboutPage.qml
)

qt_add_executable(klevix-settings src/main.cpp)
qt_add_qml_module(klevix-settings
    URI org.klevix.settings
    VERSION 1.0
    QML_FILES ${SETTINGS_QML}
)
target_link_libraries(klevix-settings PRIVATE klevixui klevixuiplugin)

install(TARGETS klevix-settings RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES org.klevix.settings.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Its own icon in the Klevix family, so the apps tell apart in the taskbar.
install(FILES org.klevix.settings.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
