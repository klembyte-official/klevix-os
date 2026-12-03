// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "remotelogin.h"

#include <qt6keychain/keychain.h>

#include <QRegularExpression>

namespace {

// The keyring service KRdp reads (krdp server/main.cpp).
const QString kService = QStringLiteral("KRDP");

// KRdp reads the key as Latin-1; refuse names it could not match.
bool validUser(const QString &user)
{
    static const QRegularExpression name(QStringLiteral("^[a-z_][a-z0-9_.-]{0,31}$"));
    return name.match(user).hasMatch();
}

} // namespace

RemoteLogin::RemoteLogin(QObject *parent)
    : QObject(parent)
{
}

void RemoteLogin::store(const QString &user, const QString &password)
{
    if (!validUser(user)) {
        Q_EMIT stored(user, false, QStringLiteral("“%1” isn't a valid user name.").arg(user));
        return;
    }
    if (password.size() < 8) {
        Q_EMIT stored(user, false, QStringLiteral("Use a password of at least 8 characters."));
        return;
    }
    auto *job = new QKeychain::WritePasswordJob(kService, this);
    job->setAutoDelete(true);
    job->setKey(user);
    job->setTextData(password);
    connect(job, &QKeychain::Job::finished, this, [this, job, user](QKeychain::Job *) {
        const bool ok = job->error() == QKeychain::NoError;
        Q_EMIT stored(user, ok, ok ? QString() : QStringLiteral("The keyring didn't accept the password: %1").arg(job->errorString()));
    });
    job->start();
}

void RemoteLogin::check(const QString &user)
{
    if (!validUser(user)) {
        Q_EMIT checked(user, false);
        return;
    }
    auto *job = new QKeychain::ReadPasswordJob(kService, this);
    job->setAutoDelete(true);
    job->setKey(user);
    connect(job, &QKeychain::Job::finished, this, [this, job, user](QKeychain::Job *) {
        Q_EMIT checked(user, job->error() == QKeychain::NoError && !job->textData().isEmpty());
    });
    job->start();
}

void RemoteLogin::remove(const QString &user)
{
    if (!validUser(user)) {
        Q_EMIT removed(user, false);
        return;
    }
    auto *job = new QKeychain::DeletePasswordJob(kService, this);
    job->setAutoDelete(true);
    job->setKey(user);
    connect(job, &QKeychain::Job::finished, this, [this, job, user](QKeychain::Job *) {
        Q_EMIT removed(user, job->error() == QKeychain::NoError || job->error() == QKeychain::EntryNotFound);
    });
    job->start();
}
