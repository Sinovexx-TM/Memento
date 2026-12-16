import QtQuick
import Ripose.Memento

/* Small cover of an Anime list / Manga list row (48 x 68, 8 px corners).
 * A surface-coloured block until the picture is cached (MalClient keeps
 * them in mal_covers). */
Rectangle {
    id: root

    property string kind: "anime"
    property int entryId: 0
    property string picture: ""
    property string source: ""

    implicitWidth: 48
    implicitHeight: 68
    radius: 8
    color: Theme.raised

    function load() {
        root.source = MalClient.cover(root.kind, root.entryId, root.picture);
    }

    onEntryIdChanged: load()
    onPictureChanged: load()
    Component.onCompleted: load()

    Connections {
        target: MalClient
        enabled: root.source.length === 0
        function onCoverReady(kind, id, fileUrl) {
            if (kind === root.kind && id === root.entryId) {
                root.source = fileUrl;
            }
        }
    }

    RoundedImage {
        anchors.fill: parent
        radius: root.radius
        source: root.source
        sourceSize.width: 96
    }
}
