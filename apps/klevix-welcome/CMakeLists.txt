# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Welcome to Klevix: the first-run wizard (look, apps, privacy, account and
# a short tour). Started once by autostart with --first-run, and from the
# start menu at any time.

# The intro animation comes unchanged from the logo library
# (desktop/branding/animated). Qt cannot play the animated SVG, so the GIF
# rendering of it is embedded.
set(KLEVIX_ANIMATED_DIR "${KLEVIX_BRANDING_DIR}/../animated")
configure_file("${KLEVIX_ANIMATED_DIR}/klevix-intro-on-dark.gif"
               "${CMAKE_CURRENT_BINARY_DIR}/assets/klevix-intro-on-dark.gif" COPYONLY)
set_source_files_properties("${CMAKE_CURRENT_BINARY_DIR}/assets/klevix-intro-on-dark.gif"
    PROPERTIES QT_RESOURCE_ALIAS "assets/klevix-intro-on-dark.gif")

set_source_files_properties(qml/Wizard.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
# Every QML file sits next to the qmldir at the module root, so the files
# see each other (and the Wizard singleton) by name.
klevix_flat_qml(WELCOME_QML
    qml/Main.qml
    qml/Wizard.qml
    qml/StepIntro.qml
    qml/StepLook.qml
    qml/StepApps.qml
    qml/StepMigrate.qml
    qml/StepPrivacy.qml
    qml/StepAccount.qml
    qml/StepDone.qml
    qml/StepHeader.qml
    qml/StepProgress.qml
    qml/DesktopPreview.qml
    qml/Swatch.qml
    qml/AppTile.qml
    qml/KeyCap.qml
    qml/InstallList.qml
    qml/Bullet.qml
    qml/Glow.qml
)
# Loaded at run time so a missing org.kde.prison only hides the QR code.
set_source_files_properties(qml/QrCode.qml PROPERTIES QT_RESOURCE_ALIAS "QrCode.qml")

qt_add_executable(klevix-welcome src/main.cpp)
qt_add_qml_module(klevix-welcome
    URI org.klevix.welcome
    VERSION 1.0
    SOURCES
        src/welcome.h src/welcome.cpp
    QML_FILES
        ${WELCOME_QML}
    RESOURCES
        qml/QrCode.qml
        "${CMAKE_CURRENT_BINARY_DIR}/assets/klevix-intro-on-dark.gif"
)
target_include_directories(klevix-welcome PRIVATE src)
target_link_libraries(klevix-welcome PRIVATE klevixui klevixuiplugin)

install(TARGETS klevix-welcome RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES org.klevix.welcome.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES "${KLEVIX_BRANDING_DIR}/klevix-appicon.svg"
        DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps
        RENAME org.klevix.welcome.svg)

# Autostart lives in /etc/xdg/autostart, also when the prefix is /usr.
if(CMAKE_INSTALL_FULL_SYSCONFDIR MATCHES "^/usr")
    set(KLEVIX_AUTOSTART_DIR "/etc/xdg/autostart")
else()
    set(KLEVIX_AUTOSTART_DIR "${CMAKE_INSTALL_FULL_SYSCONFDIR}/xdg/autostart")
endif()
install(FILES org.klevix.welcome-autostart.desktop DESTINATION ${KLEVIX_AUTOSTART_DIR})
