#include "jimakuclient.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QSettings>
#include <QUrl>
#include <QUrlQuery>

#include "util/directoryutils.h"

namespace
{
constexpr const char *GROUP = "jimaku";
constexpr const char *HOST = "jimaku.cc";
constexpr const char *API = "https://jimaku.cc/api";
constexpr int TIMEOUT_MS = 20000;
/* Text subtitles are well under 1 MB; typeset .ass files can be a few */
constexpr qint64 MAX_BYTES = 20 * 1024 * 1024;

QString configFile(const QString &name)
{
    return QDir(DirectoryUtils::getConfigDir()).filePath(name);
}

QString key(const QString &path)
{
    return QDir::cleanPath(QDir::fromNativeSeparators(path)).toLower();
}
}

JimakuClient::JimakuClient(QObject *parent) : QObject(parent)
{
    m_manager.setTransferTimeout(TIMEOUT_MS);
}

bool JimakuClient::enabled() const
{
    QSettings settings;
    settings.beginGroup(GROUP);
    return settings.value("enabled", true).toBool();
}

void JimakuClient::setEnabled(bool value)
{
    QSettings settings;
    settings.beginGroup(GROUP);
    settings.setValue("enabled", value);
    emit optionsChanged();
}

QString JimakuClient::token() const
{
    QFile file(configFile("jimaku_token.txt"));
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
    {
        return {};
    }
    QString text = QString::fromUtf8(file.readAll());
    /* Notepad can put a byte order mark in front */
    text.remove(QChar(0xFEFF));
    return text.trimmed();
}

bool JimakuClient::hasToken() const
{
    return !token().isEmpty();
}

void JimakuClient::setToken(const QString &token)
{
    QFile file(configFile("jimaku_token.txt"));
    if (file.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
    {
        file.write(token.trimmed().toUtf8());
    }
    file.close();
    emit optionsChanged();
}

void JimakuClient::get(const QUrl &url, bool withKey, Callback callback)
{
    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, "Memento");
    /* Never follow a redirect to another site */
    req.setAttribute(
        QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::SameOriginRedirectPolicy);
    if (withKey)
    {
        req.setRawHeader("Authorization", token().toUtf8());
    }

    QNetworkReply *reply = m_manager.get(req);
    connect(reply, &QNetworkReply::downloadProgress, this, [reply](qint64 received, qint64) {
        if (received > MAX_BYTES)
        {
            reply->abort();
        }
    });
    connect(reply, &QNetworkReply::finished, this, [reply, callback] {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (reply->error() == QNetworkReply::NoError && status >= 200 && status < 300)
        {
            callback(true, reply->readAll(), {});
            return;
        }
        QString error;
        if (status == 401 || status == 403)
        {
            error = tr("Jimaku refused the key (Settings > Subtitles > Behaviour).");
        }
        else if (status == 429)
        {
            error = tr("Jimaku: too many requests, try again in a minute.");
        }
        else if (status > 0)
        {
            error = tr("Jimaku error (HTTP %1).").arg(status);
        }
        else
        {
            error = tr("Could not reach Jimaku: %1").arg(reply->errorString());
        }
        callback(false, {}, error);
    });
}

void JimakuClient::findEntries(const QString &tag, int aniListId, const QString &title)
{
    QUrlQuery query;
    if (aniListId > 0)
    {
        query.addQueryItem("anilist_id", QString::number(aniListId));
    }
    else
    {
        query.addQueryItem(
            "query", QString::fromLatin1(QUrl::toPercentEncoding(title.trimmed())));
    }
    QUrl url(QString::fromLatin1(API) + "/entries/search");
    url.setQuery(query);

    get(url, true, [this, tag](bool ok, const QByteArray &body, const QString &error) {
        QVariantList entries;
        for (const auto &item : QJsonDocument::fromJson(body).array())
        {
            const QJsonObject o = item.toObject();
            entries << QVariantMap{
                {"id", o.value("id").toInt()},
                {"name", o.value("name").toString()},
                {"japanese", o.value("japanese_name").toString()},
                {"english", o.value("english_name").toString()},
                {"anilistId", o.value("anilist_id").toInt()},
            };
        }
        emit entriesReady(tag, ok, entries, error);
    });
}

