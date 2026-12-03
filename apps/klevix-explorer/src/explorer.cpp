// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "explorer.h"
#include "fsutil.h"

#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QImageReader>
#include <QLocale>
#include <QMimeDatabase>
#include <QPointer>
#include <QSet>
#include <QProcess>
#include <QStandardPaths>
#include <QThreadPool>

#include <functional>
#include <sys/stat.h>

namespace {

struct DesktopEntry {
    QString id;
    QString file;
    QString name;
    QString icon;
    QString exec;
    QStringList mimeTypes;
};

// The [Desktop Entry] group of a .desktop file; null id when it is no
// visible application.
DesktopEntry readDesktopFile(const QString &file, const QString &id)
{
    DesktopEntry entry;
    QFile f(file);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return entry;
    bool inGroup = false;
    bool application = false;
    bool hidden = false;
    QString tryExec;
    while (!f.atEnd()) {
        const QString line = QString::fromUtf8(f.readLine()).trimmed();
        if (line.startsWith(QLatin1Char('['))) {
            if (inGroup)
                break;
            inGroup = line == QLatin1String("[Desktop Entry]");
            continue;
        }
        if (!inGroup || line.startsWith(QLatin1Char('#')))
            continue;
        const int eq = line.indexOf(QLatin1Char('='));
        if (eq <= 0)
            continue;
        const QString key = line.left(eq).trimmed();
        const QString value = line.mid(eq + 1).trimmed();
        if (key == QLatin1String("Type"))
            application = value == QLatin1String("Application");
        else if (key == QLatin1String("Name"))
            entry.name = value;
        else if (key == QLatin1String("Icon"))
            entry.icon = value;
        else if (key == QLatin1String("Exec"))
            entry.exec = value;
        else if (key == QLatin1String("TryExec"))
            tryExec = value;
        else if (key == QLatin1String("MimeType"))
            entry.mimeTypes = value.split(QLatin1Char(';'), Qt::SkipEmptyParts);
        else if (key == QLatin1String("Hidden"))
            hidden = value == QLatin1String("true");
    }
    if (!application || hidden || entry.exec.isEmpty() || entry.name.isEmpty())
        return entry;
    if (!tryExec.isEmpty() && QStandardPaths::findExecutable(tryExec).isEmpty() && !QFileInfo(tryExec).isExecutable())
        return entry;
    entry.id = id;
    entry.file = file;
    return entry;
}

QList<DesktopEntry> allApplications()
{
    QList<DesktopEntry> apps;
    QSet<QString> seen;
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        QDirIterator it(dir, {QStringLiteral("*.desktop")}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString file = it.next();
            QString id = file.mid(dir.size() + 1);
            id.replace(QLatin1Char('/'), QLatin1Char('-'));
            if (seen.contains(id))
                continue; // the user's own copy (earlier dir) wins
            seen.insert(id);
            const DesktopEntry entry = readDesktopFile(file, id);
            if (!entry.id.isEmpty())
                apps.append(entry);
        }
    }
    return apps;
}

// The default app for a MIME type from the mimeapps.list files.
QString defaultApp(const QString &mime)
{
    QStringList files;
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::GenericConfigLocation)) {
        files << dir + QStringLiteral("/kde-mimeapps.list") << dir + QStringLiteral("/mimeapps.list");
    }
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation))
        files << dir + QStringLiteral("/kde-mimeapps.list") << dir + QStringLiteral("/mimeapps.list");
    for (const QString &file : std::as_const(files)) {
        QFile f(file);
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            continue;
        bool inGroup = false;
        while (!f.atEnd()) {
            const QString line = QString::fromUtf8(f.readLine()).trimmed();
            if (line.startsWith(QLatin1Char('['))) {
                inGroup = line == QLatin1String("[Default Applications]");
                continue;
            }
            if (inGroup && line.startsWith(mime + QLatin1Char('='))) {
                const QStringList ids = line.mid(mime.size() + 1).split(QLatin1Char(';'), Qt::SkipEmptyParts);
                if (!ids.isEmpty())
                    return ids.constFirst().trimmed();
            }
        }
    }
    return {};
}

