// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "fileoperations.h"
#include "fileclipboard.h"
#include "fsutil.h"
#include "trash.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QThread>

#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <functional>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

struct FileOperations::State {
    Job job;
    std::atomic<bool> cancel{false};
    std::atomic<qint64> done{0};   // bytes copied plus items renamed or removed
    std::atomic<qint64> total{-1}; // -1 while counting
    QMutex mutex;
    QWaitCondition answered;
    QString current;  // guarded by mutex
    int answer = -1;  // guarded by mutex
    bool applyToAll = false;
    int sticky = -1;  // an answer for the rest of the job
    QStringList created;
    QStringList errors;
    int handled = 0;  // top-level items done
    int skipped = 0;  // top-level items skipped (name taken)
};

namespace {

using Answer = FileOperations::Answer;

struct Context {
    FileOperations::State *state;
    std::function<Answer(const QString &, bool)> ask;
};

QString errorText()
{
    return QString::fromLocal8Bit(std::strerror(errno));
}

QString nameOf(const QString &path)
{
    return QFileInfo(path).fileName();
}

void setCurrent(Context &ctx, const QString &path)
{
    QMutexLocker lock(&ctx.state->mutex);
    ctx.state->current = nameOf(path);
}

// A regular file in 1 MiB chunks (progress and cancel in between), keeping
// its permissions and modification time. A partial copy is removed.
bool copyFile(Context &ctx, const QString &source, const QString &target, const struct stat &st)
{
    QFile in(source);
    QFile out(target);
    if (!in.open(QIODevice::ReadOnly)) {
        ctx.state->errors.append(QStringLiteral("Could not read %1.").arg(nameOf(source)));
        return false;
    }
    if (!out.open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
        ctx.state->errors.append(QStringLiteral("Could not write %1.").arg(nameOf(target)));
        return false;
    }
    QByteArray buffer;
    buffer.resize(1 << 20);
    while (true) {
        if (ctx.state->cancel.load()) {
            out.close();
            out.remove();
            return false;
        }
        const qint64 n = in.read(buffer.data(), buffer.size());
        if (n == 0)
            break;
        if (n < 0 || out.write(buffer.constData(), n) != n) {
            ctx.state->errors.append(QStringLiteral("Could not copy %1 (is the drive full?).").arg(nameOf(source)));
            out.close();
            out.remove();
            return false;
        }
        ctx.state->done += n;
    }
    if (!out.flush()) {
        ctx.state->errors.append(QStringLiteral("Could not copy %1 (is the drive full?).").arg(nameOf(source)));
        out.close();
        out.remove();
        return false;
    }
    ::fchmod(out.handle(), st.st_mode & 07777);
    const struct timespec times[2] = {st.st_atim, st.st_mtim};
    ::futimens(out.handle(), times);
    return true;
}

// Copy or move one item (a folder with everything in it) to `target`.
bool transfer(Context &ctx, const QString &source, QString target, bool move, bool topLevel)
{
    if (ctx.state->cancel.load())
        return false;
    struct stat st;
    const QByteArray src = QFile::encodeName(source);
    if (::lstat(src.constData(), &st) != 0) {
        ctx.state->errors.append(QStringLiteral("%1 no longer exists.").arg(nameOf(source)));
        return false;
    }
    setCurrent(ctx, source);

    bool merge = false;
    if (FsUtil::exists(target)) {
        const bool targetDir = FsUtil::isRealDir(target);
        const Answer answer = ctx.ask(target, targetDir);
        if (answer == FileOperations::CancelAll) {
            ctx.state->cancel = true;
            return false;
        }
        if (answer == FileOperations::Skip) {
            if (topLevel)
                ++ctx.state->skipped;
            return true;
        }
        if (answer == FileOperations::KeepBoth) {
            const QString dir = QFileInfo(target).path();
            target = dir + QLatin1Char('/') + FsUtil::uniqueName(dir, nameOf(target));
        } else if (S_ISDIR(st.st_mode) && targetDir) {
            merge = true; // replacing a folder with a folder merges them
        } else {
            QString error;
            if (!FsUtil::removeTree(target, &error, &ctx.state->cancel)) {
                ctx.state->errors.append(error.isEmpty() ? QStringLiteral("Could not replace %1.").arg(nameOf(target)) : error);
                return false;
            }
        }
    }
    const QByteArray dst = QFile::encodeName(target);

    // On the same drive a move is a rename: instant, whatever the size.
    if (move && !merge && FsUtil::sameDevice(QFileInfo(source).path(), QFileInfo(target).path())) {
        if (::rename(src.constData(), dst.constData()) == 0) {
            if (topLevel)
                ctx.state->created.append(target);
            ++ctx.state->done;
            return true;
        }
        if (errno != EXDEV) {
            ctx.state->errors.append(QStringLiteral("Could not move %1: %2").arg(nameOf(source), errorText()));
            return false;
        }
    }

    bool ok = true;
    if (S_ISLNK(st.st_mode)) {
        // The link itself, pointing where it pointed.
        QByteArray link(4096, Qt::Uninitialized);
        const ssize_t n = ::readlink(src.constData(), link.data(), size_t(link.size()));
        if (n < 0 || ::symlink(QByteArray(link.constData(), n).constData(), dst.constData()) != 0) {
            ctx.state->errors.append(QStringLiteral("Could not copy the link %1: %2").arg(nameOf(source), errorText()));
            return false;
        }
        if (move)
            ::unlink(src.constData());
    } else if (S_ISDIR(st.st_mode)) {
        if (!merge && ::mkdir(dst.constData(), (st.st_mode & 07777) | S_IRWXU) != 0) {
            ctx.state->errors.append(QStringLiteral("Could not create %1: %2").arg(nameOf(target), errorText()));
            return false;
        }
        const QStringList children = QDir(source).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        for (const QString &child : children) {
            ok = transfer(ctx, source + QLatin1Char('/') + child, target + QLatin1Char('/') + child, move, false) && ok;
            if (ctx.state->cancel.load())
                return false;
        }
        if (!merge)
            ::chmod(dst.constData(), st.st_mode & 07777);
        // A moved folder goes once all of it moved (skipped items stay).
        if (move && ok)
            ::rmdir(src.constData());
    } else if (S_ISREG(st.st_mode)) {
        ok = copyFile(ctx, source, target, st);
        if (ok && move && ::unlink(src.constData()) != 0)
            ctx.state->errors.append(QStringLiteral("Copied %1 but could not remove the original.").arg(nameOf(source)));
    } else {
        ctx.state->errors.append(QStringLiteral("%1 is a special file and was skipped.").arg(nameOf(source)));
        return true;
    }
    ++ctx.state->done;
    if (ok && topLevel)
        ctx.state->created.append(target);
    return ok;
}

QString countText(int n, const char *one, const char *many)
{
    return n == 1 ? QString::fromLatin1(one) : QStringLiteral("%1 %2").arg(n).arg(QString::fromLatin1(many));
}

} // namespace

