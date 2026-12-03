// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The places in the sidebar: the user's folders (XDG user directories) and
// the mounted drives. Drives update when something is mounted or unmounted
// (the kernel signals /proc/self/mounts; nothing polls). Removable drives
// can be ejected (unmounted and powered off through udisks).

#pragma once

#include <QHash>
#include <QObject>
#include <QQmlEngine>
#include <QVariantList>

class QSocketNotifier;

class Places : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QString home READ home CONSTANT)
    // [{ key, label, icon, path }]
    Q_PROPERTY(QVariantList folders READ folders CONSTANT)
    // [{ name, path, device, icon, removable, total, free }]
    Q_PROPERTY(QVariantList drives READ drives NOTIFY drivesChanged)

public:
    explicit Places(QObject *parent = nullptr);
    ~Places() override;

    static QString homePath();
    // XDG user folders -> their icon ("folder-documents").
    static const QHash<QString, QString> &specialFolderIcons();

    QString home() const { return homePath(); }
    QVariantList folders() const;
    QVariantList drives() const { return m_drives; }

    // A friendly name: "Home", "Documents", a drive's label, else the folder name.
    Q_INVOKABLE QString displayName(const QString &path) const;
    Q_INVOKABLE QString iconFor(const QString &path) const;
    // The breadcrumb of a path: [{ label, path }], starting at Home or the
    // drive that holds it.
    Q_INVOKABLE QVariantList crumbs(const QString &path) const;
    // { free, total, name } of the drive that holds the path.
    Q_INVOKABLE QVariantMap space(const QString &path) const;
    Q_INVOKABLE void eject(const QString &mountPath);

Q_SIGNALS:
    void drivesChanged();
    void ejectFinished(bool ok, const QString &message);

private:
    void refreshDrives();

    QVariantList m_drives;
    int m_mountsFd = -1;
    QSocketNotifier *m_notifier = nullptr;
};
