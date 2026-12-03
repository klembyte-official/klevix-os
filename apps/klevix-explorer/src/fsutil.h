// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Small file-system helpers shared by the models and the file operations.
// Nothing here follows symbolic links: a link is handled as the link itself.
// Safe to call from worker threads.

#pragma once

#include <QString>

#include <atomic>

namespace FsUtil {

// The path exists (a broken symbolic link counts).
bool exists(const QString &path);
// A real directory, not a link to one.
bool isRealDir(const QString &path);
bool isSymlink(const QString &path);
// Both paths are on the same file system (a rename moves without copying).
bool sameDevice(const QString &a, const QString &b);

// "name (2).ext" (or the next free number) when `name` is taken in `dir`.
QString uniqueName(const QString &dir, const QString &name);
// Split "photo.jpg" into "photo" and ".jpg" (".tar.gz" stays together).
void splitName(const QString &name, QString *stem, QString *extension);

struct TreeSize {
    qint64 bytes = 0;
    qint64 files = 0;
    qint64 folders = 0;
};
// Add the size of a file or a whole folder (links count as themselves).
void addTreeSize(const QString &path, TreeSize *size, const std::atomic<bool> *cancel = nullptr);

// Delete a file, a link or a folder with everything in it. Returns false and
// sets `error` when something could not be removed. `removed` counts the items removed.
bool removeTree(const QString &path, QString *error, const std::atomic<bool> *cancel = nullptr,
                std::atomic<qint64> *removed = nullptr);

} // namespace FsUtil
