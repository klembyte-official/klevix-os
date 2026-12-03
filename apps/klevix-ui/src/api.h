// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The Klevix website API (docs/website/api.md): JSON requests, and the
// Klevix account through the device-code login. The device token lives in
// the system keyring (KWallet through the Secret Service), never in a file.
// A 401 on any call means the device was removed on the website: the app
// signs out locally.

#pragma once

#include <QJSValue>
#include <QNetworkAccessManager>
#include <QObject>
#include <QQmlEngine>
#include <QTimer>
#include <QVariantMap>

class Api : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QString baseUrl READ baseUrl CONSTANT)
    Q_PROPERTY(bool ready READ ready NOTIFY accountChanged)
    Q_PROPERTY(bool signedIn READ signedIn NOTIFY accountChanged)
    Q_PROPERTY(QVariantMap user READ user NOTIFY accountChanged)
    Q_PROPERTY(QString loginState READ loginState NOTIFY loginChanged)
    Q_PROPERTY(QString loginError READ loginError NOTIFY loginChanged)
    Q_PROPERTY(QString userCode READ userCode NOTIFY loginChanged)
    Q_PROPERTY(QString verificationUri READ verificationUri NOTIFY loginChanged)
    Q_PROPERTY(QString verificationUriComplete READ verificationUriComplete NOTIFY loginChanged)

public:
    explicit Api(QObject *parent = nullptr);

    QString baseUrl() const { return m_base; }
    bool ready() const { return m_ready; }
    bool signedIn() const { return !m_token.isEmpty(); }
    QVariantMap user() const { return m_user; }
    QString loginState() const { return m_loginState; }
    QString loginError() const { return m_loginError; }
    QString userCode() const { return m_userCode; }
    QString verificationUri() const { return m_verificationUri; }
    QString verificationUriComplete() const { return m_verificationUriComplete; }

    // path is relative to baseUrl ("/center/apps?page=1") or a full https URL
    // (other services, sent without the token). callback(ok, status, data).
    Q_INVOKABLE void get(const QString &path, const QJSValue &callback);
    Q_INVOKABLE void post(const QString &path, const QVariant &body, const QJSValue &callback);

    Q_INVOKABLE void startSignIn();
    Q_INVOKABLE void cancelSignIn();
    Q_INVOKABLE void signOut();
    Q_INVOKABLE bool hasRole(const QString &role) const;

Q_SIGNALS:
    void accountChanged();
    void loginChanged();

private:
    void send(const QByteArray &verb, const QString &path, const QVariant &body, const QJSValue &callback);
    void pollToken();
    void setLogin(const QString &state, const QString &error = {});
    void storeToken(const QString &token);
    void clearAccount();
    void refreshUser();

    QNetworkAccessManager m_net;
    QString m_base;
    QString m_token;
    QVariantMap m_user;
    bool m_ready = false;

    QString m_loginState = QStringLiteral("idle"); // idle, starting, waiting, done, error
    QString m_loginError;
    QString m_deviceCode;
    QString m_userCode;
    QString m_verificationUri;
    QString m_verificationUriComplete;
    QTimer m_poll;
    qint64 m_loginDeadline = 0;
    int m_loginGeneration = 0;
};
