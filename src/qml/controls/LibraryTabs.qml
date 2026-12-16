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

    implicitWidth: tabRow.implicitWidth + 6
    implicitHeight: tabRow.implicitHeight + 6
    radius: 10
    color: "#222222"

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
                implicitWidth: tabLabel.implicitWidth + 26
                implicitHeight: 30
                radius: 8
                color: tab.active ? "#3a3a3f" : (tabArea.containsMouse ? "#2e2e33" : "transparent")

                Text {
                    id: tabLabel
                    anchors.centerIn: parent
                    text: tab.modelData.text
                    color: tab.active ? "#ffffff" : "#aaaaaa"
                    font.pixelSize: 13
                    font.bold: tab.active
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
