// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "foldermodel.h"
#include "fsutil.h"
#include "places.h"
#include "trash.h"

#include <QCollator>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QIcon>
#include <QImageReader>
#include <QLocale>
#include <QMimeDatabase>
#include <QPointer>
#include <QThreadPool>

#include <algorithm>

namespace {

constexpr qint64 ThumbnailLimit = 20 * 1024 * 1024;
constexpr int SearchLimit = 5000;

using Entry = FolderModel::Entry;

const QSet<QString> &thumbnailTypes()
{
    // Filled on the first call, from the GUI thread (the constructor).
    static const QSet<QString> types = [] {
        QSet<QString> set;
        for (const QByteArray &type : QImageReader::supportedMimeTypes())
            set.insert(QString::fromLatin1(type));
        return set;
    }();
    return types;
}

Entry makeEntry(const QFileInfo &info, const QMimeDatabase &db)
{
    Entry e;
    e.name = info.fileName();
    e.path = info.absoluteFilePath();
    e.symlink = info.isSymLink();
    e.isDir = info.isDir();
    e.hidden = e.name.startsWith(QLatin1Char('.'));
    e.modified = info.lastModified();
    e.size = e.isDir ? 0 : info.size();
    if (e.isDir) {
        e.mimeType = QStringLiteral("inode/directory");
        e.typeName = QStringLiteral("Folder");
        e.iconName = QStringLiteral("folder");
        e.genericIcon = QStringLiteral("folder");
        return e;
    }
    const QMimeType mime = db.mimeTypeForFile(info, QMimeDatabase::MatchExtension);
    e.mimeType = mime.name();
    e.typeName = mime.comment();
    if (mime.isDefault() || e.typeName.isEmpty())
        e.typeName = info.suffix().isEmpty() ? QStringLiteral("File") : info.suffix().toUpper() + QStringLiteral(" file");
    else if (!e.typeName.isEmpty())
        e.typeName[0] = e.typeName[0].toUpper();
    e.iconName = mime.iconName();
    e.genericIcon = mime.genericIconName();
    e.thumbnail = e.size > 0 && e.size < ThumbnailLimit && thumbnailTypes().contains(e.mimeType);
    return e;
}

QString formatSize(qint64 bytes)
{
    return QLocale().formattedDataSize(bytes, 1, QLocale::DataSizeTraditionalFormat);
}

QString formatDate(const QDateTime &time)
{
    if (!time.isValid())
        return {};
    const QDate today = QDate::currentDate();
    const QString clock = QLocale().toString(time.time(), QLocale::ShortFormat);
    if (time.date() == today)
        return QStringLiteral("Today, ") + clock;
    if (time.date() == today.addDays(-1))
        return QStringLiteral("Yesterday, ") + clock;
    return QLocale().toString(time.date(), QLocale::ShortFormat) + QStringLiteral(", ") + clock;
}

QCollator &collator()
{
    static QCollator c = [] {
        QCollator col;
        col.setNumericMode(true);
        col.setCaseSensitivity(Qt::CaseInsensitive);
        return col;
    }();
    return c;
}

} // namespace

FolderModel::FolderModel(QObject *parent)
    : QAbstractListModel(parent)
{
    thumbnailTypes();
    m_reloadTimer.setSingleShot(true);
    m_reloadTimer.setInterval(250);
    connect(&m_reloadTimer, &QTimer::timeout, this, [this]() {
        if (!isTrash() && !QFileInfo(m_path).isDir()) {
            Q_EMIT folderRemoved();
            return;
        }
        if (!m_searchMode)
            load(true);
    });
}

FolderModel::~FolderModel()
{
    if (m_searchCancel)
        m_searchCancel->store(true);
}

int FolderModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant FolderModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size())
        return {};
    const Entry &e = m_rows.at(index.row());
    switch (role) {
    case Qt::DisplayRole:
    case NameRole: return e.name;
    case PathRole: return e.path;
    case IsDirRole: return e.isDir;
    case SizeRole: return double(e.size);
    case SizeTextRole: return e.isDir ? QString() : formatSize(e.size);
    case ModifiedRole: return e.modified;
    case ModifiedTextRole: return formatDate(e.modified);
    case MimeTypeRole: return e.mimeType;
    case TypeNameRole: return e.typeName;
    case IconNameRole: return e.iconName;
    case IsHiddenRole: return e.hidden;
    case IsSymlinkRole: return e.symlink;
    case ThumbnailRole: return e.thumbnail;
    case SelectedRole: return m_selection.contains(e.path);
    case FolderRole: return e.folder;
    case OriginalPathRole: return e.originalPath;
    case DeletedTextRole: return formatDate(e.deletedAt);
    }
    return {};
}

QHash<int, QByteArray> FolderModel::roleNames() const
{
    return {
        {NameRole, "name"},
        {PathRole, "path"},
        {IsDirRole, "isDir"},
        {SizeRole, "size"},
        {SizeTextRole, "sizeText"},
        {ModifiedRole, "modified"},
        {ModifiedTextRole, "modifiedText"},
        {MimeTypeRole, "mimeType"},
        {TypeNameRole, "typeName"},
        {IconNameRole, "iconName"},
        {IsHiddenRole, "isHidden"},
        {IsSymlinkRole, "isSymlink"},
        {ThumbnailRole, "thumbnail"},
        {SelectedRole, "selected"},
        {FolderRole, "folder"},
        {OriginalPathRole, "originalPath"},
        {DeletedTextRole, "deletedText"},
    };
}

void FolderModel::setPath(const QString &path)
{
    QString clean = path;
    if (clean.startsWith(QLatin1String("trash:")))
        clean = QStringLiteral("trash:/");
    else if (!clean.isEmpty())
        clean = QDir::cleanPath(clean);
    if (clean == m_path)
        return;
    cancelSearch();
    m_path = clean;
    m_filter.clear();
    m_searchMode = false;
    m_searchText.clear();
    m_selection.clear();
    m_anchor.clear();
    Q_EMIT pathChanged();
    Q_EMIT filterChanged();
    Q_EMIT searchChanged();
    Q_EMIT selectionChanged();
    updateWatcher();
    load(false);
}

void FolderModel::setShowHidden(bool show)
{
    if (show == m_showHidden)
        return;
    m_showHidden = show;
    Q_EMIT showHiddenChanged();
    if (m_searchMode)
        search(m_searchText);
    else
        rebuildRows();
}

void FolderModel::setSortKey(const QString &key)
{
    if (key == m_sortKey)
        return;
    m_sortKey = key;
    Q_EMIT sortChanged();
    rebuildRows();
}

void FolderModel::setSortDescending(bool descending)
{
    if (descending == m_sortDescending)
        return;
    m_sortDescending = descending;
    Q_EMIT sortChanged();
    rebuildRows();
}

void FolderModel::setFilter(const QString &filter)
{
    if (filter == m_filter)
        return;
    m_filter = filter;
    Q_EMIT filterChanged();
    if (!m_searchMode)
        rebuildRows();
}

void FolderModel::setActive(bool active)
{
    if (active == m_active)
        return;
    m_active = active;
    Q_EMIT activeChanged();
    updateWatcher();
    // Catch up with what changed while the tab was in the background.
    if (m_active && !m_path.isEmpty() && !m_searchMode)
        load(true);
}

void FolderModel::reload()
{
    if (m_searchMode)
        search(m_searchText);
    else
        load(true);
}

void FolderModel::updateWatcher()
{
    // Only the folder on screen is watched (one inotify watch per tab on
    // screen, nothing for background tabs).
    delete m_watcher;
    m_watcher = nullptr;
    if (!m_active || m_path.isEmpty())
        return;
    m_watcher = new QFileSystemWatcher(this);
    if (isTrash()) {
        for (const QString &dir : Trash::trashDirs())
            m_watcher->addPath(dir + QStringLiteral("/files"));
    } else {
        m_watcher->addPath(m_path);
    }
    connect(m_watcher, &QFileSystemWatcher::directoryChanged, this, [this]() { m_reloadTimer.start(); });
}

