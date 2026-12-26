import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Ripose.Memento

import "../util/Manga.js" as Manga

/* Offers to log a finished manga reading session to Toggl. Also picks up a
 * session that was never closed (app closed or crashed while reading) the
 * next time Memento starts. */
Dialog {
    id: root

    property var session: null
    property string error: ""
    /* Sent once; a failed entry stays queued in Toggl's pending file */
    property bool sent: false
    property var waiting: []

    /* Skip: the session never happened. It's already out of the log;
     * session.rated = it was also added to a reading speed (path = whose,
     * book = a light novel's), which has to come off again */
    signal skipped(var session)

    readonly property string template: String(WatchHistory.option("manga-toggl-description", "{show} {volume}"))
    readonly property string project: String(WatchHistory.option("manga-toggl-project", ""))

    function togglReady() {
        return TogglClient.enabled && TogglClient.hasToken();
    }

    function ask(session) {
        if (!root.togglReady() || !session) {
            return;
        }
        if (root.visible) {
            root.waiting.push(session);
            return;
        }
        root.session = session;
        root.error = "";
        root.sent = false;
        minutes.value = Math.max(1, Math.round(session.seconds / 60));
        root.open();
    }

    /* Only once it has really closed: asked while still closing, the next
     * session went back into the queue and its prompt never came */
    onClosed: root.next()

    function next() {
        if (root.waiting.length > 0) {
            const s = root.waiting.shift();
            Qt.callLater(root.ask, s);
        }
    }

    /* A session left open by closing the app while reading */
    Timer {
        interval: 2500
        running: true
        onTriggered: {
            const open = MangaLibrary.openSession();
            if (open && open.start) {
                const s = {
                    start: open.start, end: open.end, seconds: open.seconds, chars: open.chars,
                    pages: open.pages, series: open.series, volume: open.volume
                };
                if (MangaLibrary.finishSession(s)) {
                    root.ask(s);
                }
            }
        }
    }

    Connections {
        target: TogglClient
        enabled: root.visible
        function onFinished(success, error) {
            if (success) {
                root.close();
            } else {
                root.error = error;
            }
        }
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(parent.width - 40, 460)
    modal: true
    closePolicy: Popup.NoAutoClose
    title: qsTr("Log manga reading to Toggl?")
    /* Same look as the anime log prompt: dark card, red accent, white Log */
    padding: 20
    topPadding: 18
    header: null
    footer: null
    leftInset: 0
    topInset: 0
    rightInset: 0
    bottomInset: 0
    palette.accent: "#e50914"
    palette.highlight: "#e50914"
    background: Rectangle {
        color: "#1b1b1f"
        radius: 14
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
    }
    Overlay.modal: Rectangle {
        color: "#99000000"
    }

    component PromptButton: Button {
        id: pb
        property bool primary: false
        leftPadding: 18
        rightPadding: 18
        topPadding: 8
        bottomPadding: 8
        background: Rectangle {
            radius: 10
            color: pb.primary ? (pb.hovered ? "#ffffff" : "#ececec") : (pb.hovered ? "#34343a" : "#2a2a30")
            opacity: pb.enabled ? 1 : 0.4
        }
        contentItem: Label {
            text: pb.text
            color: pb.primary ? "#111111" : "#dddddd"
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        Label {
            text: root.title
            color: "white"
            font.pixelSize: 18
            font.bold: true
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Label.WordWrap
            color: "#b8b8bd"
            text: root.session ?
                Manga.describe(root.template, root.session.series, root.session.volume) + "\n" +
                qsTr("%1 pages · %2 chars · %3 (%4)")
                    .arg(root.session.pages).arg(root.session.chars)
                    .arg(Manga.formatMinutes(root.session.seconds))
                    .arg(new Date(root.session.end).toLocaleString(Qt.locale(), Locale.ShortFormat)) : ""
        }
        RowLayout {
            Label {
                text: qsTr("Minutes")
            }
            SpinBox {
                id: minutes
                from: 1
                to: 1440
                editable: true
            }
        }
        Label {
            Layout.fillWidth: true
            visible: root.error.length > 0
            wrapMode: Label.WordWrap
            color: "#e06c6c"
            text: root.error
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 4
            spacing: 8
            PromptButton {
                text: root.error.length > 0 ? qsTr("Retry") : qsTr("Log")
                primary: true
                enabled: !TogglClient.busy
                onClicked: {
                    root.error = "";
                    if (root.sent) {
                        TogglClient.retryPending();
                        return;
                    }
                    root.sent = true;
                    TogglClient.logCustom(
                        minutes.value * 60,
                        Manga.describe(root.template, root.session.series, root.session.volume),
                        root.project,
                        root.session.end);
                }
            }
            PromptButton {
                text: root.sent ? qsTr("Later") : qsTr("Skip")
                enabled: !TogglClient.busy
                onClicked: {
                    /* Later (Log was pressed) keeps the session */
                    if (!root.sent) {
                        MangaLibrary.discardSession(root.session);
                        root.skipped(root.session);
                    }
                    root.close();
                }
            }
        }
    }
}
