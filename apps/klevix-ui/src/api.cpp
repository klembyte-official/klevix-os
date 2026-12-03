// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "api.h"

#include <qt6keychain/keychain.h>

#include <QCoreApplication>
#include <QDateTime>
#include <QFile>
#include <QJSEngine>
#include <QJsonDocument>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QSysInfo>
#include <QUrl>

namespace {

const QString kService = QStringLiteral("Klevix");
const QString kTokenKey = QStringLiteral("device-token");
constexpr int kMaxResponse = 8 * 1024 * 1024;

// Shared by every Klevix app (~/.config/klevix/account.conf): only whether
// this user is signed in, never the token itself.
QSettings accountSettings()
{
    return QSettings(QStringLiteral("klevix"), QStringLiteral("account"));
}

QByteArray userAgent()
{
    QString version = QStringLiteral("unknown");
    QFile file(QStringLiteral("/etc/os-release"));
    if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        while (!file.atEnd()) {
            const QString line = QString::fromUtf8(file.readLine()).trimmed();
            if (line.startsWith(QLatin1String("VERSION_ID=")))
                version = line.mid(11).remove(QLatin1Char('"'));
        }
    }
    return QStringLiteral("Klevix/%1 (%2)").arg(version, QCoreApplication::applicationName()).toUtf8();
}

} // namespace

Api::Api(QObject *parent)
    : QObject(parent)
    , m_base(qEnvironmentVariable("KLEVIX_API_URL", QStringLiteral("https://klevix.klembyte.com/api/v1")))
{
    m_net.setTransferTimeout(30000);
    m_poll.setSingleShot(true);
    connect(&m_poll, &QTimer::timeout, this, &Api::pollToken);

    // Only open the keyring when this user has signed in before: reading it
    // otherwise makes KWallet ask to create a wallet the moment an app starts.
    if (!accountSettings().value(QStringLiteral("signedIn"), false).toBool()) {
        m_ready = true;
        return;
    }
    auto *job = new QKeychain::ReadPasswordJob(kService, this);
    job->setAutoDelete(true);
    job->setKey(kTokenKey);
    connect(job, &QKeychain::Job::finished, this, [this, job](QKeychain::Job *) {
        if (job->error() == QKeychain::NoError && !job->textData().isEmpty()) {
            m_token = job->textData();
            refreshUser();
        }
        m_ready = true;
        Q_EMIT accountChanged();
    });
    job->start();
}

bool Api::hasRole(const QString &role) const
{
    return m_user.value(QStringLiteral("roles")).toStringList().contains(role);
}

void Api::get(const QString &path, const QJSValue &callback)
{
    send("GET", path, QVariant(), callback);
}

void Api::post(const QString &path, const QVariant &body, const QJSValue &callback)
{
    send("POST", path, body, callback);
}

void Api::send(const QByteArray &verb, const QString &path, const QVariant &body, const QJSValue &callback)
{
    const bool external = path.startsWith(QLatin1String("https://"));
    const QUrl url(external ? path : m_base + path);
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, userAgent());
    request.setRawHeader("Accept", "application/json");
    // The device token must never follow a redirect to another host.
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         external ? QNetworkRequest::NoLessSafeRedirectPolicy : QNetworkRequest::SameOriginRedirectPolicy);
    if (!external && !m_token.isEmpty())
        request.setRawHeader("Authorization", "Bearer " + m_token.toUtf8());

    QNetworkReply *reply;
    if (verb == "POST") {
        QVariant payload = body;
        if (payload.userType() == qMetaTypeId<QJSValue>())
            payload = payload.value<QJSValue>().toVariant();
        request.setHeader(QNetworkRequest::ContentTypeHeader, QByteArrayLiteral("application/json"));
        reply = m_net.post(request, QJsonDocument::fromVariant(payload).toJson(QJsonDocument::Compact));
    } else {
        reply = m_net.get(request);
    }
    const bool withToken = !external && !m_token.isEmpty();
    connect(reply, &QNetworkReply::finished, this, [this, reply, callback, withToken]() {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray raw = reply->read(kMaxResponse);
        QVariant data;
        if (!raw.isEmpty())
            data = QJsonDocument::fromJson(raw).toVariant();
        if (status == 401 && withToken)
            clearAccount(); // the device was removed on the website
        const bool ok = reply->error() == QNetworkReply::NoError && status >= 200 && status < 300;
        if (callback.isCallable()) {
            QJSEngine *engine = qjsEngine(this);
            if (!engine)
                return;
            QJSValue(callback).call({QJSValue(ok), QJSValue(status), engine->toScriptValue(data)});
        }
    });
}

void Api::setLogin(const QString &state, const QString &error)
{
    m_loginState = state;
    m_loginError = error;
    Q_EMIT loginChanged();
}