void FolderModel::setLoading(bool loading)
{
    if (loading != m_loading) {
        m_loading = loading;
        Q_EMIT loadingChanged();
    }
}

void FolderModel::setError(const QString &error)
{
    if (error != m_error) {
        m_error = error;
        Q_EMIT errorChanged();
    }
}

void FolderModel::load(bool keepRows)
{
    if (m_path.isEmpty())
        return;
    const quint64 generation = ++m_generation;
    setLoading(true);
    const QString path = m_path;
    const bool trash = isTrash();
    QPointer<FolderModel> self(this);
    QThreadPool::globalInstance()->start([self, generation, path, trash, keepRows]() {
        QList<Entry> entries;
        QString error;
        QMimeDatabase db;
        if (trash) {
            for (const Trash::Entry &t : Trash::list()) {
                Entry e = makeEntry(QFileInfo(t.filesPath), db);
                e.originalPath = t.originalPath;
                if (!t.originalPath.isEmpty()) {
                    e.name = QFileInfo(t.originalPath).fileName();
                    e.folder = QFileInfo(t.originalPath).path();
                }
                e.deletedAt = t.deletedAt;
                e.hidden = false;
                entries.append(e);
            }
        } else {
            const QFileInfo dirInfo(path);
            if (!dirInfo.exists())
                error = QStringLiteral("This folder does not exist.");
            else if (!dirInfo.isDir())
                error = QStringLiteral("This is not a folder.");
            else if (!dirInfo.isReadable() || !dirInfo.isExecutable())
                error = QStringLiteral("You do not have permission to open this folder.");
            else {
                const QFileInfoList list = QDir(path).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
                entries.reserve(list.size());
                for (const QFileInfo &info : list)
                    entries.append(makeEntry(info, db));
            }
        }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, generation, entries, error, keepRows]() {
            if (self)
                self->apply(generation, entries, error, keepRows);
        }, Qt::QueuedConnection);
    });
}

void FolderModel::apply(quint64 generation, QList<Entry> entries, const QString &error, bool keepRows)
{
    if (generation != m_generation || m_searchMode)
        return;
    setLoading(false);
    setError(error);
    resolveIcons(entries);
    m_all = entries;

    // Forget selected items that are gone.
    QSet<QString> present;
    for (const Entry &e : std::as_const(m_all))
        present.insert(e.path);
    const qsizetype before = m_selection.size();
    m_selection.intersect(present);
    for (auto it = m_pendingSelection.begin(); it != m_pendingSelection.end();) {
        if (present.contains(*it)) {
            m_selection.insert(*it);
            it = m_pendingSelection.erase(it);
        } else {
            ++it;
        }
    }

    if (keepRows) {
        QList<Entry> rows;
        for (const Entry &e : std::as_const(m_all))
            if (accepts(e))
                rows.append(e);
        sortRows(rows);
        updateRowsInPlace(rows);
    } else {
        rebuildRows();
    }
    if (m_selection.size() != before || !m_selection.isEmpty())
        emitSelection();
    if (!m_selection.isEmpty()) {
        for (int i = 0; i < m_rows.size(); ++i)
            if (m_selection.contains(m_rows.at(i).path)) {
                Q_EMIT itemsAppeared(i);
                break;
            }
    }
}