FileOperations::FileOperations(QObject *parent)
    : QObject(parent)
{
    // Ticks only while a job runs.
    m_ticker.setInterval(150);
    connect(&m_ticker, &QTimer::timeout, this, &FileOperations::progressChanged);
}

FileOperations::~FileOperations()
{
    m_queue.clear();
    if (m_state) {
        m_state->cancel = true;
        m_state->answered.wakeAll();
    }
    if (m_thread) {
        m_thread->wait();
        delete m_thread;
    }
}

QString FileOperations::title() const
{
    if (!m_state)
        return {};
    const Job &job = m_state->job;
    const int n = int(job.sources.size());
    const QString dest = QFileInfo(job.destination).fileName();
    switch (job.kind) {
    case Copy: return QStringLiteral("Copying %1 to %2").arg(countText(n, "1 item", "items"), dest);
    case Move: return QStringLiteral("Moving %1 to %2").arg(countText(n, "1 item", "items"), dest);
    case MoveToTrash: return QStringLiteral("Moving %1 to the trash").arg(countText(n, "1 item", "items"));
    case Delete: return QStringLiteral("Deleting %1").arg(countText(n, "1 item", "items"));
    case Restore: return QStringLiteral("Restoring %1").arg(countText(n, "1 item", "items"));
    case EmptyTrash: return QStringLiteral("Emptying the trash");
    }
    return {};
}

