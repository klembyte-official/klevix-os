// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

#include "fileclipboard.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QMimeData>
#include <QUrl>

namespace {

const QString gnomeFormat = QStringLiteral("x-special/gnome-copied-files");
const QString kdeCutFormat = QStringLiteral("application/x-kde-cutselection");

} // namespace

FileClipboard::FileClipboard(QObject *parent)
    : QObject(parent)
{
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &FileClipboard::refresh);
    refresh();
}

QStringList FileClipboard::read(bool *cut)
{
    *cut = false;
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (!data)
        return {};
    QStringList paths;
    QList<QUrl> urls = data->urls();
    if (data->hasFormat(gnomeFormat)) {
        // "copy" or "cut", then one URL per line.
        const QList<QByteArray> lines = data->data(gnomeFormat).split('\n');
        if (!lines.isEmpty())
            *cut = lines.constFirst().trimmed() == "cut";
        if (urls.isEmpty())
            for (qsizetype i = 1; i < lines.size(); ++i)
                if (!lines.at(i).trimmed().isEmpty())
                    urls.append(QUrl::fromEncoded(lines.at(i).trimmed()));
    }
    if (data->hasFormat(kdeCutFormat))
        *cut = data->data(kdeCutFormat).startsWith('1');
    for (const QUrl &url : std::as_const(urls))
        if (url.isLocalFile())
            paths.append(url.toLocalFile());
    return paths;
}

void FileClipboard::clearIfCut()
{
    bool cut = false;
    read(&cut);
    if (cut)
        QGuiApplication::clipboard()->clear();
}

void FileClipboard::copy(const QStringList &paths)
{
    put(paths, false);
}

void FileClipboard::cut(const QStringList &paths)
{
    put(paths, true);
}

void FileClipboard::copyText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

void FileClipboard::put(const QStringList &paths, bool cut)
{
    if (paths.isEmpty())
        return;
    QList<QUrl> urls;
    QByteArray gnome = cut ? "cut" : "copy";
    for (const QString &path : paths) {
        const QUrl url = QUrl::fromLocalFile(path);
        urls.append(url);
        gnome += '\n' + url.toEncoded();
    }
    auto *data = new QMimeData;
    data->setUrls(urls);
    data->setText(paths.join(QLatin1Char('\n')));
    data->setData(gnomeFormat, gnome);
    data->setData(kdeCutFormat, cut ? "1" : "0");
    QGuiApplication::clipboard()->setMimeData(data);
    // Some platforms (offscreen) do not signal their own changes.
    refresh();
}

void FileClipboard::refresh()
{
    bool cut = false;
    const QStringList paths = read(&cut);
    if (paths != m_paths || cut != m_cut) {
        m_paths = paths;
        m_cut = cut;
        Q_EMIT changed();
    }
}