void FolderModel::resolveIcons(QList<Entry> &entries) const
{
    // Icon theme lookups happen here, in the GUI thread, once per icon name.
    static QHash<QString, QString> cache;
    const QHash<QString, QString> &special = Places::specialFolderIcons();
    for (Entry &e : entries) {
        if (e.isDir) {
            e.iconName = special.value(e.path, e.symlink ? QStringLiteral("folder-link") : QStringLiteral("folder"));
            if (!cache.contains(e.iconName))
                cache.insert(e.iconName, QIcon::hasThemeIcon(e.iconName) ? e.iconName : QStringLiteral("folder"));
            e.iconName = cache.value(e.iconName);
            continue;
        }
        const QString key = e.iconName + QLatin1Char('|') + e.genericIcon;
        auto it = cache.constFind(key);
        if (it == cache.constEnd()) {
            QString icon = e.iconName;
            if (!QIcon::hasThemeIcon(icon))
                icon = QIcon::hasThemeIcon(e.genericIcon) ? e.genericIcon : QStringLiteral("unknown");
            it = cache.insert(key, icon);
        }
        e.iconName = it.value();
    }
}

bool FolderModel::accepts(const Entry &e) const
{
    if (e.hidden && !m_showHidden)
        return false;
    return m_filter.isEmpty() || e.name.contains(m_filter, Qt::CaseInsensitive);
}

bool FolderModel::lessThan(const Entry &a, const Entry &b) const
{
    if (a.isDir != b.isDir)
        return a.isDir; // folders first, whatever the order
    int c = 0;
    if (m_sortKey == QLatin1String("modified"))
        c = a.modified < b.modified ? -1 : (b.modified < a.modified ? 1 : 0);
    else if (m_sortKey == QLatin1String("size") && !a.isDir)
        c = a.size < b.size ? -1 : (a.size > b.size ? 1 : 0);
    else if (m_sortKey == QLatin1String("type"))
        c = collator().compare(a.typeName, b.typeName);
    if (c == 0)
        c = collator().compare(a.name, b.name);
    if (c == 0)
        c = a.path.compare(b.path);
    return m_sortDescending ? c > 0 : c < 0;
}

void FolderModel::sortRows(QList<Entry> &rows) const
{
    std::stable_sort(rows.begin(), rows.end(), [this](const Entry &a, const Entry &b) { return lessThan(a, b); });
}

void FolderModel::rebuildRows()
{
    QList<Entry> rows;
    for (const Entry &e : std::as_const(m_all))
        if (accepts(e))
            rows.append(e);
    sortRows(rows);
    beginResetModel();
    m_rows = rows;
    endResetModel();
    Q_EMIT countChanged();
    emitSelection();
}

void FolderModel::updateRowsInPlace(QList<Entry> rows)
{
    // Remove what is gone, insert what is new and update the rest, so the
    // view keeps its position. A changed order (a file sorted by date was
    // modified) falls back to a reset.
    QHash<QString, int> wanted;
    for (int i = 0; i < rows.size(); ++i)
        wanted.insert(rows.at(i).path, i);
    for (int i = int(m_rows.size()) - 1; i >= 0; --i) {
        if (!wanted.contains(m_rows.at(i).path)) {
            beginRemoveRows({}, i, i);
            m_rows.removeAt(i);
            endRemoveRows();
        }
    }
    int last = -1;
    for (const Entry &e : std::as_const(m_rows)) {
        const int at = wanted.value(e.path);
        if (at < last) {
            beginResetModel();
            m_rows = rows;
            endResetModel();
            Q_EMIT countChanged();
            return;
        }
        last = at;
    }
    for (int i = 0; i < rows.size(); ++i) {
        if (i < m_rows.size() && m_rows.at(i).path == rows.at(i).path) {
            const Entry &old = m_rows.at(i);
            const Entry &now = rows.at(i);
            if (old.size != now.size || old.modified != now.modified || old.iconName != now.iconName
                || old.name != now.name || old.thumbnail != now.thumbnail) {
                m_rows[i] = now;
                Q_EMIT dataChanged(index(i), index(i));
            }
        } else {
            beginInsertRows({}, i, i);
            m_rows.insert(i, rows.at(i));
            endInsertRows();
        }
    }
    Q_EMIT countChanged();
}