QString FileOperations::detail() const
{
    if (!m_state)
        return {};
    QMutexLocker lock(&m_state->mutex);
    return m_state->current;
}

double FileOperations::progress() const
{
    if (!m_state)
        return 0;
    const qint64 total = m_state->total.load();
    if (total < 0)
        return -1;
    return total == 0 ? 1.0 : std::min(1.0, double(m_state->done.load()) / double(total));
}

void FileOperations::copy(const QStringList &sources, const QString &destination)
{
    enqueue({Copy, sources, destination});
}

void FileOperations::move(const QStringList &sources, const QString &destination)
{
    enqueue({Move, sources, destination});
}

void FileOperations::drop(const QStringList &sources, const QString &destination, bool forceCopy)
{
    if (sources.isEmpty())
        return;
    const bool sameDrive = FsUtil::sameDevice(QFileInfo(sources.constFirst()).path(), destination);
    enqueue({forceCopy || !sameDrive ? Copy : Move, sources, destination});
}

void FileOperations::paste(const QString &destination)
{
    bool cut = false;
    const QStringList paths = FileClipboard::read(&cut);
    if (paths.isEmpty())
        return;
    enqueue({cut ? Move : Copy, paths, destination});
    // Cut items move once; the clipboard then no longer offers them.
    if (cut)
        FileClipboard::clearIfCut();
}

void FileOperations::trash(const QStringList &paths)
{
    enqueue({MoveToTrash, paths, {}});
}

void FileOperations::deletePermanently(const QStringList &paths)
{
    enqueue({Delete, paths, {}});
}

void FileOperations::restore(const QStringList &trashPaths)
{
    enqueue({Restore, trashPaths, {}});
}

void FileOperations::emptyTrash()
{
    enqueue({EmptyTrash, {}, {}});
}

void FileOperations::cancel()
{
    const bool hadQueue = !m_queue.isEmpty();
    m_queue.clear();
    if (m_state) {
        QMutexLocker lock(&m_state->mutex);
        m_state->cancel = true;
        m_state->answered.wakeAll();
    }
    if (hadQueue)
        Q_EMIT busyChanged();
}

void FileOperations::answerConflict(int answer, bool applyToAll)
{
    if (!m_state)
        return;
    QMutexLocker lock(&m_state->mutex);
    m_state->answer = answer;
    m_state->applyToAll = applyToAll;
    m_state->answered.wakeAll();
}

void FileOperations::enqueue(Job job)
{
    if (job.kind != EmptyTrash && job.sources.isEmpty())
        return;
    m_queue.append(job);
    Q_EMIT busyChanged();
    if (!m_running)
        startNext();
}

