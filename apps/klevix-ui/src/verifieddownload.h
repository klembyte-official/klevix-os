// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Download a file and check it against the SHA256 the Klevix website pinned
// (docs/website/api-center.md). The file is hashed while it downloads; on a
// mismatch it is deleted and `failed` is emitted. Only a verified file is
// ever handed on for installing.

#pragma once

#include <QCryptographicHash>
#include <QFile>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QQmlEngine>

class QNetworkReply;

class VerifiedDownload : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(double received READ received NOTIFY progressChanged)
    Q_PROPERTY(double total READ total NOTIFY progressChanged)

public:
    explicit VerifiedDownload(QObject *parent = nullptr);
    ~VerifiedDownload() override;

    bool running() const { return !m_reply.isNull(); }
    double progress() const { return m_total > 0 ? double(m_received) / double(m_total) : 0; }
    double received() const { return double(m_received); }
    double total() const { return double(m_total); }

    // fileName is a plain name ("ember-notes.flatpak"); the file goes to the
    // app's cache directory.
    Q_INVOKABLE bool start(const QString &url, const QString &sha256, const QString &fileName);
    Q_INVOKABLE void cancel();
    // Remove a verified file once it is installed.
    Q_INVOKABLE void discard(const QString &path);

    static bool isValidSha256(const QString &hex);

Q_SIGNALS:
    void runningChanged();
    void progressChanged();
    void verified(const QString &path);
    void failed(const QString &reason);

private:
    void fail(const QString &reason);

    QNetworkAccessManager m_net;
    QPointer<QNetworkReply> m_reply;
    QFile m_file;
    QCryptographicHash m_hash{QCryptographicHash::Sha256};
    QString m_expected;
    QString m_target;
    qint64 m_received = 0;
    qint64 m_total = 0;
};