// Expand the Exec field codes (Desktop Entry spec): one command per file
// for %f/%u, all files at once for %F/%U, files appended when there is none.
QList<QStringList> commandsFor(const DesktopEntry &app, const QStringList &paths)
{
    const QStringList tokens = QProcess::splitCommand(app.exec);
    bool single = false;
    bool multi = false;
    for (const QString &t : tokens) {
        single = single || t.contains(QLatin1String("%f")) || t.contains(QLatin1String("%u"));
        multi = multi || t.contains(QLatin1String("%F")) || t.contains(QLatin1String("%U"));
    }
    QList<QStringList> groups;
    if (single && !multi)
        for (const QString &p : paths)
            groups.append({p});
    else
        groups.append(paths);

    QList<QStringList> commands;
    for (const QStringList &files : std::as_const(groups)) {
        QStringList command;
        for (const QString &t : tokens) {
            if (t == QLatin1String("%F")) {
                command << files;
            } else if (t == QLatin1String("%U")) {
                for (const QString &f : files)
                    command << QUrl::fromLocalFile(f).toString();
            } else if (t == QLatin1String("%i")) {
                if (!app.icon.isEmpty())
                    command << QStringLiteral("--icon") << app.icon;
            } else {
                QString arg = t;
                arg.replace(QLatin1String("%f"), files.value(0));
                arg.replace(QLatin1String("%u"), files.isEmpty() ? QString() : QUrl::fromLocalFile(files.constFirst()).toString());
                arg.replace(QLatin1String("%c"), app.name);
                arg.replace(QLatin1String("%k"), app.file);
                for (const char *code : {"%d", "%D", "%n", "%N", "%v", "%m"})
                    arg.remove(QLatin1String(code));
                arg.replace(QLatin1String("%%"), QLatin1String("%"));
                if (!arg.isEmpty())
                    command << arg;
            }
        }
        if (!single && !multi)
            command << files;
        if (!command.isEmpty())
            commands.append(command);
    }
    return commands;
}

QString permissionText(QFile::Permissions p, QFile::Permission read, QFile::Permission write, QFile::Permission exec)
{
    QStringList parts;
    if (p & read)
        parts << QStringLiteral("read");
    if (p & write)
        parts << QStringLiteral("write");
    if (p & exec)
        parts << QStringLiteral("run");
    return parts.isEmpty() ? QStringLiteral("no access") : parts.join(QStringLiteral(", "));
}

} // namespace

Explorer::Explorer(QObject *parent)
    : QObject(parent)
{
}

Explorer::~Explorer()
{
    cancelSize();
}

