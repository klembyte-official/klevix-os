// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "fsutil.h"

#include <QDir>
#include <QFile>
#include <QRegularExpression>

#include <cerrno>
#include <cstring>
#include <sys/stat.h>
#include <unistd.h>

namespace FsUtil {

namespace {

bool lstatPath(const QString &path, struct stat *st)
{
    return ::lstat(QFile::encodeName(path).constData(), st) == 0;
}

QStringList children(const QString &dir)
{
    return QDir(dir).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
}

} // namespace

bool exists(const QString &path)
{
    struct stat st;
    return lstatPath(path, &st);
}

bool isRealDir(const QString &path)
{
    struct stat st;
    return lstatPath(path, &st) && S_ISDIR(st.st_mode);
}

bool isSymlink(const QString &path)
{
    struct stat st;
    return lstatPath(path, &st) && S_ISLNK(st.st_mode);
}

bool sameDevice(const QString &a, const QString &b)
{
    struct stat sa, sb;
    if (::stat(QFile::encodeName(a).constData(), &sa) != 0 || ::stat(QFile::encodeName(b).constData(), &sb) != 0)
        return false;
    return sa.st_dev == sb.st_dev;
}

void splitName(const QString &name, QString *stem, QString *extension)
{
    int dot = name.lastIndexOf(QLatin1Char('.'));
    if (dot > 0) {
        const int inner = name.lastIndexOf(QLatin1Char('.'), dot - 1);
        if (inner > 0 && name.mid(inner, 5).compare(QLatin1String(".tar."), Qt::CaseInsensitive) == 0)
            dot = inner;
    }
    if (dot <= 0 || dot == name.size() - 1) {
        *stem = name;
        extension->clear();
    } else {
        *stem = name.left(dot);
        *extension = name.mid(dot);
    }
}

QString uniqueName(const QString &dir, const QString &name)
{
    if (!exists(dir + QLatin1Char('/') + name))
        return name;
    QString stem, extension;
    splitName(name, &stem, &extension);
    // "photo (2)" counts on from 2 instead of becoming "photo (2) (2)".
    static const QRegularExpression numbered(QStringLiteral("^(.*) \\((\\d+)\\)$"));
    int n = 2;
    const QRegularExpressionMatch match = numbered.match(stem);
    if (match.hasMatch()) {
        stem = match.captured(1);
        n = match.captured(2).toInt() + 1;
    }
    for (;; ++n) {
        const QString candidate = QStringLiteral("%1 (%2)%3").arg(stem).arg(n).arg(extension);
        if (!exists(dir + QLatin1Char('/') + candidate))
            return candidate;
    }
}

void addTreeSize(const QString &path, TreeSize *size, const std::atomic<bool> *cancel)
{
    if (cancel && cancel->load())
        return;
    struct stat st;
    if (!lstatPath(path, &st))
        return;
    if (S_ISDIR(st.st_mode)) {
        ++size->folders;
        for (const QString &name : children(path))
            addTreeSize(path + QLatin1Char('/') + name, size, cancel);
    } else {
        ++size->files;
        if (S_ISREG(st.st_mode))
            size->bytes += st.st_size;
    }
}

bool removeTree(const QString &path, QString *error, const std::atomic<bool> *cancel, std::atomic<qint64> *removed)
{
    if (cancel && cancel->load())
        return false;
    struct stat st;
    if (!lstatPath(path, &st))
        return true; // already gone
    const QByteArray native = QFile::encodeName(path);
    if (S_ISDIR(st.st_mode)) {
        bool ok = true;
        for (const QString &name : children(path))
            ok = removeTree(path + QLatin1Char('/') + name, error, cancel, removed) && ok;
        if (!ok)
            return false;
        if (::rmdir(native.constData()) != 0) {
            if (error)
                *error = QStringLiteral("Could not delete %1: %2").arg(path, QString::fromLocal8Bit(std::strerror(errno)));
            return false;
        }
    } else if (::unlink(native.constData()) != 0) {
        if (error)
            *error = QStringLiteral("Could not delete %1: %2").arg(path, QString::fromLocal8Bit(std::strerror(errno)));
        return false;
    }
    if (removed)
        ++*removed;
    return true;
}

} // namespace FsUtil