void Api::startSignIn()
{
    m_poll.stop();
    m_deviceCode.clear();
    const int generation = ++m_loginGeneration;
    setLogin(QStringLiteral("starting"));
    QVariantMap body;
    body.insert(QStringLiteral("device_name"), QSysInfo::machineHostName());
    QNetworkRequest request(QUrl(m_base + QStringLiteral("/device/code")));
    request.setHeader(QNetworkRequest::UserAgentHeader, userAgent());
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::SameOriginRedirectPolicy);
    request.setHeader(QNetworkRequest::ContentTypeHeader, QByteArrayLiteral("application/json"));
    QNetworkReply *reply = m_net.post(request, QJsonDocument::fromVariant(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, generation]() {
        reply->deleteLater();
        if (generation != m_loginGeneration || m_loginState != QLatin1String("starting"))
            return; // cancelled, or started again, meanwhile
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QVariantMap data = QJsonDocument::fromJson(reply->read(kMaxResponse)).toVariant().toMap();
        if (status != 200 || data.value(QStringLiteral("device_code")).toString().isEmpty()) {
            setLogin(QStringLiteral("error"), status == 429 ? QStringLiteral("Too many attempts. Try again in a few minutes.")
                                                            : QStringLiteral("Could not reach klevix.klembyte.com."));
            return;
        }
        m_deviceCode = data.value(QStringLiteral("device_code")).toString();
        m_userCode = data.value(QStringLiteral("user_code")).toString();
        m_verificationUri = data.value(QStringLiteral("verification_uri")).toString();
        m_verificationUriComplete = data.value(QStringLiteral("verification_uri_complete")).toString();
        m_loginDeadline = QDateTime::currentSecsSinceEpoch() + data.value(QStringLiteral("expires_in"), 900).toInt();
        m_poll.setInterval(std::max(5, data.value(QStringLiteral("interval"), 5).toInt()) * 1000);
        m_poll.start();
        setLogin(QStringLiteral("waiting"));
    });
}

void Api::cancelSignIn()
{
    ++m_loginGeneration;
    m_poll.stop();
    m_deviceCode.clear();
    m_userCode.clear();
    setLogin(QStringLiteral("idle"));
}

void Api::pollToken()
{
    if (m_deviceCode.isEmpty())
        return;
    if (QDateTime::currentSecsSinceEpoch() > m_loginDeadline) {
        setLogin(QStringLiteral("error"), QStringLiteral("The code expired. Start again."));
        return;
    }
    QVariantMap body;
    body.insert(QStringLiteral("device_code"), m_deviceCode);
    QNetworkRequest request(QUrl(m_base + QStringLiteral("/device/token")));
    request.setHeader(QNetworkRequest::UserAgentHeader, userAgent());
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::SameOriginRedirectPolicy);
    request.setHeader(QNetworkRequest::ContentTypeHeader, QByteArrayLiteral("application/json"));
    QNetworkReply *reply = m_net.post(request, QJsonDocument::fromVariant(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        if (m_deviceCode.isEmpty())
            return; // cancelled meanwhile
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QVariantMap data = QJsonDocument::fromJson(reply->read(kMaxResponse)).toVariant().toMap();
        if (status == 200 && !data.value(QStringLiteral("access_token")).toString().isEmpty()) {
            m_deviceCode.clear();
            m_user = data.value(QStringLiteral("user")).toMap();
            storeToken(data.value(QStringLiteral("access_token")).toString());
            setLogin(QStringLiteral("done"));
            return;
        }
        const QString code = data.value(QStringLiteral("error")).toMap().value(QStringLiteral("code")).toString();
        if (code == QLatin1String("access_denied")) {
            m_deviceCode.clear();
            setLogin(QStringLiteral("error"), QStringLiteral("Sign-in was declined."));
        } else if (code == QLatin1String("expired_token")) {
            m_deviceCode.clear();
            setLogin(QStringLiteral("error"), QStringLiteral("The code expired. Start again."));
        } else {
            if (code == QLatin1String("slow_down") || status == 429)
                m_poll.setInterval(m_poll.interval() + 5000);
            m_poll.start(); // authorization_pending, or a network hiccup
        }
    });
}

void Api::storeToken(const QString &token)
{
    m_token = token;
    Q_EMIT accountChanged();
    auto *job = new QKeychain::WritePasswordJob(kService, this);
    job->setAutoDelete(true);
    job->setKey(kTokenKey);
    job->setTextData(token);
    job->start();
    accountSettings().setValue(QStringLiteral("signedIn"), true);
}

void Api::clearAccount()
{
    m_token.clear();
    m_user.clear();
    Q_EMIT accountChanged();
    if (!accountSettings().value(QStringLiteral("signedIn"), false).toBool())
        return;
    accountSettings().setValue(QStringLiteral("signedIn"), false);
    auto *job = new QKeychain::DeletePasswordJob(kService, this);
    job->setAutoDelete(true);
    job->setKey(kTokenKey);
    job->start();
}

void Api::signOut()
{
    if (m_token.isEmpty())
        return;
    QNetworkRequest request(QUrl(m_base + QStringLiteral("/device/logout")));
    request.setHeader(QNetworkRequest::UserAgentHeader, userAgent());
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::SameOriginRedirectPolicy);
    request.setRawHeader("Authorization", "Bearer " + m_token.toUtf8());
    QNetworkReply *reply = m_net.post(request, QByteArray());
    connect(reply, &QNetworkReply::finished, reply, &QObject::deleteLater);
    clearAccount();
    setLogin(QStringLiteral("idle"));
}

void Api::refreshUser()
{
    QNetworkRequest request(QUrl(m_base + QStringLiteral("/me")));
    request.setHeader(QNetworkRequest::UserAgentHeader, userAgent());
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::SameOriginRedirectPolicy);
    request.setRawHeader("Accept", "application/json");
    request.setRawHeader("Authorization", "Bearer " + m_token.toUtf8());
    QNetworkReply *reply = m_net.get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 401) {
            clearAccount(); // the device was removed on the website
            return;
        }
        if (status != 200)
            return; // offline: keep the account, try again next start
        const QVariantMap data = QJsonDocument::fromJson(reply->read(kMaxResponse)).toVariant().toMap();
        m_user = data.contains(QStringLiteral("user")) ? data.value(QStringLiteral("user")).toMap() : data;
        Q_EMIT accountChanged();
    });
}
