#ifndef JIMAKUCLIENT_H
#define JIMAKUCLIENT_H

#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

#include <functional>

/**
 * @brief Japanese subtitles from jimaku.cc (its API needs a free account's key).
 *
 * Self-contained: options live in the QSettings group "jimaku", the key is
 * read from jimaku_token.txt in Memento's config folder (never part of the
 * repository), and which file was downloaded for which video is kept in
 * jimaku_files.json in the same folder.
 */
class JimakuClient : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY optionsChanged)

public:
    explicit JimakuClient(QObject *parent = nullptr);

    /**
     * @brief Fetch a subtitle by itself when a video has no Japanese one.
     */
    bool enabled() const;
    void setEnabled(bool value);

    /**
     * @brief true when the key file exists and is not empty.
     */
    Q_INVOKABLE bool hasToken() const;

    /**
     * @brief Saves the API key to jimaku_token.txt.
     */
    Q_INVOKABLE void setToken(const QString &token);

    /**
     * @brief Finds shows by AniList id, or by title when the id is 0.
     * Emits entriesReady.
     */
    Q_INVOKABLE void findEntries(const QString &tag, int aniListId, const QString &title);

    /**
     * @brief Lists a show's files, of one episode or (episode < 0) all.
     * Emits filesReady.
     */
    Q_INVOKABLE void listFiles(const QString &tag, int entryId, int episode);

    /**
     * @brief Downloads a file to `to` and remembers it for the video. Only
     * ever replaces a file this class downloaded. Emits downloaded.
     */
    Q_INVOKABLE void download(const QString &tag, const QString &url, const QString &name,
                              const QString &video, const QString &to);

    /**
     * @brief The Jimaku file in use for a video: { name, path }, empty if
     * there is none or the file is gone.
     */
    Q_INVOKABLE QVariantMap usedFor(const QString &video) const;

    /**
     * @brief true if nothing is at the path, or a file downloaded here.
     */
    Q_INVOKABLE bool canWrite(const QString &path) const;

signals:
    void optionsChanged();

    /* [{ id, name, japanese, english, anilistId }] */
    void entriesReady(const QString &tag, bool success, const QVariantList &entries, const QString &error);

    /* [{ name, url, size }] */
    void filesReady(const QString &tag, bool success, const QVariantList &files, const QString &error);

    void downloaded(const QString &tag, bool success, const QString &path, const QString &error);

private:
    using Callback = std::function<void(bool ok, const QByteArray &body, const QString &error)>;

    QString token() const;
    void get(const QUrl &url, bool withKey, Callback callback);
    QVariantMap loadUsed() const;
    bool saveUsed(const QVariantMap &used) const;

    QNetworkAccessManager m_manager;
};

#endif // JIMAKUCLIENT_H
