// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The desktop around the app: dark or light, the accent colour, lite mode,
// the Klevix version, and launching other apps or settings pages.

#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QQmlEngine>

#include <QWindow>

class Desktop : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool dark READ dark NOTIFY themeChanged)
    Q_PROPERTY(QColor accent READ accent NOTIFY themeChanged)
    Q_PROPERTY(bool lite READ lite NOTIFY themeChanged)
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString codename READ codename CONSTANT)
    Q_PROPERTY(QString prettyName READ prettyName CONSTANT)
    Q_PROPERTY(QString userName READ userName CONSTANT)
    Q_PROPERTY(QString realName READ realName CONSTANT)
    Q_PROPERTY(QString hostName READ hostName CONSTANT)
    Q_PROPERTY(QString kernel READ kernel CONSTANT)

public:
    explicit Desktop(QObject *parent = nullptr);

    bool dark() const { return m_dark; }
    QColor accent() const { return m_accent; }
    bool lite() const { return m_lite; }
    QString version() const { return m_release.value(QStringLiteral("VERSION"), QStringLiteral("unknown")); }
    QString codename() const { return m_release.value(QStringLiteral("KLEVIX_CODENAME")); }
    QString prettyName() const { return m_release.value(QStringLiteral("PRETTY_NAME"), QStringLiteral("Klevix")); }
    QString userName() const;
    QString realName() const;
    QString hostName() const;
    QString kernel() const;

    // Start an installed app by its desktop file id ("org.kde.dolphin").
    Q_INVOKABLE bool launch(const QString &desktopId) const;
    // Open a KDE settings page ("kcm_kscreen") in System Settings.
    Q_INVOKABLE bool openSettings(const QString &module) const;
    Q_INVOKABLE bool openUrl(const QString &url) const;
    Q_INVOKABLE bool startDetached(const QString &program, const QStringList &args) const;
    Q_INVOKABLE bool hasProgram(const QString &name) const;
    Q_INVOKABLE bool fileExists(const QString &path) const;
    Q_INVOKABLE QString readFile(const QString &path) const;
    // Write a small file to ~/.local/share/klevix/<name> (name without a path).
    Q_INVOKABLE bool writeDataFile(const QString &name, const QString &text) const;
    Q_INVOKABLE void copyText(const QString &text) const;
    // Blur what is behind a translucent window (off in lite mode).
    Q_INVOKABLE void blurBehind(QWindow *window, bool enable) const;
    Q_INVOKABLE QString formatBytes(double bytes) const;
    Q_INVOKABLE QString formatDuration(double seconds) const;

    // Read a value from a KDE config file in ~/.config (falling back to the
    // Klevix and system defaults).
    Q_INVOKABLE QString readConfig(const QString &file, const QString &group, const QString &key,
                                   const QString &fallback = {}) const;

Q_SIGNALS:
    void themeChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void reloadTheme();

    QMap<QString, QString> m_release;
    QFileSystemWatcher m_watcher;
    bool m_dark = true;
    bool m_lite = false;
    QColor m_accent{0xFF, 0x7A, 0x2F};
};
