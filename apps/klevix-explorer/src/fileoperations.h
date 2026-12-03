// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Copy, move, trash, delete, restore and empty the trash, one job after the
// other in a worker thread, with progress, cancel, and a question when a
// name is taken (keep both, replace or skip). Shared by every window of the
// process. Links are copied, moved and deleted as links, never followed.
// Small instant operations (new folder, new file, rename) run directly.

#pragma once

#include <QMutex>
#include <QObject>
#include <QQmlEngine>
#include <QStringList>
#include <QTimer>
#include <QWaitCondition>

class QThread;

#include <atomic>
#include <memory>

class FileOperations : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString title READ title NOTIFY progressChanged)
    Q_PROPERTY(QString detail READ detail NOTIFY progressChanged)
    // 0..1, or -1 while counting what to do.
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(int queued READ queued NOTIFY busyChanged)
    // A name conflict waits for an answer (answerConflict()).
    Q_PROPERTY(bool conflictPending READ conflictPending NOTIFY conflictChanged)
    Q_PROPERTY(QString conflictName READ conflictName NOTIFY conflictChanged)
    Q_PROPERTY(QString conflictFolder READ conflictFolder NOTIFY conflictChanged)
    Q_PROPERTY(bool conflictIsDir READ conflictIsDir NOTIFY conflictChanged)

public:
    enum Kind { Copy, Move, MoveToTrash, Delete, Restore, EmptyTrash };
    Q_ENUM(Kind)
    enum Answer { KeepBoth, Replace, Skip, CancelAll };
    Q_ENUM(Answer)

    struct State; // shared with the worker thread

    explicit FileOperations(QObject *parent = nullptr);
    ~FileOperations() override;

    bool busy() const { return m_running; }
    QString title() const;
    QString detail() const;
    double progress() const;
    int queued() const { return int(m_queue.size()); }
    bool conflictPending() const { return m_conflictPending; }
    QString conflictName() const { return m_conflictName; }
    QString conflictFolder() const { return m_conflictFolder; }
    bool conflictIsDir() const { return m_conflictIsDir; }

    Q_INVOKABLE void copy(const QStringList &sources, const QString &destination);
    Q_INVOKABLE void move(const QStringList &sources, const QString &destination);
    // Ctrl held: copy; otherwise move on the same drive and copy to another,
    // like every file manager.
    Q_INVOKABLE void drop(const QStringList &sources, const QString &destination, bool forceCopy);
    Q_INVOKABLE void paste(const QString &destination);
    Q_INVOKABLE void trash(const QStringList &paths);
    Q_INVOKABLE void deletePermanently(const QStringList &paths);
    Q_INVOKABLE void restore(const QStringList &trashPaths);
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void answerConflict(int answer, bool applyToAll);

    // Returns the new path, or an empty string (with failed() emitted).
    Q_INVOKABLE QString newFolder(const QString &dir, const QString &name = QStringLiteral("New folder"));
    Q_INVOKABLE QString newTextFile(const QString &dir, const QString &name = QStringLiteral("New text file.txt"));
    // Returns the new path, or an empty string (with failed() emitted).
    Q_INVOKABLE QString rename(const QString &path, const QString &newName);

Q_SIGNALS:
    void busyChanged();
    void progressChanged();
    void conflictChanged();
    // A job ended: a short summary for a toast, and the paths it created.
    void finished(const QString &message, bool ok, const QStringList &created);
    void failed(const QString &message);

private:
    struct Job {
        Kind kind = Copy;
        QStringList sources;
        QString destination;
    };
    void enqueue(Job job);
    void startNext();
    void run(const Job &job, State *state);
    Answer ask(State *state, const QString &target, bool isDir);
    void updateProgress();

    QList<Job> m_queue;
    bool m_running = false;
    std::shared_ptr<State> m_state;
    QTimer m_ticker;
    QThread *m_thread = nullptr;

    bool m_conflictPending = false;
    QString m_conflictName;
    QString m_conflictFolder;
    bool m_conflictIsDir = false;
};
