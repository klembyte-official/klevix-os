// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "trash.h"
#include "fsutil.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>

#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace Trash {

namespace {

QString uidString()
{
    return QString::number(::getuid());
}

bool makePrivateDir(const QString &path)
{
    const QByteArray native = QFile::encodeName(path);
    if (::mkdir(native.constData(), 0700) != 0 && errno != EEXIST)
        return false;
    struct stat st;
    // Never a link, and only ours: another user must not be able to plant it.
    return ::lstat(native.constData(), &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == ::getuid();
}

bool prepare(const QString &trash)
{
    return makePrivateDir(trash) && makePrivateDir(trash + QStringLiteral("/files"))
        && makePrivateDir(trash + QStringLiteral("/info"));
}

// $topdir/.Trash/$uid when the admin made a shared, sticky .Trash; it must
// not be a link.
QString sharedTopTrash(const QString &topdir)
{
    struct stat st;
    const QString shared = topdir + QStringLiteral("/.Trash");
    if (::lstat(QFile::encodeName(shared).constData(), &st) != 0 || !S_ISDIR(st.st_mode) || !(st.st_mode & S_ISVTX))
        return {};
    return shared + QLatin1Char('/') + uidString();
}

QString topTrashFor(const QString &topdir, bool create)
{
    const QString shared = sharedTopTrash(topdir);
    if (!shared.isEmpty() && (FsUtil::isRealDir(shared) || (create && prepare(shared))))
        return shared;
    const QString own = topdir + QStringLiteral("/.Trash-") + uidString();
    if (FsUtil::isRealDir(own) || (create && prepare(own)))
        return own;
    return {};
}

// The directory paths in .trashinfo files are relative to: none for the
// home trash, the drive's top directory for the others.
QString topdirOf(const QString &trash)
{
    if (trash == homeTrash())
        return {};
    QString parent = QFileInfo(trash).path();
    if (QFileInfo(parent).fileName() == QLatin1String(".Trash"))
        parent = QFileInfo(parent).path();
    return parent;
}

Entry readEntry(const QString &trash, const QString &name)
{
    Entry entry;
    entry.filesPath = trash + QStringLiteral("/files/") + name;
    entry.infoPath = trash + QStringLiteral("/info/") + name + QStringLiteral(".trashinfo");
    QFile file(entry.infoPath);
    if (!file.open(QIODevice::ReadOnly)) {
        entry.infoPath.clear();
        return entry;
    }
    bool inGroup = false;
    while (!file.atEnd()) {
        const QByteArray line = file.readLine(64 * 1024).trimmed();
        if (line.startsWith('[')) {
            inGroup = line == "[Trash Info]";
            continue;
        }
        if (!inGroup)
            continue;
        if (line.startsWith("Path=")) {
            QString path = QUrl::fromPercentEncoding(line.mid(5));
            if (!path.startsWith(QLatin1Char('/')))
                path = topdirOf(trash) + QLatin1Char('/') + path;
            entry.originalPath = QDir::cleanPath(path);
        } else if (line.startsWith("DeletionDate=")) {
            entry.deletedAt = QDateTime::fromString(QString::fromLatin1(line.mid(13)), Qt::ISODate);
        }
    }
    return entry;
}

} // namespace

QString homeTrash()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash");
}

QStringList trashDirs()
{
    QStringList dirs;
    QSet<QString> seen;
    const QString home = homeTrash();
    if (FsUtil::isRealDir(home)) {
        dirs.append(home);
        seen.insert(QFileInfo(home).canonicalFilePath());
    }
    // Every mount point (QStorageInfo leaves out RAM disks, which can have a
    // trash too); only a stat or two each.
    QStringList mountPoints;
    QFile mounts(QStringLiteral("/proc/self/mounts"));
    if (mounts.open(QIODevice::ReadOnly | QIODevice::Text)) {
        for (const QByteArray &line : mounts.readAll().split('\n')) {
            const QList<QByteArray> fields = line.split(' ');
            if (fields.size() < 3)
                continue;
            QByteArray point = fields.at(1);
            point.replace("\\040", " ").replace("\\011", "\t").replace("\\134", "\\");
            if (point.startsWith("/proc") || point.startsWith("/sys") || point == "/dev/pts")
                continue;
            mountPoints.append(QFile::decodeName(point));
        }
    } else {
        for (const QStorageInfo &volume : QStorageInfo::mountedVolumes())
            mountPoints.append(volume.rootPath());
    }
    for (const QString &point : std::as_const(mountPoints)) {
        const QString root = point == QLatin1String("/") ? QString() : point;
        const QString trash = topTrashFor(root, false);
        if (trash.isEmpty())
            continue;
        const QString canonical = QFileInfo(trash).canonicalFilePath();
        if (seen.contains(canonical))
            continue;
        seen.insert(canonical);
        dirs.append(trash);
    }
    return dirs;
}

QList<Entry> list()
{
    QList<Entry> entries;
    for (const QString &trash : trashDirs()) {
        const QStringList names = QDir(trash + QStringLiteral("/files"))
                                      .entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        for (const QString &name : names)
            entries.append(readEntry(trash, name));
    }
    return entries;
}

