// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "verifieddownload.h"

#include <QDir>
#include <QFileInfo>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

namespace {
constexpr qint64 kMaxSize = qint64(4) * 1024 * 1024 * 1024; // the GitHub release limit is 2 GiB
}

VerifiedDownload::VerifiedDownload(QObject *parent)
    : QObject(parent)
{
}

VerifiedDownload::~VerifiedDownload()
{
    // Stop quietly: no signals while the object is being destroyed.
    if (m_reply) {
        m_reply->disconnect(this);
        m_reply->abort();
        m_reply->deleteLater();
    }
    if (m_file.isOpen()) {
        m_file.close();
        QFile::remove(m_file.fileName());
    }
}

bool VerifiedDownload::isValidSha256(const QString &hex)
{
    static const QRegularExpression re(QStringLiteral("^[0-9a-f]{64}$"));
    return re.match(hex).hasMatch();
}

bool VerifiedDownload::start(const QString &url, const QString &sha256, const QString &fileName)
{
    if (running())
        return false;
    const QUrl source(url);
    const QString expected = sha256.trimmed().toLower();
    const QString name = QFileInfo(fileName).fileName();
    if (source.scheme() != QLatin1String("https") || !isValidSha256(expected) || name.isEmpty()
        || name.startsWith(QLatin1Char('.'))) {
        Q_EMIT failed(QStringLiteral("This app has no verifiable download."));
        return false;
    }

    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/downloads");
    QDir().mkpath(dir);
    m_target = dir + QLatin1Char('/') + name;
    QFile::remove(m_target);
    m_file.setFileName(m_target + QStringLiteral(".part"));
    if (!m_file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        Q_EMIT failed(QStringLiteral("Could not save the download."));
        return false;
    }
    m_expected = expected;
    m_hash.reset();
    m_received = 0;
    m_total = 0;

    QNetworkRequest request(source);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setHeader(QNetworkRequest::UserAgentHeader, QByteArrayLiteral("Klevix Center"));
    m_reply = m_net.get(request);
    Q_EMIT runningChanged();

    connect(m_reply, &QNetworkReply::downloadProgress, this, [this](qint64, qint64 total) {
        m_total = total;
        if (total > kMaxSize)
            fail(QStringLiteral("The download is too large."));
    });
    connect(m_reply, &QNetworkReply::readyRead, this, [this]() {
        if (!m_reply)
            return;
        const QByteArray chunk = m_reply->readAll();
        m_hash.addData(chunk);
        m_received += chunk.size();
        if (m_file.write(chunk) != chunk.size()) {
            fail(QStringLiteral("The disk is full or not writable."));
            return;
        }
        if (m_received > kMaxSize) {
            fail(QStringLiteral("The download is too large."));
            return;
        }
        Q_EMIT progressChanged();
    });
    connect(m_reply, &QNetworkReply::finished, this, [this]() {
        if (!m_reply)
            return;
        QNetworkReply *reply = m_reply;
        m_reply.clear();
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            m_file.close();
            QFile::remove(m_file.fileName());
            Q_EMIT runningChanged();
            Q_EMIT failed(reply->error() == QNetworkReply::OperationCanceledError
                              ? QStringLiteral("Download stopped.")
                              : QStringLiteral("The download failed: %1").arg(reply->errorString()));
            return;
        }
        const QByteArray rest = reply->readAll();
        m_hash.addData(rest);
        m_file.write(rest);
        m_file.close();
        Q_EMIT runningChanged();
        const QString actual = QString::fromLatin1(m_hash.result().toHex());
        if (actual != m_expected) {
            QFile::remove(m_file.fileName());
            Q_EMIT failed(QStringLiteral("This app could not be verified: the file is not the one the Klevix store approved. Nothing was installed."));
            return;
        }
        QFile::remove(m_target);
        if (!QFile::rename(m_file.fileName(), m_target)) {
            QFile::remove(m_file.fileName());
            Q_EMIT failed(QStringLiteral("Could not save the download."));
            return;
        }
        Q_EMIT verified(m_target);
    });
    return true;
}

void VerifiedDownload::fail(const QString &reason)
{
    if (m_reply) {
        QNetworkReply *reply = m_reply;
        m_reply.clear();
        reply->disconnect(this);
        reply->abort();
        reply->deleteLater();
    }
    m_file.close();
    QFile::remove(m_file.fileName());
    Q_EMIT runningChanged();
    Q_EMIT failed(reason);
}

void VerifiedDownload::cancel()
{
    if (m_reply)
        m_reply->abort();
}

void VerifiedDownload::discard(const QString &path)
{
    const QString dir = QFileInfo(QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/downloads"))
                            .canonicalFilePath();
    const QFileInfo file(path);
    if (!dir.isEmpty() && file.isFile() && file.canonicalPath() == dir)
        QFile::remove(file.canonicalFilePath());
}
