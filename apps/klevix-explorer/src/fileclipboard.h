// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Files on the system clipboard, in the formats Dolphin, the Plasma desktop
// and GTK file managers use: text/uri-list, x-special/gnome-copied-files and
// application/x-kde-cutselection (plus the paths as plain text). Updates
// when the clipboard changes (a signal from the compositor, no polling).

#pragma once

#include <QObject>
#include <QQmlEngine>
#include <QStringList>

class FileClipboard : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool canPaste READ canPaste NOTIFY changed)
    Q_PROPERTY(bool isCut READ isCut NOTIFY changed)
    // Paths that were cut (shown faded until they are pasted).
    Q_PROPERTY(QStringList cutPaths READ cutPaths NOTIFY changed)

public:
    explicit FileClipboard(QObject *parent = nullptr);

    // The local paths on the clipboard; `cut` tells a cut from a copy.
    static QStringList read(bool *cut);
    static void clearIfCut();

    bool canPaste() const { return !m_paths.isEmpty(); }
    bool isCut() const { return m_cut; }
    QStringList cutPaths() const { return m_cut ? m_paths : QStringList(); }

    Q_INVOKABLE void copy(const QStringList &paths);
    Q_INVOKABLE void cut(const QStringList &paths);
    Q_INVOKABLE void copyText(const QString &text);

Q_SIGNALS:
    void changed();

private:
    void put(const QStringList &paths, bool cut);
    void refresh();

    QStringList m_paths;
    bool m_cut = false;
};
