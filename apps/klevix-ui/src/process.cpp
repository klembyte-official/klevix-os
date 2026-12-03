// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "process.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>

Process::Process(QObject *parent)
    : QObject(parent)
    , m_process(new QProcess)
{
    m_process->setProcessChannelMode(QProcess::SeparateChannels);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
    env.insert(QStringLiteral("NO_COLOR"), QStringLiteral("1"));
    m_process->setProcessEnvironment(env);

    connect(m_process, &QProcess::readyReadStandardOutput, this, &Process::readLines);
    connect(m_process, &QProcess::readyReadStandardError, this, [this]() {
        m_errors += QString::fromUtf8(m_process->readAllStandardError());
    });
    connect(m_process, &QProcess::stateChanged, this, &Process::runningChanged);
    connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        readLines();
        if (!m_buffer.isEmpty()) {
            m_buffer.append('\n');
            readLines();
        }
        Q_EMIT finished(status == QProcess::NormalExit ? code : -1, m_output, m_errors);
    });
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_errors = m_process->errorString();
            Q_EMIT finished(-1, m_output, m_errors);
        }
    });
}

Process::~Process()
{
    // A page that closes must not stop or block on what it started: an update
    // or a rollback running as root through pkexec has to finish. Let the
    // process run on and clean up after itself.
    m_process->disconnect(this);
    if (m_process->state() == QProcess::NotRunning) {
        delete m_process;
        return;
    }
    QObject::connect(m_process, &QProcess::finished, m_process, &QObject::deleteLater);
    QObject::connect(m_process, &QProcess::errorOccurred, m_process, &QObject::deleteLater);
}

bool Process::start(const QString &program, const QStringList &args)
{
    if (running())
        return false;
    m_output.clear();
    m_errors.clear();
    m_buffer.clear();
    Q_EMIT outputChanged();
    m_process->start(program, args);
    return true;
}

bool Process::startAdmin(const QString &program, const QStringList &args)
{
    const QString path = program.startsWith(QLatin1Char('/')) ? program : QStandardPaths::findExecutable(program);
    if (path.isEmpty())
        return false;
    return start(QStringLiteral("pkexec"), QStringList{path} + args);
}

void Process::cancel()
{
    if (running())
        m_process->terminate(); // a root process started through pkexec ignores this
}

void Process::readLines()
{
    m_buffer += m_process->readAllStandardOutput();
    qsizetype newline;
    bool changed = false;
    while ((newline = m_buffer.indexOf('\n')) >= 0) {
        const QByteArray raw = m_buffer.left(newline);
        m_buffer.remove(0, newline + 1);
        const QString text = QString::fromUtf8(raw).trimmed();
        if (text.isEmpty())
            continue;
        m_output += text + QLatin1Char('\n');
        changed = true;
        Q_EMIT line(text);
        if (text.startsWith(QLatin1Char('{'))) {
            const QJsonDocument doc = QJsonDocument::fromJson(raw);
            if (doc.isObject())
                Q_EMIT jsonEvent(doc.object().toVariantMap());
        }
    }
    if (changed)
        Q_EMIT outputChanged();
}