void FolderModel::search(const QString &text)
{
    const QString needle = text.trimmed();
    if (needle.isEmpty() || isTrash()) {
        endSearch();
        return;
    }
    cancelSearch();
    const quint64 generation = ++m_generation;
    m_searchMode = true;
    m_searching = true;
    m_searchText = needle;
    setLoading(false);
    setError({});
    m_selection.clear();
    m_anchor.clear();
    beginResetModel();
    m_rows.clear();
    endResetModel();
    Q_EMIT countChanged();
    Q_EMIT searchChanged();
    emitSelection();

    auto cancel = std::make_shared<std::atomic<bool>>(false);
    m_searchCancel = cancel;
    const QString root = m_path;
    const bool hidden = m_showHidden;
    QPointer<FolderModel> self(this);
    QThreadPool::globalInstance()->start([self, generation, root, needle, hidden, cancel]() {
        QMimeDatabase db;
        QStringList stack{root};
        QList<Entry> batch;
        QElapsedTimer sinceSend;
        sinceSend.start();
        int found = 0;
        auto send = [&](bool done) {
            QMetaObject::invokeMethod(QCoreApplication::instance(), [self, generation, batch, done]() {
                if (self)
                    self->appendResults(generation, batch, done);
            }, Qt::QueuedConnection);
            batch.clear();
            sinceSend.restart();
        };
        while (!stack.isEmpty() && !cancel->load() && found < SearchLimit) {
            const QString dir = stack.takeLast();
            const QFileInfoList list = QDir(dir).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System,
                                                               QDir::Name);
            for (const QFileInfo &info : list) {
                const QString name = info.fileName();
                if (!hidden && name.startsWith(QLatin1Char('.')))
                    continue;
                // Never descend through links (no loops, no surprises).
                if (info.isDir() && !info.isSymLink())
                    stack.prepend(info.absoluteFilePath());
                if (name.contains(needle, Qt::CaseInsensitive)) {
                    Entry e = makeEntry(info, db);
                    e.folder = dir;
                    batch.append(e);
                    ++found;
                }
            }
            if (!batch.isEmpty() && (batch.size() >= 200 || sinceSend.elapsed() > 150))
                send(false);
        }
        send(true);
    });
}

void FolderModel::appendResults(quint64 generation, QList<Entry> entries, bool done)
{
    if (generation != m_generation || !m_searchMode)
        return;
    resolveIcons(entries);
    if (!entries.isEmpty()) {
        beginInsertRows({}, int(m_rows.size()), int(m_rows.size() + entries.size() - 1));
        m_rows.append(entries);
        endInsertRows();
        Q_EMIT countChanged();
    }
    if (done) {
        m_searching = false;
        Q_EMIT searchChanged();
    }
}

void FolderModel::cancelSearch()
{
    if (m_searchCancel)
        m_searchCancel->store(true);
    m_searchCancel.reset();
    if (m_searching) {
        m_searching = false;
        Q_EMIT searchChanged();
    }
}

void FolderModel::endSearch()
{
    cancelSearch();
    if (!m_searchMode)
        return;
    m_searchMode = false;
    m_searchText.clear();
    Q_EMIT searchChanged();
    m_selection.clear();
    load(false);
}

QString FolderModel::pathAt(int row) const
{
    return row >= 0 && row < m_rows.size() ? m_rows.at(row).path : QString();
}

QString FolderModel::nameAt(int row) const
{
    return row >= 0 && row < m_rows.size() ? m_rows.at(row).name : QString();
}

bool FolderModel::isDirAt(int row) const
{
    return row >= 0 && row < m_rows.size() && m_rows.at(row).isDir;
}

QString FolderModel::mimeTypeAt(int row) const
{
    return row >= 0 && row < m_rows.size() ? m_rows.at(row).mimeType : QString();
}

int FolderModel::indexOfPath(const QString &path) const
{
    for (int i = 0; i < m_rows.size(); ++i)
        if (m_rows.at(i).path == path)
            return i;
    return -1;
}

