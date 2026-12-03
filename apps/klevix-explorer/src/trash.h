// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The freedesktop.org Trash specification (1.0): the home trash in
// $XDG_DATA_HOME/Trash for files on the home drive, and $topdir/.Trash/$uid
// or $topdir/.Trash-$uid on other drives. Shared with Dolphin and the
// desktop. Plain functions, safe to call from worker threads.

#pragma once

#include <QDateTime>
#include <QList>
#include <QString>
#include <QStringList>

namespace Trash {

struct Entry {
    QString filesPath;    // the item inside <trash>/files
    QString infoPath;     // its <trash>/info/<name>.trashinfo
    QString originalPath; // where it was
    QDateTime deletedAt;
};

// $XDG_DATA_HOME/Trash
QString homeTrash();
// Every trash directory that exists: the home trash and those of mounted drives.
QStringList trashDirs();
// Everything in every trash.
QList<Entry> list();
// The entry of an item inside <trash>/files (infoPath empty if it is not one).
Entry entryFor(const QString &filesPath);
// True for a path inside a trash's files directory.
bool isInTrash(const QString &path);

// Move a file or folder to the trash of its drive. Returns an error message,
// or an empty string on success.
QString moveToTrash(const QString &path);
// Put a trashed item back where it was (as "name (2)" if that name is taken
// meanwhile). Returns an error message, or an empty string on success.
QString restore(const QString &filesPath, QString *restoredTo = nullptr);

} // namespace Trash
