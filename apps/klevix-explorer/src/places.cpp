// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "places.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QProcess>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QStorageInfo>

#include <fcntl.h>
#include <unistd.h>

namespace {

struct Folder {
    const char *key;
    const char *label;
    const char *icon;
    QStandardPaths::StandardLocation location;
};

const Folder userFolders[] = {
    {"desktop", "Desktop", "user-desktop", QStandardPaths::DesktopLocation},
    {"documents", "Documents", "folder-documents", QStandardPaths::DocumentsLocation},
    {"downloads", "Downloads", "folder-download", QStandardPaths::DownloadLocation},
    {"pictures", "Pictures", "folder-pictures", QStandardPaths::PicturesLocation},
    {"music", "Music", "folder-music", QStandardPaths::MusicLocation},
    {"videos", "Videos", "folder-videos", QStandardPaths::MoviesLocation},
};

QString icon(const QString &name, const QString &fallback)
{
    return QIcon::hasThemeIcon(name) ? name : fallback;
}

bool isRemovableMount(const QString &root)
{
    return root.startsWith(QLatin1String("/media/")) || root.startsWith(QLatin1String("/run/media/"));
}

} // namespace

Places::Places(QObject *parent)
    : QObject(parent)
{
    refreshDrives();
    // The kernel flags /proc/self/mounts (POLLPRI) whenever the mount table
    // changes: no polling.
    m_mountsFd = ::open("/proc/self/mounts", O_RDONLY | O_CLOEXEC);
    if (m_mountsFd >= 0) {
        m_notifier = new QSocketNotifier(m_mountsFd, QSocketNotifier::Exception, this);
        connect(m_notifier, &QSocketNotifier::activated, this, [this]() {
            // Reading the table clears the flag.
            char buffer[4096];
            ::lseek(m_mountsFd, 0, SEEK_SET);
            while (::read(m_mountsFd, buffer, sizeof buffer) > 0) {
            }
            refreshDrives();
        });
    }
}

Places::~Places()
{
    delete m_notifier;
    if (m_mountsFd >= 0)
        ::close(m_mountsFd);
}

QString Places::homePath()
{
    return QDir::homePath();
}

const QHash<QString, QString> &Places::specialFolderIcons()
{
    static const QHash<QString, QString> icons = [] {
        QHash<QString, QString> map;
        const QString home = homePath();
        for (const Folder &f : userFolders) {
            const QString path = QStandardPaths::writableLocation(f.location);
            if (!path.isEmpty() && path != home)
                map.insert(path, QString::fromLatin1(f.icon));
        }
        map.insert(home, QStringLiteral("user-home"));
        return map;
    }();
    return icons;
}

QVariantList Places::folders() const
{
    QVariantList list;
    const QString home = homePath();
    list.append(QVariantMap{{QStringLiteral("key"), QStringLiteral("home")},
                            {QStringLiteral("label"), QStringLiteral("Home")},
                            {QStringLiteral("icon"), QStringLiteral("go-home-symbolic")},
                            {QStringLiteral("path"), home}});
    for (const Folder &f : userFolders) {
        const QString path = QStandardPaths::writableLocation(f.location);
        if (path.isEmpty() || path == home || !QFileInfo(path).isDir())
            continue;
        list.append(QVariantMap{{QStringLiteral("key"), QString::fromLatin1(f.key)},
                                {QStringLiteral("label"), QString::fromLatin1(f.label)},
                                {QStringLiteral("icon"), QString::fromLatin1(f.icon) + QStringLiteral("-symbolic")},
                                {QStringLiteral("path"), path}});
    }
    return list;
}

void Places::refreshDrives()
{
    QVariantList drives;
    for (const QStorageInfo &volume : QStorageInfo::mountedVolumes()) {
        if (!volume.isValid() || !volume.isReady())
            continue;
        const QString root = volume.rootPath();
        const bool system = root == QLatin1String("/");
        const bool removable = isRemovableMount(root);
        if (!system && !removable && !root.startsWith(QLatin1String("/mnt/")))
            continue;
        QString name = system ? QStringLiteral("System") : volume.displayName();
        if (name.isEmpty() || name == root)
            name = QFileInfo(root).fileName();
        drives.append(QVariantMap{
            {QStringLiteral("name"), name},
            {QStringLiteral("path"), root},
            {QStringLiteral("device"), QString::fromLocal8Bit(volume.device())},
            {QStringLiteral("icon"), removable ? icon(QStringLiteral("drive-removable-media-symbolic"), QStringLiteral("media-eject-symbolic"))
                                               : icon(QStringLiteral("drive-harddisk-symbolic"), QStringLiteral("folder-symbolic"))},
            {QStringLiteral("removable"), removable},
            {QStringLiteral("total"), double(volume.bytesTotal())},
            {QStringLiteral("free"), double(volume.bytesAvailable())},
        });
    }
    if (drives != m_drives) {
        m_drives = drives;
        Q_EMIT drivesChanged();
    }
}