void JimakuClient::listFiles(const QString &tag, int entryId, int episode)
{
    QUrl url(QString::fromLatin1(API) + QStringLiteral("/entries/%1/files").arg(entryId));
    if (episode >= 0)
    {
        QUrlQuery query;
        query.addQueryItem("episode", QString::number(episode));
        url.setQuery(query);
    }

    get(url, true, [this, tag](bool ok, const QByteArray &body, const QString &error) {
        QVariantList files;
        for (const auto &item : QJsonDocument::fromJson(body).array())
        {
            const QJsonObject o = item.toObject();
            files << QVariantMap{
                {"name", o.value("name").toString()},
                {"url", o.value("url").toString()},
                {"size", o.value("size").toDouble()},
            };
        }
        emit filesReady(tag, ok, files, error);
    });
}

QVariantMap JimakuClient::loadUsed() const
{
    QFile file(configFile("jimaku_files.json"));
    if (!file.open(QIODevice::ReadOnly))
    {
        return {};
    }
    return QJsonDocument::fromJson(file.readAll()).object().toVariantMap();
}

bool JimakuClient::saveUsed(const QVariantMap &used) const
{
    QSaveFile file(configFile("jimaku_files.json"));
    if (!file.open(QIODevice::WriteOnly))
    {
        return false;
    }
    file.write(QJsonDocument(QJsonObject::fromVariantMap(used)).toJson());
    return file.commit();
}

QVariantMap JimakuClient::usedFor(const QString &video) const
{
    const QVariantMap entry = loadUsed().value(key(video)).toMap();
    return QFileInfo::exists(entry.value("path").toString()) ? entry : QVariantMap();
}

bool JimakuClient::canWrite(const QString &path) const
{
    if (!QFileInfo::exists(path))
    {
        return true;
    }
    const QVariantMap used = loadUsed();
    for (const QVariant &entry : used)
    {
        if (key(entry.toMap().value("path").toString()) == key(path))
        {
            return true;
        }
    }
    return false;
}

void JimakuClient::download(
    const QString &tag, const QString &url, const QString &name,
    const QString &video, const QString &to)
{
    const QUrl source(url);
    if (source.scheme() != "https" || source.host() != QLatin1String(HOST))
    {
        emit downloaded(tag, false, {}, tr("Jimaku sent an unexpected address."));
        return;
    }

    get(source, false, [this, tag, name, video, to](
            bool ok, const QByteArray &body, const QString &error) {
        if (!ok)
        {
            emit downloaded(tag, false, {}, error);
            return;
        }
        if (body.trimmed().isEmpty() || body.trimmed().left(9).toLower() == "<!doctype")
        {
            emit downloaded(tag, false, {}, tr("Jimaku sent something that isn't a subtitle."));
            return;
        }
        if (!canWrite(to))
        {
            emit downloaded(tag, false, {}, tr("%1 already exists").arg(QFileInfo(to).fileName()));
            return;
        }
        const QString before = usedFor(video).value("path").toString();

        QSaveFile file(to);
        if (!file.open(QIODevice::WriteOnly) || file.write(body) != body.size() || !file.commit())
        {
            emit downloaded(tag, false, {}, tr("Could not save the subtitle: %1").arg(file.errorString()));
            return;
        }

        QVariantMap used = loadUsed();
        used[key(video)] = QVariantMap{{"name", name}, {"path", to}};
        const bool saved = saveUsed(used);
        /* The one it replaces, when that had another ending (.ass -> .srt).
         * Only a file in the record, so one downloaded here. */
        if (saved && !before.isEmpty() && key(before) != key(to))
        {
            QFile::remove(before);
        }
        emit downloaded(tag, true, to, {});
    });
}
