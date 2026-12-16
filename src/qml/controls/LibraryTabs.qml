import QtQuick
import Ripose.Memento

/* Fork: the Library's pages as one row of tabs, the same on all four
 * (Anime, Anime list, Manga, Manga list). The list tabs need a MyAnimeList
 * login. Clicking the page you're on takes it back to its start (all
 * series): homeRequested. */
Rectangle {
    id: root

    required property var player
    /* "anime", "animeList", "manga" or "mangaList" */
    required property string page

    signal homeRequested()

    implicitWidth: tabRow.implicitWidth + 8
    implicitHeight: tabRow.implicitHeight + 8
    radius: height / 2
    color: Theme.surface
    border.width: 1
    border.color: Theme.border

    Row {
        id: tabRow
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: [
                { page: "anime", text: qsTr("Anime"), mal: false },
                { page: "animeList", text: qsTr("Anime list"), mal: true },
                { page: "manga", text: qsTr("Manga"), mal: false },
                { page: "mangaList", text: qsTr("Manga list"), mal: true }
            ]
            delegate: Rectangle {
                id: tab
                required property var modelData
                readonly property bool active: tab.modelData.page === root.page
                visible: !tab.modelData.mal || MalClient.loggedIn
                implicitWidth: tabLabel.implicitWidth + 28
                implicitHeight: 30
                radius: height / 2
                color: tab.active ? Theme.raisedHover : (tabArea.containsMouse ? Theme.raised : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.fast } }

                Text {
                    id: tabLabel
                    anchors.centerIn: parent
                    text: tab.modelData.text
                    color: tab.active ? Theme.text : Theme.text2
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.weight: tab.active ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                    id: tabArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (tab.active) {
                            root.homeRequested();
                        } else {
                            root.player.showLibraryPage(tab.modelData.page);
                        }
                    }
                }
            }
        }
    }
}
