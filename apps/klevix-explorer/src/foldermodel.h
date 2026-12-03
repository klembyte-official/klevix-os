// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The items of one folder (or of the trash, or of a search below a folder)
// for the grid and list views. Folders are read in a worker thread; only the
// folder on screen is watched for changes, and a change updates the rows in
// place (the view keeps its scroll position and the selection).

#pragma once

#include <QAbstractListModel>
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QQmlEngine>
#include <QSet>
#include <QTimer>

#include <atomic>
#include <memory>

class FolderModel : public QAbstractListModel
{
    Q_OBJECT
    QML_ELEMENT

    // A local folder, or "trash:/" for the trash.
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(bool isTrash READ isTrash NOTIFY pathChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged)
    // "name", "modified", "type" or "size"; folders always come first.
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY sortChanged)
    Q_PROPERTY(bool sortDescending READ sortDescending WRITE setSortDescending NOTIFY sortChanged)
    // Shows only the items whose name contains this text (instant search).
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    // Only an active model (the tab on screen) watches its folder.
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY selectionChanged)
    Q_PROPERTY(double selectedSize READ selectedSize NOTIFY selectionChanged)
    Q_PROPERTY(bool selectionHasFolders READ selectionHasFolders NOTIFY selectionChanged)
    // Recursive search below the folder (search()): the rows are the results.
    Q_PROPERTY(bool searchMode READ searchMode NOTIFY searchChanged)
    Q_PROPERTY(bool searching READ searching NOTIFY searchChanged)
    Q_PROPERTY(QString searchText READ searchText NOTIFY searchChanged)

public:
    enum Role {
        NameRole = Qt::UserRole + 1,
        PathRole,
        IsDirRole,
        SizeRole,
        SizeTextRole,
        ModifiedRole,
        ModifiedTextRole,
        MimeTypeRole,
        TypeNameRole,
        IconNameRole,
        IsHiddenRole,
        IsSymlinkRole,
        ThumbnailRole,
        SelectedRole,
        FolderRole,
        OriginalPathRole,
        DeletedTextRole,
    };
    Q_ENUM(Role)

    struct Entry {
        QString name;
        QString path;
        QString mimeType;
        QString typeName;
        QString iconName;
        QString genericIcon;
        QString folder;       // parent folder (search results, trash: where it was)
        QString originalPath; // trash
        QDateTime modified;
        QDateTime deletedAt;  // trash
        qint64 size = 0;
        bool isDir = false;
        bool hidden = false;
        bool symlink = false;
        bool thumbnail = false;
    };

    explicit FolderModel(QObject *parent = nullptr);
    ~FolderModel() override;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    void setPath(const QString &path);
    bool isTrash() const { return m_path == QLatin1String("trash:/"); }
    bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool show);
    QString sortKey() const { return m_sortKey; }
    void setSortKey(const QString &key);
    bool sortDescending() const { return m_sortDescending; }
    void setSortDescending(bool descending);
    QString filter() const { return m_filter; }
    void setFilter(const QString &filter);
    bool active() const { return m_active; }
    void setActive(bool active);
    bool loading() const { return m_loading; }
    QString error() const { return m_error; }
    int count() const { return int(m_rows.size()); }
    int selectedCount() const;
    double selectedSize() const;
    bool selectionHasFolders() const;
    bool searchMode() const { return m_searchMode; }
    bool searching() const { return m_searching; }
    QString searchText() const { return m_searchText; }

    Q_INVOKABLE void reload();
    // Search the folder and everything below it for names containing `text`.
    Q_INVOKABLE void search(const QString &text);
    // Stop searching and show the folder again.
    Q_INVOKABLE void endSearch();
    Q_INVOKABLE void cancelSearch();

    Q_INVOKABLE QString pathAt(int row) const;
    Q_INVOKABLE QString nameAt(int row) const;
    Q_INVOKABLE bool isDirAt(int row) const;
    Q_INVOKABLE QString mimeTypeAt(int row) const;
    Q_INVOKABLE int indexOfPath(const QString &path) const;
    Q_INVOKABLE int indexOfName(const QString &name) const;

    // mode: 0 only this row, 1 toggle (Ctrl), 2 range from the anchor (Shift),
    // 3 add the range (Ctrl+Shift)
    Q_INVOKABLE void select(int row, int mode = 0);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE bool isSelected(int row) const;
    Q_INVOKABLE QStringList selectedPaths() const;
    // Select these paths (as soon as they appear: new folders, pasted files).
    Q_INVOKABLE void selectPaths(const QStringList &paths);
    // Select the rows inside a rubber band (first..last, adding to `base`).
    Q_INVOKABLE void selectRows(const QList<int> &rows, bool add);

Q_SIGNALS:
    void pathChanged();
    void showHiddenChanged();
    void sortChanged();
    void filterChanged();
    void activeChanged();
    void loadingChanged();
    void errorChanged();
    void countChanged();
    void selectionChanged();
    void searchChanged();
    // The folder on screen was deleted or unmounted.
    void folderRemoved();
    // Rows were added by a reload (selectPaths() items included).
    void itemsAppeared(int firstSelectedRow);

private:
    void load(bool keepRows);
    void apply(quint64 generation, QList<Entry> entries, const QString &error, bool keepRows);
    void appendResults(quint64 generation, QList<Entry> entries, bool done);
    void rebuildRows();
    void updateRowsInPlace(QList<Entry> rows);
    void sortRows(QList<Entry> &rows) const;
    bool lessThan(const Entry &a, const Entry &b) const;
    bool accepts(const Entry &entry) const;
    void resolveIcons(QList<Entry> &entries) const;
    void updateWatcher();
    void setLoading(bool loading);
    void setError(const QString &error);
    void emitSelection();

    QString m_path;
    QString m_sortKey = QStringLiteral("name");
    QString m_filter;
    QString m_searchText;
    bool m_sortDescending = false;
    bool m_showHidden = false;
    bool m_active = true;
    bool m_loading = false;
    bool m_searchMode = false;
    bool m_searching = false;
    QString m_error;
    QList<Entry> m_all;  // everything in the folder
    QList<Entry> m_rows; // what is shown (hidden files and the filter applied)
    QSet<QString> m_selection;
    QSet<QString> m_pendingSelection;
    QString m_anchor;
    quint64 m_generation = 0;
    std::shared_ptr<std::atomic<bool>> m_searchCancel;
    QFileSystemWatcher *m_watcher = nullptr;
    QTimer m_reloadTimer;
};
