// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Live system numbers read straight from /proc and /sys: CPU per core,
// memory and zram, disks, network, temperature and the busiest processes.
// Sampling runs only while `active` is true, so a hidden page costs nothing.

#pragma once

#include <QHash>
#include <QObject>
#include <QQmlEngine>
#include <QTimer>
#include <QVariantList>

class SystemStats : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(int interval READ interval WRITE setInterval NOTIFY intervalChanged)
    Q_PROPERTY(bool processes READ wantProcesses WRITE setWantProcesses NOTIFY processesChanged)
    Q_PROPERTY(int historyLength READ historyLength WRITE setHistoryLength NOTIFY historyLengthChanged)

    Q_PROPERTY(double cpu READ cpu NOTIFY updated)
    Q_PROPERTY(QVariantList cores READ cores NOTIFY updated)
    Q_PROPERTY(QVariantList cpuHistory READ cpuHistory NOTIFY updated)
    Q_PROPERTY(QVariantList memHistory READ memHistory NOTIFY updated)
    Q_PROPERTY(QVariantList netHistory READ netHistory NOTIFY updated)
    Q_PROPERTY(double memTotal READ memTotal NOTIFY updated)
    Q_PROPERTY(double memUsed READ memUsed NOTIFY updated)
    Q_PROPERTY(double swapTotal READ swapTotal NOTIFY updated)
    Q_PROPERTY(double swapUsed READ swapUsed NOTIFY updated)
    Q_PROPERTY(double netRx READ netRx NOTIFY updated)
    Q_PROPERTY(double netTx READ netTx NOTIFY updated)
    Q_PROPERTY(double temperature READ temperature NOTIFY updated)
    Q_PROPERTY(double uptime READ uptime NOTIFY updated)
    Q_PROPERTY(QVariantList disks READ disks NOTIFY updated)
    Q_PROPERTY(QVariantList processList READ processList NOTIFY updated)
    Q_PROPERTY(QString cpuName READ cpuName CONSTANT)
    Q_PROPERTY(int coreCount READ coreCount CONSTANT)

public:
    explicit SystemStats(QObject *parent = nullptr);

    bool active() const { return m_timer.isActive(); }
    void setActive(bool active);
    int interval() const { return m_timer.interval(); }
    void setInterval(int ms);
    bool wantProcesses() const { return m_wantProcesses; }
    void setWantProcesses(bool on);
    int historyLength() const { return m_historyLength; }
    void setHistoryLength(int n);

    double cpu() const { return m_cpu; }
    QVariantList cores() const { return m_cores; }
    QVariantList cpuHistory() const { return m_cpuHistory; }
    QVariantList memHistory() const { return m_memHistory; }
    QVariantList netHistory() const { return m_netHistory; }
    double memTotal() const { return m_memTotal; }
    double memUsed() const { return m_memUsed; }
    double swapTotal() const { return m_swapTotal; }
    double swapUsed() const { return m_swapUsed; }
    double netRx() const { return m_netRx; }
    double netTx() const { return m_netTx; }
    double temperature() const { return m_temperature; }
    double uptime() const { return m_uptime; }
    QVariantList disks() const { return m_disks; }
    QVariantList processList() const { return m_processes; }
    QString cpuName() const { return m_cpuName; }
    int coreCount() const { return m_coreCount; }

    Q_INVOKABLE void refresh();
    // Ask a process of this user to quit (SIGTERM).
    Q_INVOKABLE bool endProcess(int pid);

Q_SIGNALS:
    void activeChanged();
    void intervalChanged();
    void processesChanged();
    void historyLengthChanged();
    void updated();

private:
    struct CpuTimes {
        quint64 busy = 0;
        quint64 total = 0;
    };
    void readCpu();
    void readMemory();
    void readNetwork(double seconds);
    void readDisks();
    void readTemperature();
    void readProcesses(double seconds);
    void push(QVariantList &history, double value);

    QTimer m_timer;
    qint64 m_lastSample = 0;
    bool m_wantProcesses = false;
    int m_historyLength = 60;

    QList<CpuTimes> m_prevCpu;
    double m_cpu = 0;
    QVariantList m_cores;
    QVariantList m_cpuHistory;
    QVariantList m_memHistory;
    QVariantList m_netHistory;
    double m_memTotal = 0, m_memUsed = 0, m_swapTotal = 0, m_swapUsed = 0;
    quint64 m_prevRx = 0, m_prevTx = 0;
    double m_netRx = 0, m_netTx = 0;
    double m_temperature = -1;
    double m_uptime = 0;
    QVariantList m_disks;
    int m_diskCountdown = 0;
    QHash<int, quint64> m_prevProcTicks;
    QVariantList m_processes;
    QString m_cpuName;
    int m_coreCount = 0;
    long m_ticksPerSecond = 100;
    long m_pageSize = 4096;
};
