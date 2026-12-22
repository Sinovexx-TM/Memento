import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

import "../util/Jimaku.js" as Jimaku

/* Japanese subtitles from jimaku.cc for the open video.
 * - autoFetch(): the best file for the episode, only when it is clear.
 * - openBrowser(): every file, best first; a click swaps it in. Shows can be
 *   searched by title when the AniList match is missing or wrong.
 * The picking is in util/Jimaku.js, the network in JimakuClient. */
Dialog {
    id: root

    required property var player

    /* The open video: path, file name, folder, AniList entry (or null) */
    property string video: ""
    property string videoName: ""
    property string folder: ""
    property var media: null

    property var entries: []
    property var entry: null
    property var files: []
    property int skipped: 0
    property bool allEpisodes: false
    property bool busy: false
    property string error: ""
    property string usedName: ""
    /* Showing search results instead of files */
    property bool choosingShow: false

    /* Answers carry the tag of their question; older ones are dropped */
    property int round: 0
    property string autoTag: ""
    property string autoVideo: ""

    readonly property var episode: Jimaku.episodeOf(root.videoName, root.media)

    function setVideo(path, name, folder, media) {
        root.video = path;
        root.videoName = name;
        root.folder = folder;
        root.media = media;
    }

    function wholeEpisode(e) {
        return e.kind === "episode" && Math.floor(e.ep) === e.ep ? e.ep : -1;
    }

    function autoFetch(path, name, folder, media) {
        if (!media || !media.id || Jimaku.episodeOf(name, media).kind === "none") {
            return;
        }
        /* The browser is open for another video: that one goes first */
        if (root.visible) {
            return;
        }
        root.setVideo(path, name, folder, media);
        ++root.round;
        root.autoTag = `auto:${root.round}`;
        root.autoVideo = path;
        JimakuClient.findEntries(root.autoTag, media.id, "");
    }

    function openBrowser(path, name, folder, media) {
        root.setVideo(path, name, folder, media);
        root.autoTag = "";
        root.error = "";
        root.files = [];
        root.entries = [];
        root.entry = null;
        root.skipped = 0;
        root.allEpisodes = false;
        root.choosingShow = false;
        root.usedName = JimakuClient.usedFor(path).name ?? "";
        searchField.text = media ? (media.title ?? "") : root.guessTitle(name);
        root.open();
        if (!JimakuClient.hasToken()) {
            root.error = qsTr("Add your Jimaku key first: Settings > Subtitles > Behaviour.");
            return;
        }
        if (media && media.id) {
            root.find(media.id, "");
        } else {
            root.search();
        }
    }

    function guessTitle(name) {
        return Utils.parseMediaInfo(root.video, name).title;
    }

    function nextTag() {
        ++root.round;
        root.busy = true;
        root.error = "";
        return `browse:${root.round}`;
    }

    function find(aniListId, title) {
        JimakuClient.findEntries(root.nextTag(), aniListId, title);
    }

    function search() {
        if (searchField.text.trim().length > 0) {
            root.choosingShow = true;
            root.find(0, searchField.text);
        }
    }

    function showEntry(entry) {
        root.entry = entry;
        root.choosingShow = false;
        root.loadFiles();
    }

    function loadFiles() {
        root.files = [];
        root.skipped = 0;
        JimakuClient.listFiles(root.nextTag(), root.entry.id,
                               root.allEpisodes ? -1 : root.wholeEpisode(root.episode));
    }

    function fetch(tag, file) {
        /* Never over a subtitle of the user's own: save beside it */
        let to = root.folder + "/" + Jimaku.saveName(root.videoName, file.ext);
        if (!JimakuClient.canWrite(to)) {
            to = root.folder + "/" + Jimaku.saveName(root.videoName, file.ext, ".jimaku");
        }
        JimakuClient.download(tag, file.url, file.name, root.video, to);
    }

    /* Take out this video's earlier Jimaku track, then load the new file */
    function load(path) {
        const norm = p => String(p || "").replace(/\\/g, "/").toLowerCase();
        const stem = p => norm(p).replace(/\.[^.\/]*$/, "");
        const tracks = root.player.state.subtitleTracks;
        const old = [];
        for (let i = 0; i < tracks.length; ++i) {
            if (tracks[i].external && stem(tracks[i].externalFilename) === stem(path)) {
                old.push(String(tracks[i].id));
            }
        }
        old.forEach(id => root.player.controller.command(["sub-remove", id]));
        root.player.controller.loadSubtitle(path);
    }

    function handleEntries(tag, success, entries, error) {
        if (tag === root.autoTag && tag.length > 0) {
            if (!success) {
                root.player.controller.showText(error);
            } else if (entries.length === 0) {
                root.player.controller.showText(qsTr("Jimaku has no subtitles for this show"));
            } else {
                root.entry = entries[0];
                JimakuClient.listFiles(tag, entries[0].id, root.wholeEpisode(root.episode));
            }
            return;
        }
        if (tag !== `browse:${root.round}`) {
            return;
        }
        root.busy = false;
        root.error = error;
        if (!success) {
            return;
        }
        if (root.choosingShow) {
            root.entries = entries;
            if (entries.length === 0) {
                root.error = qsTr("Nothing found. Try the Japanese or romaji title.");
            }
        } else if (entries.length > 0) {
            root.showEntry(entries[0]);
        } else {
            /* Not under this AniList id: try the title */
            root.search();
        }
    }

    function handleFiles(tag, success, files, error) {
        const auto = tag === root.autoTag && tag.length > 0;
        if (!auto && tag !== `browse:${root.round}`) {
            return;
        }
        if (auto) {
            if (!success) {
                root.player.controller.showText(error);
                return;
            }
            const best = Jimaku.rank(files, root.videoName, root.media).best;
            if (best) {
                root.fetch(tag, best);
            } else {
                root.player.controller.showText(files.length > 0 ?
                    qsTr("Not sure which Jimaku subtitle fits: Subtitle > Jimaku Subtitles") :
                    qsTr("Jimaku has no subtitle for this episode"));
            }
            return;
        }
        root.busy = false;
        root.error = error;
        const ranked = Jimaku.rank(files, root.videoName, root.media);
        root.files = ranked.files;
        root.skipped = ranked.skipped;
    }

    function handleDownloaded(tag, success, path, error) {
        const auto = tag === root.autoTag && tag.length > 0;
        if (!auto && tag !== `browse:${root.round}`) {
            return;
        }
        root.busy = false;
        if (!success) {
            if (auto) {
                root.player.controller.showText(error);
            } else {
                root.error = error;
            }
            return;
        }
        /* Another video was opened meanwhile: saved for next time only */
        if ((root.player.state.path ?? "") === root.video) {
            root.load(path);
            root.player.controller.showText(
                qsTr("Jimaku: %1").arg(JimakuClient.usedFor(root.video).name ?? ""));
        }
        if (!auto) {
            root.close();
        }
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(parent.width - 40, 820)
    height: Math.min(parent.height - 40, 600)
    modal: true
    title: qsTr("Jimaku subtitles")
    standardButtons: Dialog.Close
    onAboutToShow: Utils.modalDialogs += 1
    onClosed: {
        Utils.modalDialogs -= 1;
        root.busy = false;
        ++root.round;
    }

    Connections {
        target: JimakuClient
        function onEntriesReady(tag, success, entries, error) { root.handleEntries(tag, success, entries, error); }
        function onFilesReady(tag, success, files, error) { root.handleFiles(tag, success, files, error); }
        function onDownloaded(tag, success, path, error) { root.handleDownloaded(tag, success, path, error); }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.s2

        Label {
            Layout.fillWidth: true
            elide: Label.ElideMiddle
            color: Theme.text2
            text: root.videoName
        }

        RowLayout {
            Layout.fillWidth: true
            TextField {
                id: searchField
                Layout.fillWidth: true
                placeholderText: qsTr("Search shows by title")
                onAccepted: root.search()
            }
            Button {
                text: qsTr("Search")
                enabled: !root.busy && JimakuClient.hasToken()
                onClicked: root.search()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !root.choosingShow && root.entry !== null
            Label {
                Layout.fillWidth: true
                elide: Label.ElideRight
                font.bold: true
                text: root.entry ? (root.entry.japanese || root.entry.name) : ""
            }
            CheckBox {
                text: qsTr("All episodes")
                visible: root.wholeEpisode(root.episode) >= 0
                enabled: !root.busy
                checked: root.allEpisodes
                onClicked: {
                    root.allEpisodes = checked;
                    root.loadFiles();
                }
            }
        }

        Label {
            Layout.fillWidth: true
            visible: root.choosingShow && root.entries.length > 0
            font.bold: true
            text: qsTr("Which show?")
        }

        Label {
            Layout.fillWidth: true
            visible: text.length > 0
            wrapMode: Label.WordWrap
            color: root.error.length > 0 ? Theme.warning : Theme.text2
            text: root.error.length > 0 ? root.error :
                  root.busy ? qsTr("Asking Jimaku…") :
                  !root.choosingShow && root.entry !== null && root.files.length === 0 ?
                      qsTr("No subtitles for this episode. Try \"All episodes\".") : ""
        }

        ListView {
            id: showList
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.choosingShow
            clip: true
            model: root.entries
            ScrollBar.vertical: ScrollBar { }
            delegate: ItemDelegate {
                id: showRow
                required property var modelData
                width: ListView.view.width
                enabled: !root.busy
                onClicked: root.showEntry(modelData)
                contentItem: ColumnLayout {
                    spacing: 1
                    Label {
                        Layout.fillWidth: true
                        elide: Label.ElideRight
                        font.bold: true
                        text: showRow.modelData.japanese || showRow.modelData.name
                    }
                    Label {
                        Layout.fillWidth: true
                        elide: Label.ElideRight
                        color: Theme.text2
                        font.pixelSize: Theme.caption
                        text: showRow.modelData.english || showRow.modelData.name
                    }
                }
            }
        }

        ListView {
            id: fileList
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.choosingShow
            clip: true
            model: root.files
            ScrollBar.vertical: ScrollBar { }
            delegate: ItemDelegate {
                id: fileRow
                required property var modelData
                required property int index
                readonly property bool inUse: modelData.name === root.usedName
                width: ListView.view.width
                enabled: !root.busy
                onClicked: root.fetch(root.nextTag(), modelData)
                contentItem: ColumnLayout {
                    spacing: 1
                    Label {
                        Layout.fillWidth: true
                        wrapMode: Label.WrapAnywhere
                        color: fileRow.modelData.fits ? Theme.text : Theme.text2
                        text: fileRow.modelData.name
                    }
                    Label {
                        Layout.fillWidth: true
                        font.pixelSize: Theme.caption
                        color: fileRow.inUse ? Theme.success : Theme.text3
                        text: [
                            fileRow.inUse ? qsTr("In use") : "",
                            fileRow.index === 0 && fileRow.modelData.sure ? qsTr("Best match") : "",
                            qsTr("%1 KB").arg(Math.round(fileRow.modelData.size / 1024))
                        ].filter(t => t.length > 0).join("  ·  ")
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            visible: !root.choosingShow && root.skipped > 0
            color: Theme.text3
            font.pixelSize: Theme.caption
            text: qsTr("%1 file(s) not shown: archives or formats Memento can't open").arg(root.skipped)
        }
    }
}