bool isInTrash(const QString &path)
{
    const QFileInfo info(path);
    const QString filesDir = info.path();
    if (QFileInfo(filesDir).fileName() != QLatin1String("files"))
        return false;
    const QString trash = QFileInfo(filesDir).path();
    return trashDirs().contains(trash);
}

Entry entryFor(const QString &filesPath)
{
    const QFileInfo info(filesPath);
    const QString trash = QFileInfo(info.path()).path();
    return readEntry(trash, info.fileName());
}

QString moveToTrash(const QString &path)
{
    const QString source = QDir::cleanPath(QFileInfo(path).absoluteFilePath());
    if (!FsUtil::exists(source))
        return QStringLiteral("%1 no longer exists.").arg(QFileInfo(source).fileName());
    if (isInTrash(source))
        return QStringLiteral("%1 is already in the trash.").arg(QFileInfo(source).fileName());

    // The home trash for files on the home drive, else the drive's own trash.
    QString trash = homeTrash();
    QString storedPath = source;
    const QString parent = QFileInfo(source).path();
    QDir().mkpath(QFileInfo(trash).path());
    if (!prepare(trash) || !FsUtil::sameDevice(parent, trash)) {
        QString topdir = QStorageInfo(parent).rootPath();
        if (topdir == QLatin1String("/"))
            topdir.clear();
        trash = topTrashFor(topdir, true);
        if (trash.isEmpty() || !FsUtil::sameDevice(parent, trash))
            return QStringLiteral("This drive has no trash. Delete %1 permanently instead.").arg(QFileInfo(source).fileName());
        storedPath = source.mid(topdir.size() + 1);
    }

    // Reserve a free name with the info file first (O_EXCL), as the spec asks.
    const QString filesDir = trash + QStringLiteral("/files");
    const QString infoDir = trash + QStringLiteral("/info");
    const QString baseName = QFileInfo(source).fileName();
    QString stem, extension;
    FsUtil::splitName(baseName, &stem, &extension);
    QString name;
    int fd = -1;
    for (int n = 1; n < 10000 && fd < 0; ++n) {
        name = n == 1 ? baseName : QStringLiteral("%1 (%2)%3").arg(stem).arg(n).arg(extension);
        if (FsUtil::exists(filesDir + QLatin1Char('/') + name))
            continue;
        const QByteArray info = QFile::encodeName(infoDir + QLatin1Char('/') + name + QStringLiteral(".trashinfo"));
        fd = ::open(info.constData(), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
        if (fd < 0 && errno != EEXIST)
            return QStringLiteral("Could not move to the trash: %1").arg(QString::fromLocal8Bit(std::strerror(errno)));
    }
    if (fd < 0)
        return QStringLiteral("Could not move to the trash.");

    const QByteArray content = "[Trash Info]\nPath=" + QUrl::toPercentEncoding(storedPath, "/")
        + "\nDeletionDate=" + QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-ddThh:mm:ss")).toLatin1() + "\n";
    const bool written = ::write(fd, content.constData(), size_t(content.size())) == content.size();
    ::close(fd);
    const QString infoPath = infoDir + QLatin1Char('/') + name + QStringLiteral(".trashinfo");
    const QString target = filesDir + QLatin1Char('/') + name;
    if (!written || ::rename(QFile::encodeName(source).constData(), QFile::encodeName(target).constData()) != 0) {
        const QString reason = QString::fromLocal8Bit(std::strerror(errno));
        QFile::remove(infoPath);
        return QStringLiteral("Could not move %1 to the trash: %2").arg(QFileInfo(source).fileName(), reason);
    }
    return {};
}

QString restore(const QString &filesPath, QString *restoredTo)
{
    const Entry entry = entryFor(filesPath);
    if (entry.infoPath.isEmpty() || entry.originalPath.isEmpty())
        return QStringLiteral("%1 has no record of where it came from.").arg(QFileInfo(filesPath).fileName());
    const QFileInfo original(entry.originalPath);
    const QString dir = original.path();
    // The nearest folder that still exists must be on the trash's drive (a
    // drive that is not connected would otherwise get recreated on the system).
    QString existing = dir;
    while (!FsUtil::isRealDir(existing) && existing.size() > 1)
        existing = QFileInfo(existing).path();
    if (!FsUtil::sameDevice(QFileInfo(filesPath).path(), existing))
        return QStringLiteral("%1 was on a drive that is not connected.").arg(original.fileName());
    if (!QDir().mkpath(dir))
        return QStringLiteral("Could not recreate %1.").arg(dir);
    const QString target = dir + QLatin1Char('/') + FsUtil::uniqueName(dir, original.fileName());
    if (::rename(QFile::encodeName(filesPath).constData(), QFile::encodeName(target).constData()) != 0)
        return QStringLiteral("Could not restore %1: %2").arg(original.fileName(), QString::fromLocal8Bit(std::strerror(errno)));
    QFile::remove(entry.infoPath);
    if (restoredTo)
        *restoredTo = target;
    return {};
}

} // namespace Trash