void FileOperations::startNext()
{
    if (m_thread) {
        m_thread->wait();
        delete m_thread;
        m_thread = nullptr;
    }
    if (m_queue.isEmpty()) {
        m_running = false;
        m_state.reset();
        m_ticker.stop();
        Q_EMIT busyChanged();
        Q_EMIT progressChanged();
        return;
    }
    auto state = std::make_shared<State>();
    state->job = m_queue.takeFirst();
    m_state = state;
    m_running = true;
    m_thread = QThread::create([this, state]() { run(state->job, state.get()); });
    connect(m_thread, &QThread::finished, this, [this, state]() {
        const Job &job = state->job;
        const int n = state->handled;
        QString message;
        bool ok = state->errors.isEmpty();
        if (state->cancel.load()) {
            message = QStringLiteral("Stopped.");
        } else if (!ok) {
            message = state->errors.constFirst();
            if (state->errors.size() > 1)
                message += QStringLiteral(" (and %1 more problems)").arg(state->errors.size() - 1);
        } else if (n == 0 && state->skipped > 0) {
            message = QStringLiteral("Skipped %1.").arg(countText(state->skipped, "1 item", "items"));
        } else {
            switch (job.kind) {
            case Copy: message = QStringLiteral("Copied %1.").arg(countText(n, "1 item", "items")); break;
            case Move: message = QStringLiteral("Moved %1.").arg(countText(n, "1 item", "items")); break;
            case MoveToTrash: message = QStringLiteral("Moved %1 to the trash.").arg(countText(n, "1 item", "items")); break;
            case Delete: message = QStringLiteral("Deleted %1.").arg(countText(n, "1 item", "items")); break;
            case Restore: message = QStringLiteral("Restored %1.").arg(countText(n, "1 item", "items")); break;
            case EmptyTrash: message = QStringLiteral("The trash is empty."); break;
            }
        }
        Q_EMIT finished(message, ok && !state->cancel.load(), state->created);
        startNext();
    });
    m_ticker.start();
    Q_EMIT busyChanged();
    Q_EMIT progressChanged();
    m_thread->start(QThread::LowPriority);
}

FileOperations::Answer FileOperations::ask(State *state, const QString &target, bool isDir)
{
    if (state->sticky >= 0)
        return Answer(state->sticky);
    {
        QMutexLocker lock(&state->mutex);
        state->answer = -1;
    }
    const QString name = nameOf(target);
    const QString folder = QFileInfo(target).path();
    QMetaObject::invokeMethod(this, [this, name, folder, isDir]() {
        m_conflictPending = true;
        m_conflictName = name;
        m_conflictFolder = folder;
        m_conflictIsDir = isDir;
        Q_EMIT conflictChanged();
    }, Qt::QueuedConnection);
    QMutexLocker lock(&state->mutex);
    while (state->answer < 0 && !state->cancel.load())
        state->answered.wait(&state->mutex);
    const Answer answer = state->cancel.load() ? CancelAll : Answer(state->answer);
    if (state->applyToAll)
        state->sticky = answer;
    QMetaObject::invokeMethod(this, [this]() {
        m_conflictPending = false;
        Q_EMIT conflictChanged();
    }, Qt::QueuedConnection);
    return answer;
}

