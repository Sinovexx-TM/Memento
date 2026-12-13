import QtCore
import QtQml.Models
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import Ripose.Memento

MenuBar {
    id: root

    /* Opens the settings page (also used by the Library screen), with a
     * still of the video for the subtitle preview */
    function openOptions() {
        if (optionsWindow.opened) {
            return;
        }
        let frame = "";
        if ((root.player.state.path ?? "").length > 0 && root.player.controller) {
            const file = root.player.controller.tempScreenshot(false);
            if (file && file.length > 0) {
                frame = "file:///" + file.replace(/\\/g, "/").replace(/^\/+/, "");
            }
        }
        optionsWindow.frame = frame;
        optionsWindow.show();
        optionsWindow.requestActivate();
    }

    /* Settings page open (the subtitle lookup layer stays hidden then) */
    readonly property bool optionsOpen: optionsWindow.visible

    required property MpvPlayer player

    /* true if subtitles should be shown, false if they should be hidden */
    property alias showSubtitles: actionShowSubtitles.checked

    /* true if any children are under the cursor, false otherwise */
    readonly property bool anyHovered: {
        if (hovered)
        {
            return true;
        }
        for (let i = 0; i < root.contentChildren.length; ++i)
        {
            if (root.contentChildren[i].highlighted)
            {
                return true;
            }
        }
        return false;
    }

    /* The minimum width of each top level menu */
    property int minimumMenuWidth: 225

    signal ocrModeRequested()

    /**
     * Turns a track into a display string.
     * @param track The track to turn into a display string.
     * @return The display string of the track.
     */
    function makeTrackName(track) {
        let name = qsTr("Track %1").arg(track.id);
        if (track.language)
        {
            name += ` [${track.language}]`;
        }
        if (track.title)
        {
            name += ` - ${track.title}`;
        }
        return name;
    }

    /* No solid bar: white text on a dark gradient fading down from the top,
     * like the bottom controls */
    palette.buttonText: "#ffffff"
    palette.windowText: "#ffffff"

    background: Item {
        implicitHeight: 30

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: 140
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#B3000000" }
                GradientStop { position: 0.5; color: "#59000000" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }
    }

    Clipboard {
        id: clipboard
    }

    DarkMenu {
        title: qsTr("&Media")
        width: Math.max(contentWidth + leftPadding + rightPadding, root.minimumMenuWidth)

        Action {
            text: qsTr("&Library...")
            onTriggered: root.player.library.open()
        }

        Action {
            text: qsTr("&MyAnimeList...")
            onTriggered: root.player.malView.open()
        }

        Action {
            text: qsTr("M&anga...")
            onTriggered: root.player.mangaView.open()
        }

        MenuSeparator { }

        Action {
            text: qsTr("&Open File...")
            shortcut: MementoSettings.keybinds.profile?.openFile
            onShortcutChanged: {
                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    checkable = !checkable;
                    checkable = !checkable;
                }
            }
            onTriggered: loadFileDialog.open()
        }

        Action {
            text: qsTr("&Open URL...")
            shortcut: MementoSettings.keybinds.profile?.openUrl
            onShortcutChanged: {
                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    checkable = !checkable;
                    checkable = !checkable;
                }
            }
            onTriggered: loadUrlDialog.open()
        }

        DarkMenu {
            id: recentMenu
            title: qsTr("&Recent")
            enabled: MementoSettings.recentFiles.length > 0

            Instantiator {
                model: MementoSettings.recentFiles
                delegate: Action {
                    text: modelData
                    onTriggered: root.player.controller.loadFile(modelData)
                }

                onObjectAdded: function(index, object) {
                    recentMenu.insertAction(index, object);

                    /* This is a hack to force a refresh after adding the item.
                     * For some reason the items are all added with blank text,
                     * until something causes a visual update. */
                    if (Features.isMacos)
                    {
                        object.checkable = !object.checkable;
                        object.checkable = !object.checkable;
                    }
                }
                onObjectRemoved: function(index, object) {
                    recentMenu.removeAction(object);
                }
            }

            MenuSeparator {
            contentItem: Rectangle { implicitWidth: 188; implicitHeight: 1; color: "#33ffffff" }
        }

            Action {
                text: qsTr("&Clear Recents")
                onTriggered: MementoSettings.recentFilesClear()
            }
        }
    }

    DarkMenu {
        id: audioMenu
        title: qsTr("&Audio")
        width: Math.max(contentWidth + leftPadding + rightPadding, root.minimumMenuWidth)

        ActionGroup {
            id: audioTrackGroup
            exclusive: true
        }

        Action {
            checkable: true
            checked: root.player.state.aid === 0
            ActionGroup.group: audioTrackGroup
            text: qsTr("None")
            onTriggered: root.player.controller.setAid(0)
        }

        Instantiator {
            model: root.player.state.audioTracks
            delegate: Action {
                checkable: true
                checked: root.player.state.aid === modelData.id
                ActionGroup.group: audioTrackGroup
                text: root.makeTrackName(modelData)
                onTriggered: root.player.controller.setAid(modelData.id)
            }

            onObjectAdded: function(index, object) {
                audioMenu.insertAction(index + 1, object);

                /* This is a hack to force a refresh after adding the item.
                 * For some reason the items are all added with blank text,
                 * until something causes a visual update. */
                if (Features.isMacos)
                {
                    object.checkable = !object.checkable;
                    object.checkable = !object.checkable;
                }
            }
            onObjectRemoved: function(index, object) {
                audioMenu.removeAction(object);
            }
        }
    }

    DarkMenu {
        id: subtitleMenu
        title: qsTr("&Subtitle")
        width: Math.max(contentWidth + leftPadding + rightPadding, root.minimumMenuWidth)

        Action {
            text: qsTr("&Match Subtitles in This Folder...")
            onTriggered: root.player.subMatcher.openFolderMatch()
        }

        MenuSeparator { }

        Action {
            checkable: true
            checked: MementoSettings.behaviorSubtitlePause
            text: qsTr("&Auto Pause")
            shortcut: MementoSettings.keybinds.profile?.subtitleAutoPause
            onShortcutChanged: {
                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    checkable = !checkable;
                    checkable = !checkable;
                }
            }
            onTriggered: MementoSettings.behaviorSubtitlePause = checked
        }

        DarkMenu {
            title: qsTr("&Size and Position")

            Action {
                enabled: MementoSettings.interfaceSubtitleScale < 1.0
                text: qsTr("&Increase Size")
                shortcut: MementoSettings.keybinds.profile?.subtitleIncreaseSize
                onShortcutChanged: {
                    /* Hack to force a refresh */
                    if (Features.isMacos)
                    {
                        checkable = !checkable;
                        checkable = !checkable;
                    }
                }
                onTriggered: MementoSettings.interfaceSubtitleScale =
                             Math.min(MementoSettings.interfaceSubtitleScale + 0.005, 1.0)
            }

            Action {
                enabled: MementoSettings.interfaceSubtitleScale > 0.001
                text: qsTr("&Decrease Size")
                shortcut: MementoSettings.keybinds.profile?.subtitleDecreaseSize
                onShortcutChanged: {
                    /* Hack to force a refresh */
                    if (Features.isMacos)
                    {
                        checkable = !checkable;
                        checkable = !checkable;
                    }
                }
                onTriggered: MementoSettings.interfaceSubtitleScale =
                             Math.max(MementoSettings.interfaceSubtitleScale - 0.005, 0.001)
            }

            Action {
                enabled: MementoSettings.interfaceSubtitleOffset < 1.0
                text: qsTr("&Move Up")
                shortcut: MementoSettings.keybinds.profile?.subtitleMoveUp
                onShortcutChanged: {
                    /* Hack to force a refresh */
                    if (Features.isMacos)
                    {
                        checkable = !checkable;
                        checkable = !checkable;
                    }
                }
                onTriggered: MementoSettings.interfaceSubtitleOffset =
                             Math.min(MementoSettings.interfaceSubtitleOffset + 0.005, 1.0)
            }

            Action {
                enabled: MementoSettings.interfaceSubtitleOffset > 0
                text: qsTr("&Move Down")
                shortcut: MementoSettings.keybinds.profile?.subtitleMoveDown
                onShortcutChanged: {
                    /* Hack to force a refresh */
                    if (Features.isMacos)
                    {
                        checkable = !checkable;
                        checkable = !checkable;
                    }
                }
                onTriggered: MementoSettings.interfaceSubtitleOffset =
                             Math.max(MementoSettings.interfaceSubtitleOffset - 0.005, 0.0)
            }
        }

        Action {
            id: actionShowSubtitles

            readonly property int index: {
                for (let i = 0; i < subtitleMenu.count; ++i)
                {
                    if (subtitleMenu.itemAt(i).action === actionShowSubtitles)
                    {
                        return i;
                    }
                }
                return -1;
            }

            text: qsTr("&Show Subtitles")
            checkable: true
            checked: true
            shortcut: MementoSettings.keybinds.profile?.subtitleShow
            onShortcutChanged: {
                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    checkable = !checkable;
                    checkable = !checkable;
                }
            }
        }

        Instantiator {
            /* Hide the action if MeCab is disabled */
            model: Features.mecab ? 1 : 0

            delegate: Action {
                text: qsTr("&Show Furigana")
                checkable: true
                checked: MementoSettings.searchSubtitleFurigana
                shortcut: MementoSettings.keybinds.profile?.subtitleFurigana
                onShortcutChanged: {
                    /* Hack to force a refresh */
                    if (Features.isMacos)
                    {
                        checkable = !checkable;
                        checkable = !checkable;
                    }
                }
                onTriggered: MementoSettings.searchSubtitleFurigana = checked
            }

            onObjectAdded: function(index, object) {
                subtitleMenu.insertAction(actionShowSubtitles.index + 1, object);

                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    object.checkable = !object.checkable;
                    object.checkable = !object.checkable;
                }
            }
            onObjectRemoved: function(index, object) {
                subtitleMenu.removeAction(object);
            }
        }

        MenuSeparator {
            contentItem: Rectangle { implicitWidth: 188; implicitHeight: 1; color: "#33ffffff" }
        }

        Action {
            text: qsTr("&Add Subtitle...")
            onTriggered: loadSubtitleDialog.open()
        }

        DarkMenu {
            id: secondarySubtitleMenu
            title: qsTr("&Second Track")

            ActionGroup {
                id: secondarySubtitleTrackGroup
                exclusive: true
            }

            Action {
                checkable: true
                checked: root.player.state.secondarySid === 0
                ActionGroup.group: secondarySubtitleTrackGroup
                text: qsTr("None")
                onTriggered: root.player.controller.setSecondarySid(0)
            }

            Instantiator {
                model: root.player.state.subtitleTracks
                delegate: Action {
                    checkable: true
                    checked: root.player.state.secondarySid === modelData.id
                    enabled: root.player.state.sid !== modelData.id
                    ActionGroup.group: secondarySubtitleTrackGroup
                    text: root.makeTrackName(modelData)
                    onTriggered: root.player.controller.setSecondarySid(modelData.id)
                }

                onObjectAdded: function(index, object) {
                    secondarySubtitleMenu.insertAction(index + 1, object);

                    /* This is a hack to force a refresh after adding the item.
                     * For some reason the items are all added with blank text,
                     * until something causes a visual update. */
                    if (Features.isMacos)
                    {
                        object.checkable = !object.checkable;
                        object.checkable = !object.checkable;
                    }
                }
                onObjectRemoved: function(index, object) {
                    secondarySubtitleMenu.removeAction(object);
                }
            }
        }

        MenuSeparator {
            contentItem: Rectangle { implicitWidth: 188; implicitHeight: 1; color: "#33ffffff" }
        }

        ActionGroup {
            id: subtitleTrackGroup
            exclusive: true
        }

        Action {
            id: subtitleNoneAction

            readonly property int index: {
                for (let i = 0; i < subtitleMenu.count; ++i)
                {
                    if (subtitleMenu.itemAt(i).action === subtitleNoneAction)
                    {
                        return i;
                    }
                }
                return -1;
            }

            checkable: true
            checked: root.player.state.sid === 0
            ActionGroup.group: subtitleTrackGroup
            text: qsTr("None")
            onTriggered: root.player.controller.setSid(0)
        }

        Instantiator {
            model: root.player.state.subtitleTracks
            delegate: Action {
                checkable: true
                checked: root.player.state.sid === modelData.id
                enabled: root.player.state.secondarySid !== modelData.id
                ActionGroup.group: subtitleTrackGroup
                text: root.makeTrackName(modelData)
                onTriggered: root.player.controller.setSid(modelData.id)
            }

            onObjectAdded: function(index, object) {
                subtitleMenu.insertAction(subtitleNoneAction.index + index + 1, object);

                /* This is a hack to force a refresh after adding the item.
                 * For some reason the items are all added with blank text,
                 * until something causes a visual update. */
                if (Features.isMacos)
                {
                    object.checkable = !object.checkable;
                    object.checkable = !object.checkable;
                }
            }
            onObjectRemoved: function(index, object) {
                subtitleMenu.removeAction(object);
            }
        }
    }

    DarkMenu {
        id: toolsMenu
        title: qsTr("&Tools")
        width: Math.max(contentWidth + leftPadding + rightPadding, root.minimumMenuWidth)

        Action {
            text: qsTr("&Controls")
            onTriggered: controllerDialog.open()
        }

        /* Fork: the Yomitan overlay */
        Action {
            text: qsTr("&Yomitan Settings")
            enabled: YomitanOverlay.active
            onTriggered: YomitanOverlay.openSettings()
        }

        Action {
            text: qsTr("&Fill Last Card (audio, picture)")
            onTriggered: root.player.fillYomitanNote({ time: 0, fields: {} })
        }

        Action {
            text: qsTr("&Show Search")
            checkable: true
            checked: MementoSettings.windowSearch
            shortcut: MementoSettings.keybinds.profile?.showSearch
            onShortcutChanged: {
                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    checkable = !checkable;
                    checkable = !checkable;
                }
            }
            onTriggered: MementoSettings.windowSearch = checked
        }

        Action {
            text: qsTr("&Show Subtitle List")
            checkable: true
            checked: MementoSettings.windowSubtitleList
            shortcut: MementoSettings.keybinds.profile?.showSubtitleList
            onShortcutChanged: {
                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    checkable = !checkable;
                    checkable = !checkable;
                }
            }
            onTriggered: MementoSettings.windowSubtitleList = checked
        }

        Instantiator {
            /* Hide the action if OCR is disabled */
            model: Features.ocr && MementoSettings.ocrEnabled ? 1 : 0

            delegate: Action {
                text: qsTr("&Start OCR")
                shortcut: MementoSettings.keybinds.profile?.startOcr
                onShortcutChanged: {
                    /* Hack to force a refresh */
                    if (Features.isMacos)
                    {
                        checkable = !checkable;
                        checkable = !checkable;
                    }
                }
                onTriggered: root.ocrModeRequested()
            }

            onObjectAdded: function(index, object) {
                toolsMenu.insertAction(toolsMenu.count, object);

                /* Hack to force a refresh */
                if (Features.isMacos)
                {
                    object.checkable = !object.checkable;
                    object.checkable = !object.checkable;
                }
            }
            onObjectRemoved: function(index, object) {
                toolsMenu.removeAction(object);
            }
        }
    }

    DarkMenu {
        id: settingsMenu
        title: qsTr("&Settings")
        width: Math.max(contentWidth + leftPadding + rightPadding, root.minimumMenuWidth)

        DarkMenu {
            id: ankiProfileMenu
            title: qsTr("&Anki Profile")
            enabled: AnkiConfig.enabled

            ActionGroup {
                id: ankiProfileGroup
                exclusive: true
            }

            Instantiator {
                model: AnkiConfig.profiles
                delegate: Action {
                    checkable: true
                    checked: AnkiConfig.profile === modelData
                    ActionGroup.group: ankiProfileGroup
                    text: modelData.name
                    onTriggered: AnkiConfig.setProfile(modelData.name)
                }

                onObjectAdded: function(index, object) {
                    ankiProfileMenu.insertAction(index, object);

                    /* This is a hack to force a refresh after adding the item.
                     * For some reason the items are all added with blank text,
                     * until something causes a visual update. */
                    if (Features.isMacos)
                    {
                        object.checkable = !object.checkable;
                        object.checkable = !object.checkable;
                    }
                }
                onObjectRemoved: function(index, object) {
                    ankiProfileMenu.removeAction(object);
                }
            }
        }

        Action {
            text: qsTr("&Options")
            shortcut: "Ctrl+,"
            onTriggered: root.openOptions()
        }

        Action {
            text: qsTr("&Open Config")
            onTriggered: Features.isWindows ?
                             Qt.openUrlExternally(`file:///${MementoPaths.config}`) :
                             Qt.openUrlExternally(`file://${MementoPaths.config}`)
        }

        Action {
            text: qsTr("&Check for Updates")
            onTriggered: updateDialog.check(false)
        }

        Action {
            text: qsTr("&About Memento")
            onTriggered: aboutWindow.show()
        }
    }

    FileDialog {
        id: loadFileDialog
        currentFolder: Utils.getFileOpenDirectory(MementoSettings.behaviorFileOpenDirectory)
        fileMode: FileDialog.OpenFiles
        nameFilters: [
            qsTr("Video Files (%1)").arg("*.webm *.mkv *.vob *.ogv *.ogg *.avi *.mov *.qt *.mp4 *.m4p *.m4v *.mpg *.mp2 *.mpeg *.mpe *.mpv"),
            qsTr("All Files (*.*)")
        ]
        onAccepted: root.player.controller.loadFile(selectedFiles)
    }

    Dialog {
        id: loadUrlDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        title: qsTr("Open Stream")
        onOpened: {
            urlTextField.text = clipboard.text();
            urlTextField.selectAll();
        }
        onClosed: urlTextField.text = ""
        onAccepted: root.player.controller.loadFile(urlTextField.text)

        TextField {
            id: urlTextField
            implicitWidth: 400
            focus: true
            placeholderText: qsTr("Enter URL")
            onAccepted: loadUrlDialog.accept()
        }
    }

    FileDialog {
        id: loadSubtitleDialog
        currentFolder: Utils.getFileOpenDirectory(MementoSettings.behaviorFileOpenDirectory)
        fileMode: FileDialog.OpenFile
        nameFilters: [
            qsTr("Subtitle Files (%1)").arg("*.ass *.idx *.lrc *.mks *.pgs *.rt *.scc *.smi *.srt *.ssa *.sub *.sup *.utf-8 *.utf *.utf8 *.vtt"),
            qsTr("All Files (*.*)")
        ]
        title: qsTr("Select Subtitle File")
        onAccepted: root.player.controller.loadSubtitle(selectedFile)
    }

    UpdateDialog {
        id: updateDialog

        Component.onCompleted: {
            if (MementoSettings.applicationAutoUpdateCheck)
            {
                updateDialog.check(true);
            }
        }
    }

    OptionsWindow {
        id: optionsWindow
    }

    /* Tools > Controls: the controller layout over the video */
    Dialog {
        id: controllerDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent ? parent.width - 60 : 1200, 1300)
        modal: true
        title: qsTr("Controller")
        standardButtons: Dialog.Close
        onAboutToShow: Utils.modalDialogs += 1
        onClosed: Utils.modalDialogs -= 1

        ControllerDiagram {
            width: controllerDialog.availableWidth
        }
    }

    AboutWindow {
        id: aboutWindow
    }
}
