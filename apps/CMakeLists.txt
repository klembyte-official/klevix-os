# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# The own Klevix apps: Klevix Center, Settings, Welcome and Explorer. They share the
# org.klevix.ui module (design system and system helpers), linked statically
# into each app so nothing extra is loaded at idle.

cmake_minimum_required(VERSION 3.25)
project(klevix-apps VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 Network)
find_package(Qt6Keychain REQUIRED)
find_package(KF6WindowSystem REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)
set(QT_QML_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/qml")
include(GNUInstallDirs)

option(KLEVIX_BUILD_TESTS "Build the offscreen QML smoke test" ON)

# Put every QML/JS file of an app module at the module root in the
# resources, next to its qmldir, so files kept in qml/ and qml/pages/ see each
# other and the module's singletons through the implicit directory import
# (importing the module by its own URI from a subdirectory is ambiguous).
# Usage: klevix_flat_qml(VAR qml/Main.qml qml/pages/Home.qml ...)
function(klevix_flat_qml out)
    foreach(file IN LISTS ARGN)
        get_filename_component(name "${file}" NAME)
        set_source_files_properties("${file}" PROPERTIES QT_RESOURCE_ALIAS "${name}")
    endforeach()
    set(${out} ${ARGN} PARENT_SCOPE)
endfunction()

add_subdirectory(klevix-ui)
set(KLEVIX_APPS "klevix-center;klevix-settings;klevix-welcome;klevix-explorer" CACHE STRING "The apps to build")
foreach(app IN LISTS KLEVIX_APPS)
    add_subdirectory(${app})
endforeach()
