// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "systemstats.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSet>
#include <QStorageInfo>

#include <algorithm>
#include <csignal>
#include <unistd.h>

namespace {

QByteArray readAll(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return file.readAll();
}

} // namespace

SystemStats::SystemStats(QObject *parent)
    : QObject(parent)
{
    m_timer.setInterval(1000);
    connect(&m_timer, &QTimer::timeout, this, &SystemStats::refresh);
    m_ticksPerSecond = sysconf(_SC_CLK_TCK);
    m_pageSize = sysconf(_SC_PAGESIZE);

    const QList<QByteArray> lines = readAll(QStringLiteral("/proc/cpuinfo")).split('\n');
    for (const QByteArray &line : lines) {
        if (line.startsWith("model name") && m_cpuName.isEmpty())
            m_cpuName = QString::fromUtf8(line.mid(line.indexOf(':') + 1)).simplified();
        if (line.startsWith("processor"))
            ++m_coreCount;
    }
    if (m_cpuName.isEmpty())
        m_cpuName = QStringLiteral("Processor");
}

void SystemStats::setActive(bool active)
{
    if (active == m_timer.isActive())
        return;
    if (active) {
        refresh();
        m_timer.start();
    } else {
        m_timer.stop();
    }
    Q_EMIT activeChanged();
}

void SystemStats::setInterval(int ms)
{
    ms = std::max(250, ms);
    if (ms == m_timer.interval())
        return;
    m_timer.setInterval(ms);
    Q_EMIT intervalChanged();
}

void SystemStats::setWantProcesses(bool on)
{
    if (on == m_wantProcesses)
        return;
    m_wantProcesses = on;
    if (!on) {
        m_processes.clear();
        m_prevProcTicks.clear();
    }
    Q_EMIT processesChanged();
}

void SystemStats::setHistoryLength(int n)
{
    n = std::clamp(n, 2, 600);
    if (n == m_historyLength)
        return;
    m_historyLength = n;
    Q_EMIT historyLengthChanged();
}

void SystemStats::push(QVariantList &history, double value)
{
    history.append(value);
    while (history.size() > m_historyLength)
        history.removeFirst();
}

void SystemStats::refresh()
{
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const double seconds = m_lastSample ? std::max(0.05, (now - m_lastSample) / 1000.0) : 0;
    m_lastSample = now;

    readCpu();
    readMemory();
    readNetwork(seconds);
    if (m_diskCountdown-- <= 0) {
        readDisks();
        m_diskCountdown = 10;
    }
    readTemperature();
    if (m_wantProcesses)
        readProcesses(seconds);
    const QList<QByteArray> up = readAll(QStringLiteral("/proc/uptime")).split(' ');
    m_uptime = up.isEmpty() ? 0 : up.first().toDouble();
    Q_EMIT updated();
}

void SystemStats::readCpu()
{
    QList<CpuTimes> current;
    const QList<QByteArray> lines = readAll(QStringLiteral("/proc/stat")).split('\n');
    for (const QByteArray &line : lines) {
        if (!line.startsWith("cpu"))
            break;
        const QList<QByteArray> f = line.simplified().split(' ');
        if (f.size() < 8)
            continue;
        CpuTimes t;
        // user nice system idle iowait irq softirq steal
        quint64 values[8];
        for (int i = 0; i < 8; ++i)
            values[i] = f[i + 1].toULongLong();
        const quint64 idle = values[3] + values[4];
        for (int i = 0; i < 8; ++i)
            t.total += values[i];
        t.busy = t.total - idle;
        current.append(t);
    }
    if (current.isEmpty())
        return;
    auto usage = [](const CpuTimes &a, const CpuTimes &b) {
        const quint64 total = b.total - a.total;
        return total ? 100.0 * double(b.busy - a.busy) / double(total) : 0.0;
    };
    if (m_prevCpu.size() == current.size()) {
        m_cpu = usage(m_prevCpu[0], current[0]);
        m_cores.clear();
        for (qsizetype i = 1; i < current.size(); ++i)
            m_cores.append(usage(m_prevCpu[i], current[i]));
        push(m_cpuHistory, m_cpu);
    }
    m_prevCpu = current;
}

void SystemStats::readMemory()
{
    QHash<QByteArray, double> kb;
    const QList<QByteArray> lines = readAll(QStringLiteral("/proc/meminfo")).split('\n');
    for (const QByteArray &line : lines) {
        const qsizetype colon = line.indexOf(':');
        if (colon > 0)
            kb.insert(line.left(colon), line.mid(colon + 1).simplified().split(' ').value(0).toDouble());
    }
    m_memTotal = kb.value("MemTotal") * 1024;
    m_memUsed = (kb.value("MemTotal") - kb.value("MemAvailable")) * 1024;
    m_swapTotal = kb.value("SwapTotal") * 1024;
    m_swapUsed = (kb.value("SwapTotal") - kb.value("SwapFree")) * 1024;
    push(m_memHistory, m_memTotal > 0 ? 100.0 * m_memUsed / m_memTotal : 0);
}

