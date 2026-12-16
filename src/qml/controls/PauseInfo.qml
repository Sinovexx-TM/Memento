import QtQuick
import QtQuick.Controls
import Ripose.Memento

/**
 * Dims the video and shows the show name and episode on the left when the
 * user paused by hand and has left it paused for a few seconds.
 *
 * Never shown for a pause started by hovering the subtitles (word lookups),
 * while the cursor is on the subtitles, or while a dictionary popup is open.
 * It sits below the subtitles and is kept above them, so the subtitles win.
 */
Item {
    id: root

    /* The Player: provides state, hoverPaused and ocrMode */
    required property var player

    /* The subtitle text item, to stay clear of it */
    required property Item subtitleItem

    /* True while the cursor is on the subtitles or a popup is open */
    property bool blocked: false

    /* Seconds a manual pause must last before this shows */
    property int delayMs: 4000

    readonly property var info: Utils.parseMediaInfo(root.player.state.path, root.player.state.title)

    /* The plain file name, for local files */
    readonly property string fileName: {
        const path = root.player.state.path;
        if (!path || /^[A-Za-z][A-Za-z0-9+.-]*:\/\//.test(path)) {
            return "";
        }
        const parts = path.split(/[\\/]/);
        return parts[parts.length - 1];
    }

    readonly property bool wanted: MementoSettings.searchEpisodeInfo &&
                                   root.player.state.pause &&
                                   !root.player.hoverPaused &&
                                   !root.player.ocrMode &&
                                   !root.blocked

    /* Set once the pause has lasted long enough */
    property bool ready: false

    /* Settings > Behavior > File names (read each time the screen shows) */
    property bool showFileName: false
    onReadyChanged: {
        if (root.ready) {
            root.showFileName = String(WatchHistory.option("pause-file-name", false)) === "true";
            root.updateCoverage();
        }
    }

    /*
     * "88% known": share of the episode's words you know, from the word
     * highlighting helper (SinoSensei's highlight_server.py, started by the
     * Yomitan overlay on port 8766; no helper = no line). Memento's list
     * holds the whole track once it is read (external file on load, embedded
     * track through the helper: SubtitleListManager::readEmbeddedTrack); until
     * then the helper is asked to read the embedded track from the file.
     */
    property string coverageText: ""
    property int coveragePct: 0
    property string coveragePath: ""
    property int coverageRequest: 0

    /* Embedded subtitle track: its index among the file's own subtitle
     * streams (mpv numbers those first, in file order), else -1. Only used
     * while Memento's list doesn't hold the whole track yet. */
    function embeddedStream() {
        const tracks = root.player.state.subtitleTracks;
        const sid = root.player.state.sid;
        let index = 0;
        for (let i = 0; i < tracks.length; ++i) {
            if (tracks[i].id === sid) {
                return tracks[i].external ? -1 : index;
            }
            if (!tracks[i].external) {
                ++index;
            }
        }
        return -1;
    }

    /* Ask early (episode or track changed), so the first pause has it:
     * reading a track from the file takes a few seconds */
    Timer {
        id: coverageWarmup
        interval: 3000
        onTriggered: root.updateCoverage()
    }
    Connections {
        target: root.player.state
        function onPathChanged() { coverageWarmup.restart(); }
        function onSidChanged() { coverageWarmup.restart(); }
    }
    /* Ask again from the list once it holds the whole track */
    Connections {
        target: SubtitleLists.primary
        ignoreUnknownSignals: true
        function onCompleteChanged() {
            if (SubtitleLists.primary && SubtitleLists.primary.complete) {
                root.updateCoverage();
            }
        }
    }

    function updateCoverage() {
        const path = root.player.state.path || "";
        if (path !== root.coveragePath) {
            root.coverageText = "";
            root.coveragePath = path;
        }
        const model = SubtitleLists.primary;
        if (!model) {
            return;
        }
        const lines = [];
        for (let r = 0; r < model.rowCount(); ++r) {
            const text = model.data(model.index(r, 0), SubtitleListModel.TextRole) ?? "";
            if (text.trim().length > 0) {
                lines.push(text);
            }
        }
        const stream = model.complete ? -1 : root.embeddedStream();
        if (lines.length === 0 && stream < 0) {
            return;
        }
        const request = ++root.coverageRequest;
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || request !== root.coverageRequest ||
                path !== root.coveragePath || xhr.status !== 200) {
                return;
            }
            try {
                const result = JSON.parse(xhr.responseText);
                if (result.pct !== null && result.pct !== undefined) {
                    root.coveragePct = result.pct;
                    root.coverageText = qsTr("%1% known").arg(result.pct);
                }
            } catch (e) {
                /* no line then */
            }
        };
        xhr.open("POST", "http://127.0.0.1:8766/coverage");
        xhr.setRequestHeader("Content-Type", "application/json");
        const body = { lines: lines };
        if (stream >= 0 && path.length > 0) {
            body.file = path;
            body.stream = stream;
        }
        xhr.send(JSON.stringify(body));
    }

    /* Space the text can use above the subtitles */
    readonly property real limit: root.subtitleItem.visible ? root.subtitleItem.y - 24 : root.height - 24
    readonly property real textY: Math.min(root.height * 0.2, root.limit - panel.height)
    readonly property bool fits: root.textY >= 24

    readonly property bool shown: root.ready && root.wanted

    onWantedChanged: {
        if (!root.wanted) {
            root.ready = false;
        }
    }

    Timer {
        interval: root.delayMs
        running: root.wanted && !root.ready
        repeat: false
        onTriggered: root.ready = true
    }

    anchors.fill: parent
    visible: opacity > 0
    opacity: root.shown ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: Math.max(MementoSettings.behaviorOscFadeDuration, 1)
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#0b0c0e"
        opacity: 0.78
    }

    Column {
        id: panel
        x: root.width * 0.06
        y: root.textY
        width: Math.min(root.width * 0.45, 900)
        spacing: 8
        visible: root.fits

        /* Back to the Library (position is saved) */
        Item {
            width: 44
            height: 44
            /* Line the arrow up with the text's left edge */
            x: -6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 6
                text: "←"
                color: backArea.containsMouse ? "white" : "#d0d0d0"
                font.pixelSize: Math.max(30, root.height * 0.06)
                font.weight: Font.Light
            }

            MouseArea {
                id: backArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.player.watchTracker.flush();
                    root.player.library.open();
                }
            }

            ToolTip.visible: backArea.containsMouse
            ToolTip.delay: 400
            ToolTip.text: qsTr("Back to Library")
        }

        Label {
            width: panel.width
            text: qsTr("You're watching")
            color: "#a8a8a8"
            font.pixelSize: Math.max(14, root.height * 0.032)
        }

        Label {
            width: panel.width
            text: root.info.title
            color: "white"
            font.bold: true
            font.pixelSize: Math.max(24, root.height * 0.07)
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight

            /* The raw file name on hover when it isn't shown below */
            HoverHandler {
                id: titleHover
            }
            ToolTip.visible: titleHover.hovered && !root.showFileName && root.fileName.length > 0
            ToolTip.delay: 600
            ToolTip.text: root.fileName
        }

        /* Episode, then the known % as a small pill on the same line
         * (concept art in the design folder: green, amber, red) */
        Row {
            width: panel.width
            spacing: Math.max(8, root.height * 0.012)
            /* From the texts, not the children's visible: a child of a
             * hidden Row reads as hidden, so the Row could never come back */
            visible: root.info.episode.length > 0 || root.coverageText.length > 0

            Label {
                id: episodeLabel
                width: Math.min(implicitWidth,
                                panel.width - (coveragePill.visible ? coveragePill.width + parent.spacing : 0))
                visible: text.length > 0
                text: root.info.episode
                color: "white"
                font.bold: true
                font.pixelSize: Math.max(16, root.height * 0.045)
                elide: Text.ElideRight
            }

            /* Round dark-glass pill with a coloured dot (green 85+,
             * amber 75-84, red under 75) */
            Rectangle {
                id: coveragePill
                visible: root.coverageText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                readonly property color tone: root.coveragePct >= 85 ? "#46d369" :
                                              root.coveragePct >= 75 ? "#ef9f27" : "#e5383b"
                width: pillRow.implicitWidth + coverageLabel.font.pixelSize * 1.4
                height: coverageLabel.implicitHeight + coverageLabel.font.pixelSize * 0.35
                radius: height / 2
                color: Qt.rgba(0, 0, 0, 0.45)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.18)

                Row {
                    id: pillRow
                    anchors.centerIn: parent
                    spacing: coverageLabel.font.pixelSize * 0.4

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: coverageLabel.font.pixelSize * 0.45
                        height: width
                        radius: width / 2
                        color: coveragePill.tone
                    }

                    Label {
                        id: coverageLabel
                        text: root.coverageText
                        color: "white"
                        font.pixelSize: Math.max(13, root.height * 0.028)
                    }
                }
            }
        }

        /* This episode's held cards: click to review them */
        Rectangle {
            id: reviewPill
            visible: root.player.reviewHere > 0
            width: reviewPillRow.implicitWidth + reviewPillLabel.font.pixelSize * 1.4
            height: reviewPillLabel.implicitHeight + reviewPillLabel.font.pixelSize * 0.35
            radius: height / 2
            color: reviewPillArea.containsMouse ? Qt.rgba(0, 0, 0, 0.65) : Qt.rgba(0, 0, 0, 0.45)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, reviewPillArea.containsMouse ? 0.4 : 0.18)

            Row {
                id: reviewPillRow
                anchors.centerIn: parent
                spacing: reviewPillLabel.font.pixelSize * 0.4
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: reviewPillLabel.font.pixelSize * 0.45
                    height: width
                    radius: width / 2
                    color: "#e5383b"
                }
                Label {
                    id: reviewPillLabel
                    text: root.player.reviewHere === 1 ? qsTr("1 card to review") :
                          qsTr("%1 cards to review").arg(root.player.reviewHere)
                    color: "white"
                    font.pixelSize: Math.max(13, root.height * 0.028)
                }
            }
            MouseArea {
                id: reviewPillArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.player.openReview("")
            }
        }

        Label {
            width: panel.width
            visible: root.showFileName && text.length > 0
            text: root.fileName
            color: "#8a8a8a"
            font.pixelSize: Math.max(12, root.height * 0.026)
            elide: Text.ElideMiddle
        }
    }
}