QString Places::displayName(const QString &path) const
{
    if (path.startsWith(QLatin1String("trash:")))
        return QStringLiteral("Trash");
    if (path == homePath())
        return QStringLiteral("Home");
    for (const QVariant &v : folders()) {
        const QVariantMap f = v.toMap();
        if (f.value(QStringLiteral("path")).toString() == path)
            return f.value(QStringLiteral("label")).toString();
    }
    for (const QVariant &v : m_drives) {
        const QVariantMap d = v.toMap();
        if (d.value(QStringLiteral("path")).toString() == path)
            return d.value(QStringLiteral("name")).toString();
    }
    const QString name = QFileInfo(path).fileName();
    return name.isEmpty() ? path : name;
}

QString Places::iconFor(const QString &path) const
{
    if (path.startsWith(QLatin1String("trash:")))
        return QStringLiteral("user-trash-symbolic");
    if (path == homePath())
        return QStringLiteral("go-home-symbolic");
    for (const QVariant &v : folders()) {
        const QVariantMap f = v.toMap();
        if (f.value(QStringLiteral("path")).toString() == path)
            return f.value(QStringLiteral("icon")).toString();
    }
    return QStringLiteral("folder-symbolic");
}

QVariantList Places::crumbs(const QString &path) const
{
    auto crumb = [](const QString &label, const QString &p) {
        return QVariantMap{{QStringLiteral("label"), label}, {QStringLiteral("path"), p}};
    };
    if (path.startsWith(QLatin1String("trash:")))
        return {crumb(QStringLiteral("Trash"), QStringLiteral("trash:/"))};

    // Start at Home, else at the drive holding the path, else at the system root.
    QString base = QStringLiteral("/");
    QString baseLabel = QStringLiteral("System");
    const QString home = homePath();
    if (path == home || path.startsWith(home + QLatin1Char('/'))) {
        base = home;
        baseLabel = QStringLiteral("Home");
    } else {
        for (const QVariant &v : m_drives) {
            const QVariantMap d = v.toMap();
            const QString root = d.value(QStringLiteral("path")).toString();
            if (root != QLatin1String("/") && (path == root || path.startsWith(root + QLatin1Char('/'))) && root.size() > base.size()) {
                base = root;
                baseLabel = d.value(QStringLiteral("name")).toString();
            }
        }
    }
    QVariantList list{crumb(baseLabel, base)};
    const QString rest = path.mid(base.size());
    QString current = base == QLatin1String("/") ? QString() : base;
    for (const QString &part : rest.split(QLatin1Char('/'), Qt::SkipEmptyParts)) {
        current += QLatin1Char('/') + part;
        list.append(crumb(part, current));
    }
    return list;
}

QVariantMap Places::space(const QString &path) const
{
    if (path.startsWith(QLatin1String("trash:")))
        return space(homePath());
    const QStorageInfo volume(path);
    if (!volume.isValid())
        return {};
    return {{QStringLiteral("free"), double(volume.bytesAvailable())},
            {QStringLiteral("total"), double(volume.bytesTotal())},
            {QStringLiteral("name"), displayName(volume.rootPath())}};
}

void Places::eject(const QString &mountPath)
{
    QString device;
    QString name;
    for (const QVariant &v : m_drives) {
        const QVariantMap d = v.toMap();
        if (d.value(QStringLiteral("path")).toString() == mountPath) {
            device = d.value(QStringLiteral("device")).toString();
            name = d.value(QStringLiteral("name")).toString();
        }
    }
    if (device.isEmpty() || !device.startsWith(QLatin1String("/dev/"))) {
        Q_EMIT ejectFinished(false, QStringLiteral("This drive cannot be ejected."));
        return;
    }
    if (QStandardPaths::findExecutable(QStringLiteral("udisksctl")).isEmpty()) {
        Q_EMIT ejectFinished(false, QStringLiteral("Ejecting needs udisks2."));
        return;
    }
    auto *unmount = new QProcess(this);
    connect(unmount, &QProcess::finished, this, [this, unmount, device, name](int code, QProcess::ExitStatus status) {
        unmount->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            const QString reason = QString::fromLocal8Bit(unmount->readAllStandardError()).contains(QLatin1String("busy"))
                ? QStringLiteral("%1 is still in use. Close the files on it and try again.").arg(name)
                : QStringLiteral("%1 could not be ejected.").arg(name);
            Q_EMIT ejectFinished(false, reason);
            return;
        }
        // Power the stick off too where the drive allows it; unmounted is
        // already safe to remove.
        auto *off = new QProcess(this);
        connect(off, &QProcess::finished, off, &QObject::deleteLater);
        off->start(QStringLiteral("udisksctl"), {QStringLiteral("power-off"), QStringLiteral("-b"), device});
        Q_EMIT ejectFinished(true, QStringLiteral("%1 can be removed safely.").arg(name));
    });
    unmount->start(QStringLiteral("udisksctl"), {QStringLiteral("unmount"), QStringLiteral("-b"), device});
}
