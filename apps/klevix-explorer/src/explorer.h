// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Everything else the explorer windows need from the system: opening files
// (with the default app or a chosen one), a terminal here, properties and
// folder sizes (computed in a worker thread), Quick Look previews, and path
// helpers for the path bar and drag and drop.

#pragma once

#include <QObject>
#include <QQmlEngine>
#include <QSize>
#include <QUrl>
#include <QVariantList>

#include <atomic>
#include <memory>

class Explorer : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit Explorer(QObject *parent = nullptr);
    ~Explorer() override;

    // Open with the default app.
    Q_INVOKABLE bool open(const QString &path) const;
    // The apps that open this kind of file: [{ id, name, icon, isDefault }],
    // the default app first.
    Q_INVOKABLE QVariantList appsFor(const QString &path) const;
    Q_INVOKABLE bool openWith(const QString &desktopId, const QStringList &paths) const;
    // WezTerm (the Klevix terminal), else Konsole, in this folder.
    Q_INVOKABLE bool openTerminal(const QString &dir) const;

    // { name, path, type, mimeType, isDir, isSymlink, target, size,
    //   modified, accessed, created, permissions, owner, group, location }
    Q_INVOKABLE QVariantMap properties(const QString &path) const;
    // Size of files and folders with everything in them, in a worker thread:
    // sizeReady(token, ...) follows. A new request cancels the last one.
    Q_INVOKABLE int computeSize(const QStringList &paths);
    Q_INVOKABLE void cancelSize();

    // "image", "text" or "" (nothing to preview).
    Q_INVOKABLE QString previewKind(const QString &path) const;
    // The size of a picture in pixels (read from its header only).
    Q_INVOKABLE QSize imageSize(const QString &path) const;
    // The start of a text file for Quick Look (at most 256 KiB).
    Q_INVOKABLE QString readText(const QString &path) const;

    // What the user typed in the path bar ("~/Music", "file:///tmp", "trash:"),
    // as a path; empty when it is no folder.
    Q_INVOKABLE QString resolveFolder(const QString &input, const QString &base) const;
    Q_INVOKABLE QString parentPath(const QString &path) const;
    Q_INVOKABLE QString fileName(const QString &path) const;
    Q_INVOKABLE bool isDir(const QString &path) const;
    Q_INVOKABLE bool exists(const QString &path) const;
    Q_INVOKABLE QUrl fileUrl(const QString &path) const;
    // "text/uri-list" content for a drag.
    Q_INVOKABLE QString uriList(const QStringList &paths) const;
    // Local paths from dropped URLs.
    Q_INVOKABLE QStringList localPaths(const QVariantList &urls) const;
    Q_INVOKABLE QString formatBytes(double bytes) const;

Q_SIGNALS:
    void sizeReady(int token, double bytes, double files, double folders, bool done);

private:
    int m_sizeToken = 0;
    std::shared_ptr<std::atomic<bool>> m_sizeCancel;
};