int FolderModel::indexOfName(const QString &name) const
{
    for (int i = 0; i < m_rows.size(); ++i)
        if (m_rows.at(i).name == name)
            return i;
    return -1;
}

void FolderModel::emitSelection()
{
    Q_EMIT selectionChanged();
}

void FolderModel::select(int row, int mode)
{
    if (row < 0 || row >= m_rows.size()) {
        if (mode == 0)
            clearSelection();
        return;
    }
    const QString path = m_rows.at(row).path;
    const int anchor = m_anchor.isEmpty() ? -1 : indexOfPath(m_anchor);
    if (mode == 1) {
        if (!m_selection.remove(path))
            m_selection.insert(path);
        m_anchor = path;
    } else if ((mode == 2 || mode == 3) && anchor >= 0) {
        if (mode == 2)
            m_selection.clear();
        for (int i = std::min(anchor, row); i <= std::max(anchor, row); ++i)
            m_selection.insert(m_rows.at(i).path);
    } else {
        m_selection.clear();
        m_selection.insert(path);
        m_anchor = path;
    }
    if (!m_rows.isEmpty())
        Q_EMIT dataChanged(index(0), index(int(m_rows.size()) - 1), {SelectedRole});
    emitSelection();
}

void FolderModel::selectAll()
{
    for (const Entry &e : std::as_const(m_rows))
        m_selection.insert(e.path);
    if (!m_rows.isEmpty())
        Q_EMIT dataChanged(index(0), index(int(m_rows.size()) - 1), {SelectedRole});
    emitSelection();
}

void FolderModel::clearSelection()
{
    if (m_selection.isEmpty())
        return;
    m_selection.clear();
    if (!m_rows.isEmpty())
        Q_EMIT dataChanged(index(0), index(int(m_rows.size()) - 1), {SelectedRole});
    emitSelection();
}

bool FolderModel::isSelected(int row) const
{
    return row >= 0 && row < m_rows.size() && m_selection.contains(m_rows.at(row).path);
}

QStringList FolderModel::selectedPaths() const
{
    // In the order shown.
    QStringList paths;
    for (const Entry &e : m_rows)
        if (m_selection.contains(e.path))
            paths.append(e.path);
    return paths;
}

void FolderModel::selectPaths(const QStringList &paths)
{
    m_selection.clear();
    m_pendingSelection.clear();
    int first = -1;
    for (const QString &path : paths) {
        const int row = indexOfPath(path);
        if (row >= 0) {
            m_selection.insert(path);
            first = first < 0 ? row : std::min(first, row);
        } else {
            m_pendingSelection.insert(path);
        }
    }
    if (!paths.isEmpty())
        m_anchor = paths.constFirst();
    if (!m_rows.isEmpty())
        Q_EMIT dataChanged(index(0), index(int(m_rows.size()) - 1), {SelectedRole});
    emitSelection();
    if (first >= 0)
        Q_EMIT itemsAppeared(first);
}

void FolderModel::selectRows(const QList<int> &rows, bool add)
{
    if (!add)
        m_selection.clear();
    for (int row : rows)
        if (row >= 0 && row < m_rows.size())
            m_selection.insert(m_rows.at(row).path);
    if (!m_rows.isEmpty())
        Q_EMIT dataChanged(index(0), index(int(m_rows.size()) - 1), {SelectedRole});
    emitSelection();
}

int FolderModel::selectedCount() const
{
    int n = 0;
    for (const Entry &e : m_rows)
        n += m_selection.contains(e.path) ? 1 : 0;
    return n;
}

double FolderModel::selectedSize() const
{
    qint64 bytes = 0;
    for (const Entry &e : m_rows)
        if (!e.isDir && m_selection.contains(e.path))
            bytes += e.size;
    return double(bytes);
}

bool FolderModel::selectionHasFolders() const
{
    for (const Entry &e : m_rows)
        if (e.isDir && m_selection.contains(e.path))
            return true;
    return false;
}
