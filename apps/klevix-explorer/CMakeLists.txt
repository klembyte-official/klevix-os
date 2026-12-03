# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Klevix Explorer: the file manager. Tabs, grid and list views, search,
# Quick Look, the freedesktop trash, drives with eject, and copy/move/delete
# in a worker thread. One process, a new window per start.

set_source_files_properties(qml/Prefs.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
klevix_flat_qml(EXPLORER_QML
    qml/Main.qml
    qml/Prefs.qml
    qml/Sidebar.qml
    qml/DriveItem.qml
    qml/TabStrip.qml
    qml/FolderTab.qml
    qml/PathBar.qml
    qml/ToolIcon.qml
    qml/FileIcon.qml
    qml/GridItem.qml
    qml/ListItem.qml
    qml/ListHeader.qml
    qml/RenameField.qml
    qml/StatusBar.qml
    qml/KMenu.qml
    qml/KMenuItem.qml
    qml/ItemMenu.qml
    qml/OperationCard.qml
    qml/KDialog.qml
    qml/ConflictDialog.qml
    qml/PropertiesDialog.qml
    qml/QuickLook.qml
    qml/EmptyState.qml
)

qt_add_executable(klevix-explorer src/main.cpp)
qt_add_qml_module(klevix-explorer
    URI org.klevix.explorer
    VERSION 1.0
    SOURCES
        src/fsutil.h src/fsutil.cpp
        src/trash.h src/trash.cpp
        src/places.h src/places.cpp
        src/foldermodel.h src/foldermodel.cpp
        src/fileoperations.h src/fileoperations.cpp
        src/fileclipboard.h src/fileclipboard.cpp
        src/explorer.h src/explorer.cpp
    QML_FILES
        ${EXPLORER_QML}
)
target_include_directories(klevix-explorer PRIVATE src)
target_link_libraries(klevix-explorer PRIVATE klevixui klevixuiplugin)

install(TARGETS klevix-explorer RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES org.klevix.explorer.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Its own icon in the Klevix family, so the apps tell apart in the taskbar.
install(FILES org.klevix.explorer.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
