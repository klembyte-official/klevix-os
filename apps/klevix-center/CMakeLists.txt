# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

set_source_files_properties(qml/CenterState.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
klevix_flat_qml(CENTER_QML
    qml/Main.qml
    qml/CenterState.qml
    qml/AppCard.qml
    qml/AppDetails.qml
    qml/QrCode.qml
    qml/Store.js
    qml/pages/HomePage.qml
    qml/pages/StorePage.qml
    qml/pages/LibraryPage.qml
    qml/pages/UpdatesPage.qml
    qml/pages/PerformancePage.qml
    qml/pages/SnapshotsPage.qml
    qml/pages/AccountPage.qml
    qml/pages/AboutPage.qml
)

qt_add_executable(klevix-center src/main.cpp)
qt_add_qml_module(klevix-center
    URI org.klevix.center
    VERSION 1.0
    QML_FILES ${CENTER_QML}
)
target_link_libraries(klevix-center PRIVATE klevixui klevixuiplugin)

install(TARGETS klevix-center RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES org.klevix.center.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Its own icon in the Klevix family, so the apps tell apart in the taskbar.
install(FILES org.klevix.center.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
