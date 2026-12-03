# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

# Logos come unchanged from the logo library (desktop/branding/svg).
set(KLEVIX_BRANDING_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../desktop/branding/svg"
    CACHE PATH "Directory with the Klevix logo SVG files")
set(KLEVIX_LOGOS)
foreach(logo klevix-mark klevix-mark-ember klevix-appicon klevix-logo-horizontal-on-dark
             klevix-logo-horizontal-on-light klevix-logo-stacked-on-dark klevix-logo-stacked-on-light)
    configure_file("${KLEVIX_BRANDING_DIR}/${logo}.svg" "${CMAKE_CURRENT_BINARY_DIR}/assets/${logo}.svg" COPYONLY)
    set_source_files_properties("${CMAKE_CURRENT_BINARY_DIR}/assets/${logo}.svg"
        PROPERTIES QT_RESOURCE_ALIAS "assets/${logo}.svg")
    list(APPEND KLEVIX_LOGOS "${CMAKE_CURRENT_BINARY_DIR}/assets/${logo}.svg")
endforeach()

set_source_files_properties(qml/Theme.qml qml/Notifier.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_library(klevixui STATIC)
qt_add_qml_module(klevixui
    URI org.klevix.ui
    VERSION 1.0
    RESOURCE_PREFIX /qt/qml
    SOURCES
        src/appmain.h src/appmain.cpp
        src/desktop.h src/desktop.cpp
        src/process.h src/process.cpp
        src/systemstats.h src/systemstats.cpp
        src/api.h src/api.cpp
        src/verifieddownload.h src/verifieddownload.cpp
        src/remotelogin.h src/remotelogin.cpp
    QML_FILES
        qml/Theme.qml
        qml/AppWindow.qml
        qml/SidebarShell.qml
        qml/NavItem.qml
        qml/PageHeader.qml
        qml/Page.qml
        qml/Card.qml
        qml/KButton.qml
        qml/KSwitch.qml
        qml/KTextField.qml
        qml/Segmented.qml
        qml/StatTile.qml
        qml/Bar.qml
        qml/Ring.qml
        qml/Sparkline.qml
        qml/Badge.qml
        qml/AppIcon.qml
        qml/Spinner.qml
        qml/Banner.qml
        qml/SettingRow.qml
        qml/SectionLabel.qml
        qml/KIcon.qml
        qml/Toast.qml
        qml/Glow.qml
        qml/Notifier.qml
    RESOURCES ${KLEVIX_LOGOS}
)
target_include_directories(klevixui PUBLIC src)
target_link_libraries(klevixui PUBLIC
    Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Network
    qt6keychain KF6::WindowSystem)