bool Explorer::open(const QString &path) const
{
    return QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

QVariantList Explorer::appsFor(const QString &path) const
{
    QMimeDatabase db;
    const QMimeType mime = db.mimeTypeForFile(path);
    QStringList wanted{mime.name()};
    wanted << mime.allAncestors() << mime.aliases();
    const QString preferred = defaultApp(mime.name());

    QVariantList list;
    for (const DesktopEntry &app : allApplications()) {
        bool match = false;
        for (const QString &m : app.mimeTypes)
            match = match || wanted.contains(m);
        if (!match)
            continue;
        const QVariantMap item{{QStringLiteral("id"), app.id},
                               {QStringLiteral("name"), app.name},
                               {QStringLiteral("icon"), app.icon},
                               {QStringLiteral("isDefault"), app.id == preferred}};
        if (app.id == preferred)
            list.prepend(item);
        else
            list.append(item);
    }
    return list;
}

bool Explorer::openWith(const QString &desktopId, const QStringList &paths) const
{
    for (const DesktopEntry &app : allApplications()) {
        if (app.id != desktopId)
            continue;
        bool ok = true;
        for (const QStringList &command : commandsFor(app, paths))
            ok = QProcess::startDetached(command.constFirst(), command.mid(1), QFileInfo(paths.value(0)).path()) && ok;
        return ok;
    }
    return false;
}

bool Explorer::openTerminal(const QString &dir) const
{
    if (!QStandardPaths::findExecutable(QStringLiteral("wezterm")).isEmpty())
        return QProcess::startDetached(QStringLiteral("wezterm"), {QStringLiteral("start"), QStringLiteral("--cwd"), dir}, dir);
    if (!QStandardPaths::findExecutable(QStringLiteral("konsole")).isEmpty())
        return QProcess::startDetached(QStringLiteral("konsole"), {QStringLiteral("--workdir"), dir}, dir);
    return QProcess::startDetached(QStringLiteral("x-terminal-emulator"), {}, dir);
}

QVariantMap Explorer::properties(const QString &path) const
{
    const QFileInfo info(path);
    QMimeDatabase db;
    const QMimeType mime = info.isDir() ? db.mimeTypeForName(QStringLiteral("inode/directory")) : db.mimeTypeForFile(info);
    const QLocale locale;
    auto date = [&locale](const QDateTime &t) { return t.isValid() ? locale.toString(t, QLocale::LongFormat) : QString(); };
    const QFile::Permissions p = info.permissions();
    QString type = info.isDir() ? QStringLiteral("Folder") : mime.comment();
    if (!type.isEmpty())
        type[0] = type[0].toUpper();
    return {
        {QStringLiteral("name"), info.fileName()},
        {QStringLiteral("path"), info.absoluteFilePath()},
        {QStringLiteral("location"), info.absolutePath()},
        {QStringLiteral("type"), type},
        {QStringLiteral("mimeType"), mime.name()},
        {QStringLiteral("isDir"), info.isDir()},
        {QStringLiteral("isSymlink"), info.isSymLink()},
        {QStringLiteral("target"), info.isSymLink() ? info.symLinkTarget() : QString()},
        {QStringLiteral("size"), double(info.isDir() ? 0 : info.size())},
        {QStringLiteral("modified"), date(info.lastModified())},
        {QStringLiteral("accessed"), date(info.lastRead())},
        {QStringLiteral("created"), date(info.birthTime())},
        {QStringLiteral("owner"), info.owner()},
        {QStringLiteral("group"), info.group()},
        {QStringLiteral("ownerAccess"), permissionText(p, QFile::ReadOwner, QFile::WriteOwner, QFile::ExeOwner)},
        {QStringLiteral("groupAccess"), permissionText(p, QFile::ReadGroup, QFile::WriteGroup, QFile::ExeGroup)},
        {QStringLiteral("otherAccess"), permissionText(p, QFile::ReadOther, QFile::WriteOther, QFile::ExeOther)},
    };
}

int Explorer::computeSize(const QStringList &paths)
{
    cancelSize();
    const int token = ++m_sizeToken;
    auto cancel = std::make_shared<std::atomic<bool>>(false);
    m_sizeCancel = cancel;
    QPointer<Explorer> self(this);
    QThreadPool::globalInstance()->start([self, token, paths, cancel]() {
        FsUtil::TreeSize size;
        QElapsedTimer sinceReport;
        sinceReport.start();
        auto report = [&](bool done) {
            const FsUtil::TreeSize copy = size;
            QMetaObject::invokeMethod(QCoreApplication::instance(), [self, token, copy, done]() {
                if (self)
                    Q_EMIT self->sizeReady(token, double(copy.bytes), double(copy.files), double(copy.folders), done);
            }, Qt::QueuedConnection);
            sinceReport.restart();
        };
        // Walk without following links; report every 250 ms.
        std::function<void(const QString &)> walk = [&](const QString &path) {
            if (cancel->load())
                return;
            struct stat st;
            if (::lstat(QFile::encodeName(path).constData(), &st) != 0)
                return;
            if (S_ISDIR(st.st_mode)) {
                ++size.folders;
                const QStringList names = QDir(path).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
                for (const QString &name : names)
                    walk(path + QLatin1Char('/') + name);
            } else {
                ++size.files;
                if (S_ISREG(st.st_mode))
                    size.bytes += st.st_size;
            }
            if (sinceReport.elapsed() > 250)
                report(false);
        };
        for (const QString &path : paths)
            walk(path);
        if (!cancel->load())
            report(true);
    });
    return token;
}

void Explorer::cancelSize()
{
    if (m_sizeCancel)
        m_sizeCancel->store(true);
    m_sizeCancel.reset();
}

QString Explorer::previewKind(const QString &path) const
{
    const QFileInfo info(path);
    if (!info.isFile())
        return {};
    QMimeDatabase db;
    const QMimeType mime = db.mimeTypeForFile(info);
    if (mime.name().startsWith(QLatin1String("image/")) && info.size() < 64 * 1024 * 1024)
        return QStringLiteral("image");
    if (mime.inherits(QStringLiteral("text/plain")))
        return QStringLiteral("text");
    return {};
}

QSize Explorer::imageSize(const QString &path) const
{
    QImageReader reader(path);
    reader.setAutoTransform(true);
    QSize size = reader.size();
    // Rotated photos (EXIF) show turned.
    if (size.isValid() && (reader.transformation() & QImageIOHandler::TransformationRotate90))
        size.transpose();
    return size.isValid() ? size : QSize(0, 0);
}

QString Explorer::readText(const QString &path) const
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    QString text = QString::fromUtf8(file.read(256 * 1024));
    if (!file.atEnd())
        text += QStringLiteral("\n…");
    return text;
}