void SystemStats::readNetwork(double seconds)
{
    quint64 rx = 0, tx = 0;
    const QList<QByteArray> lines = readAll(QStringLiteral("/proc/net/dev")).split('\n');
    for (const QByteArray &line : lines) {
        const qsizetype colon = line.indexOf(':');
        if (colon < 0)
            continue;
        const QByteArray name = line.left(colon).trimmed();
        if (name == "lo")
            continue;
        const QList<QByteArray> f = line.mid(colon + 1).simplified().split(' ');
        if (f.size() >= 9) {
            rx += f[0].toULongLong();
            tx += f[8].toULongLong();
        }
    }
    if (seconds > 0 && m_prevRx && rx >= m_prevRx && tx >= m_prevTx) {
        m_netRx = double(rx - m_prevRx) / seconds;
        m_netTx = double(tx - m_prevTx) / seconds;
        push(m_netHistory, m_netRx + m_netTx);
    }
    m_prevRx = rx;
    m_prevTx = tx;
}

void SystemStats::readDisks()
{
    m_disks.clear();
    QSet<QByteArray> seen;
    const auto volumes = QStorageInfo::mountedVolumes();
    for (const QStorageInfo &v : volumes) {
        if (!v.isValid() || !v.isReady() || v.bytesTotal() <= 0)
            continue;
        const QByteArray fs = v.fileSystemType();
        if (fs == "tmpfs" || fs == "devtmpfs" || fs == "squashfs" || fs == "overlay" || fs == "efivarfs" || fs == "vfat")
            continue;
        // Btrfs subvolumes share one device: show it once, as the root.
        if (seen.contains(v.device()))
            continue;
        seen.insert(v.device());
        QVariantMap disk;
        disk.insert(QStringLiteral("mount"), v.rootPath());
        disk.insert(QStringLiteral("name"), v.rootPath() == QLatin1String("/") ? QStringLiteral("System") : v.displayName());
        disk.insert(QStringLiteral("total"), double(v.bytesTotal()));
        disk.insert(QStringLiteral("used"), double(v.bytesTotal() - v.bytesAvailable()));
        disk.insert(QStringLiteral("fs"), QString::fromUtf8(fs));
        m_disks.append(disk);
    }
}

void SystemStats::readTemperature()
{
    double best = -1;
    const QDir hwmon(QStringLiteral("/sys/class/hwmon"));
    const QStringList entries = hwmon.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &entry : entries) {
        const QString name = QString::fromUtf8(readAll(hwmon.filePath(entry + QStringLiteral("/name")))).trimmed();
        // CPU package sensors first.
        if (name != QLatin1String("coretemp") && name != QLatin1String("k10temp") && name != QLatin1String("zenpower"))
            continue;
        const double milli = readAll(hwmon.filePath(entry + QStringLiteral("/temp1_input"))).trimmed().toDouble();
        if (milli > 0)
            best = std::max(best, milli / 1000.0);
    }
    m_temperature = best;
}

void SystemStats::readProcesses(double seconds)
{
    struct Proc {
        int pid;
        QString name;
        double cpu;
        double rss;
        bool own;
    };
    QList<Proc> procs;
    QHash<int, quint64> ticks;
    const uid_t me = getuid();
    const QDir proc(QStringLiteral("/proc"));
    const QStringList entries = proc.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &entry : entries) {
        bool ok = false;
        const int pid = entry.toInt(&ok);
        if (!ok)
            continue;
        const QByteArray stat = readAll(QStringLiteral("/proc/%1/stat").arg(pid));
        const qsizetype open = stat.indexOf('('), close = stat.lastIndexOf(')');
        if (open < 0 || close < open)
            continue;
        const QList<QByteArray> f = stat.mid(close + 2).split(' ');
        if (f.size() < 22)
            continue;
        // Fields after the name: state(0) ... utime(11) stime(12) ... rss(21)
        const quint64 t = f[11].toULongLong() + f[12].toULongLong();
        const double rss = f[21].toDouble() * double(m_pageSize);
        if (rss <= 0)
            continue; // kernel threads
        ticks.insert(pid, t);
        double cpu = 0;
        if (seconds > 0 && m_prevProcTicks.contains(pid) && m_ticksPerSecond > 0)
            cpu = 100.0 * double(t - m_prevProcTicks.value(pid)) / double(m_ticksPerSecond) / seconds / std::max(1, m_coreCount);
        QString name = QString::fromUtf8(readAll(QStringLiteral("/proc/%1/comm").arg(pid))).trimmed();
        if (name.isEmpty())
            name = QString::fromUtf8(stat.mid(open + 1, close - open - 1));
        const QFileInfo info(QStringLiteral("/proc/%1").arg(pid));
        procs.append({pid, name, cpu, rss, info.ownerId() == me});
    }
    m_prevProcTicks = ticks;
    std::sort(procs.begin(), procs.end(), [](const Proc &a, const Proc &b) {
        return a.cpu != b.cpu ? a.cpu > b.cpu : a.rss > b.rss;
    });
    m_processes.clear();
    for (qsizetype i = 0; i < procs.size() && i < 40; ++i) {
        QVariantMap m;
        m.insert(QStringLiteral("pid"), procs[i].pid);
        m.insert(QStringLiteral("name"), procs[i].name);
        m.insert(QStringLiteral("cpu"), procs[i].cpu);
        m.insert(QStringLiteral("memory"), procs[i].rss);
        m.insert(QStringLiteral("own"), procs[i].own);
        m_processes.append(m);
    }
}

bool SystemStats::endProcess(int pid)
{
    if (pid <= 1)
        return false;
    return ::kill(pid, SIGTERM) == 0;
}
