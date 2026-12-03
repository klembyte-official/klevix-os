// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Run a program and report its output. Lines that are JSON objects (the
// `klevix --json` events) also arrive parsed, so the apps and the CLI share
// one implementation of every system change.

#pragma once

#include <QObject>
#include <QProcess>
#include <QQmlEngine>
#include <QVariantMap>

class Process : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(QString output READ output NOTIFY outputChanged)

public:
    explicit Process(QObject *parent = nullptr);
    ~Process() override;

    bool running() const { return m_process->state() != QProcess::NotRunning; }
    QString output() const { return m_output; }

    Q_INVOKABLE bool start(const QString &program, const QStringList &args);
    // Run through pkexec: one password prompt, then the program runs as root.
    Q_INVOKABLE bool startAdmin(const QString &program, const QStringList &args);
    Q_INVOKABLE void cancel();

Q_SIGNALS:
    void runningChanged();
    void outputChanged();
    void line(const QString &text);
    void jsonEvent(const QVariantMap &data);
    void finished(int exitCode, const QString &output, const QString &errors);

private:
    void readLines();

    QProcess *m_process; // outlives this object while still running (see the destructor)
    QString m_output;
    QString m_errors;
    QByteArray m_buffer;
};