QString Explorer::resolveFolder(const QString &input, const QString &base) const
{
    QString text = input.trimmed();
    if (text.isEmpty())
        return {};
    if (text.startsWith(QLatin1String("trash:")))
        return QStringLiteral("trash:/");
    if (text.startsWith(QLatin1String("file:")))
        text = QUrl(text).toLocalFile();
    if (text == QLatin1String("~") || text.startsWith(QLatin1String("~/")))
        text = QDir::homePath() + text.mid(1);
    if (!text.startsWith(QLatin1Char('/')) && !base.startsWith(QLatin1String("trash:")))
        text = base + QLatin1Char('/') + text;
    text = QDir::cleanPath(text);
    return QFileInfo(text).isDir() ? text : QString();
}

QString Explorer::parentPath(const QString &path) const
{
    if (path.startsWith(QLatin1String("trash:")) || path == QLatin1String("/"))
        return {};
    return QFileInfo(path).path();
}

QString Explorer::fileName(const QString &path) const
{
    return QFileInfo(path).fileName();
}

bool Explorer::isDir(const QString &path) const
{
    return QFileInfo(path).isDir();
}

bool Explorer::exists(const QString &path) const
{
    return FsUtil::exists(path);
}

QUrl Explorer::fileUrl(const QString &path) const
{
    return QUrl::fromLocalFile(path);
}

QString Explorer::uriList(const QStringList &paths) const
{
    QStringList lines;
    for (const QString &path : paths)
        lines << QString::fromLatin1(QUrl::fromLocalFile(path).toEncoded());
    return lines.join(QStringLiteral("\r\n")) + QStringLiteral("\r\n");
}

QStringList Explorer::localPaths(const QVariantList &urls) const
{
    QStringList paths;
    for (const QVariant &v : urls) {
        const QUrl url = v.toUrl().isValid() ? v.toUrl() : QUrl(v.toString());
        if (url.isLocalFile())
            paths << QDir::cleanPath(url.toLocalFile());
    }
    return paths;
}

QString Explorer::formatBytes(double bytes) const
{
    return QLocale().formattedDataSize(qint64(bytes), 1, QLocale::DataSizeTraditionalFormat);
}
