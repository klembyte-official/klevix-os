// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The remote desktop sign-in: KDE's RDP server (KRdp) reads the password of
// each allowed user from the keyring (service "KRDP", key = user name), and
// the list of user names from krdpserverrc. This stores and checks the
// password the same way, so Klevix Settings can set it without KDE's own
// settings module.

#pragma once

#include <QObject>
#include <QQmlEngine>

class RemoteLogin : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit RemoteLogin(QObject *parent = nullptr);

    // Store the password; emits stored() when done.
    Q_INVOKABLE void store(const QString &user, const QString &password);
    // Look whether a password is stored; emits checked() when done. Opens the
    // keyring, so only call it once remote desktop is in use.
    Q_INVOKABLE void check(const QString &user);
    // Remove the stored password; emits removed() when done.
    Q_INVOKABLE void remove(const QString &user);

Q_SIGNALS:
    void stored(const QString &user, bool ok, const QString &error);
    void checked(const QString &user, bool exists);
    void removed(const QString &user, bool ok);
};