// Runs in the worker thread.
void FileOperations::run(const Job &job, State *state)
{
    Context ctx{state, [this, state](const QString &target, bool isDir) { return ask(state, target, isDir); }};

    switch (job.kind) {
    case Copy:
    case Move: {
        const bool move = job.kind == Move;
        const QString dest = QDir::cleanPath(job.destination);
        // Count first: bytes to copy, one step per instant rename.
        qint64 total = 0;
        for (const QString &source : job.sources) {
            if (move && FsUtil::sameDevice(QFileInfo(source).path(), dest)) {
                ++total;
            } else {
                FsUtil::TreeSize size;
                FsUtil::addTreeSize(source, &size, &state->cancel);
                total += size.bytes + size.files + size.folders;
            }
        }
        state->total = total;
        for (const QString &raw : job.sources) {
            if (state->cancel.load())
                break;
            const QString source = QDir::cleanPath(raw);
            if (dest == source || dest.startsWith(source + QLatin1Char('/'))) {
                state->errors.append(QStringLiteral("%1 cannot go into itself.").arg(nameOf(source)));
                continue;
            }
            QString target = dest + QLatin1Char('/') + nameOf(source);
            if (target == source) {
                if (move)
                    continue; // already there
                target = dest + QLatin1Char('/') + FsUtil::uniqueName(dest, nameOf(source)); // a copy beside it
            }
            if (transfer(ctx, source, target, move, true))
                ++state->handled;
        }
        state->handled -= state->skipped;
        break;
    }
    case MoveToTrash:
        state->total = job.sources.size();
        for (const QString &path : job.sources) {
            if (state->cancel.load())
                break;
            setCurrent(ctx, path);
            const QString error = Trash::moveToTrash(path);
            if (error.isEmpty())
                ++state->handled;
            else
                state->errors.append(error);
            ++state->done;
        }
        break;
    case Delete: {
        qint64 total = 0;
        for (const QString &path : job.sources) {
            FsUtil::TreeSize size;
            FsUtil::addTreeSize(path, &size, &state->cancel);
            total += size.files + size.folders;
        }
        state->total = total;
        for (const QString &path : job.sources) {
            if (state->cancel.load())
                break;
            setCurrent(ctx, path);
            // An item deleted from the trash takes its record with it.
            const Trash::Entry entry = Trash::isInTrash(path) ? Trash::entryFor(path) : Trash::Entry();
            QString error;
            if (FsUtil::removeTree(path, &error, &state->cancel, &state->done)) {
                ++state->handled;
                if (!entry.infoPath.isEmpty())
                    QFile::remove(entry.infoPath);
            } else if (!error.isEmpty()) {
                state->errors.append(error);
            }
        }
        break;
    }
    case Restore:
        state->total = job.sources.size();
        for (const QString &path : job.sources) {
            if (state->cancel.load())
                break;
            setCurrent(ctx, path);
            QString restoredTo;
            const QString error = Trash::restore(path, &restoredTo);
            if (error.isEmpty()) {
                ++state->handled;
                state->created.append(restoredTo);
            } else {
                state->errors.append(error);
            }
            ++state->done;
        }
        break;
    case EmptyTrash: {
        const QStringList trashes = Trash::trashDirs();
        qint64 total = 0;
        for (const QString &trash : trashes) {
            FsUtil::TreeSize size;
            FsUtil::addTreeSize(trash + QStringLiteral("/files"), &size, &state->cancel);
            total += size.files + size.folders;
        }
        state->total = total;
        for (const QString &trash : trashes) {
            for (const char *sub : {"files", "info"}) {
                const QString dir = trash + QLatin1Char('/') + QLatin1String(sub);
                const QStringList names = QDir(dir).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
                for (const QString &name : names) {
                    if (state->cancel.load())
                        return;
                    QString error;
                    if (!FsUtil::removeTree(dir + QLatin1Char('/') + name, &error, &state->cancel, &state->done) && !error.isEmpty())
                        state->errors.append(error);
                }
            }
            QFile::remove(trash + QStringLiteral("/directorysizes"));
        }
        break;
    }
    }
}

QString FileOperations::newFolder(const QString &dir, const QString &name)
{
    const QString unique = FsUtil::uniqueName(dir, name);
    const QString path = dir + QLatin1Char('/') + unique;
    if (!QDir(dir).mkdir(unique)) {
        Q_EMIT failed(QStringLiteral("Could not create a folder here."));
        return {};
    }
    return path;
}

QString FileOperations::newTextFile(const QString &dir, const QString &name)
{
    const QString path = dir + QLatin1Char('/') + FsUtil::uniqueName(dir, name);
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
        Q_EMIT failed(QStringLiteral("Could not create a file here."));
        return {};
    }
    return path;
}

QString FileOperations::rename(const QString &path, const QString &newName)
{
    const QString name = newName.trimmed();
    if (name.isEmpty() || name == QLatin1String(".") || name == QLatin1String("..") || name.contains(QLatin1Char('/'))) {
        Q_EMIT failed(QStringLiteral("A name cannot be empty or contain \"/\"."));
        return {};
    }
    const QString dir = QFileInfo(path).path();
    const QString target = dir + QLatin1Char('/') + name;
    if (target == path)
        return path;
    if (FsUtil::exists(target) && QFileInfo(target).fileName().compare(QFileInfo(path).fileName(), Qt::CaseInsensitive) != 0) {
        Q_EMIT failed(QStringLiteral("There is already an item named \"%1\" here.").arg(name));
        return {};
    }
    if (::rename(QFile::encodeName(path).constData(), QFile::encodeName(target).constData()) != 0) {
        Q_EMIT failed(QStringLiteral("Could not rename: %1").arg(errorText()));
        return {};
    }
    return target;
}
