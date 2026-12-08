import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    property bool ready: false
    property bool responded: false
    property bool wasConnected: false
    property bool showPassword: false

    // Shared input state mirrored across all monitors
    property string pinValue: ""
    property string repeatValue: ""
    property int activeField: 0 // 0 = pin, 1 = repeat

    // Prompt state populated via IPC JSON from pinentry-qs
    property string mode: "getpin" // "getpin" | "confirm" | "message"
    property bool oneButton: false
    property string titleText: "GPG Passphrase"
    property string promptText: "Passphrase:"
    property string repeatPrompt: ""
    property string repeatError: "Passphrases do not match"
    property string errorText: ""
    property string okLabel: "OK"
    property string cancelLabel: "Cancel"
    property string notOkLabel: ""
    property int timeoutMs: 0

    // Description fields
    property string descHeader: ""
    property string keyName: ""
    property string keyEmail: ""
    property string keyMeta: ""
    property string descHtml: ""

    // DMS theme defaults (overridden by dms-colors.json / dms-typography.json)
    property color cSurface: "#1d1011"
    property color cSurfaceContainer: "#2b1c1d"
    property color cSurfaceContainerHigh: "#362628"
    property color cSurfaceContainerHighest: "#413032"
    property color cOnSurface: "#f7dcde"
    property color cOnSurfaceVariant: "#dac0c2"
    property color cPrimary: "#ffb2bb"
    property color cOnPrimary: "#670022"
    property color cPrimaryContainer: "#910033"
    property color cOnPrimaryContainer: "#ffd9dd"
    property color cSecondaryContainer: "#673b33"
    property color cOnSecondaryContainer: "#ffdad4"
    property color cError: "#ffb4ab"
    property color cErrorContainer: "#93000a"
    property color cOnErrorContainer: "#ffdad6"
    property color cOutline: "#a28b8d"
    property color cOutlineVariant: "#554244"
    property color cScrim: "#000000"

    property string uiFont: "Sans"
    property string monoFont: "Monospace"
    property real fontScale: 1.0
    property real uiScale: 1.5

    function s(px) {
        return Math.round(px * uiScale);
    }

    function fs(px) {
        return Math.round(px * fontScale * uiScale);
    }

    function svgUri(svg) {
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
    }

    function keyIconSvg(col) {
        return svgUri(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="' + col + '">' +
            '<path d="M12.65 10A6 6 0 1 0 7 18a6 6 0 0 0 5.65-4H17v4h4v-4h2v-4H12.65zM7 14a2 2 0 1 1 0-4 2 2 0 0 1 0 4z"/>' +
            '</svg>'
        );
    }

    function eyeIconSvg(col, visible) {
        if (visible) {
            return svgUri(
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="' + col + '">' +
                '<path d="M12 7c2.76 0 5 2.24 5 5 0 .65-.13 1.26-.36 1.83l2.92 2.92c1.51-1.26 2.7-2.89 3.43-4.75-1.73-4.39-6-7.5-11-7.5-1.4 0-2.74.25-3.98.7l2.16 2.16C10.74 7.13 11.35 7 12 7zM2 4.27l2.28 2.28.46.46A11.8 11.8 0 0 0 1 12c1.73 4.39 6 7.5 11 7.5 1.55 0 3.03-.3 4.38-.84l.42.42L19.73 22 21 20.73 3.27 3 2 4.27zM7.53 9.8l1.55 1.55c-.05.21-.08.43-.08.65 0 1.66 1.34 3 3 3 .22 0 .44-.03.65-.08l1.55 1.55c-.67.33-1.41.53-2.2.53-2.76 0-5-2.24-5-5 0-.79.2-1.53.53-2.2zm4.31-.78 3.15 3.15.02-.16c0-1.66-1.34-3-3-3l-.17.01z"/>' +
                '</svg>'
            );
        }
        return svgUri(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="' + col + '">' +
            '<path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/>' +
            '</svg>'
        );
    }

    function errorIconSvg(col) {
        return svgUri(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="' + col + '">' +
            '<path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 15h-2v-2h2v2zm0-4h-2V7h2v6z"/>' +
            '</svg>'
        );
    }

    function applyTheme(theme, typo) {
        if (theme) {
            if (theme.surface) cSurface = theme.surface;
            if (theme.surface_container) cSurfaceContainer = theme.surface_container;
            if (theme.surface_container_high) cSurfaceContainerHigh = theme.surface_container_high;
            if (theme.surface_container_highest) cSurfaceContainerHighest = theme.surface_container_highest;
            if (theme.on_surface) cOnSurface = theme.on_surface;
            if (theme.on_surface_variant) cOnSurfaceVariant = theme.on_surface_variant;
            if (theme.primary) cPrimary = theme.primary;
            if (theme.on_primary) cOnPrimary = theme.on_primary;
            if (theme.primary_container) cPrimaryContainer = theme.primary_container;
            if (theme.on_primary_container) cOnPrimaryContainer = theme.on_primary_container;
            if (theme.secondary_container) cSecondaryContainer = theme.secondary_container;
            if (theme.on_secondary_container) cOnSecondaryContainer = theme.on_secondary_container;
            if (theme.error) cError = theme.error;
            if (theme.error_container) cErrorContainer = theme.error_container;
            if (theme.on_error_container) cOnErrorContainer = theme.on_error_container;
            if (theme.outline) cOutline = theme.outline;
            if (theme.outline_variant) cOutlineVariant = theme.outline_variant;
            if (theme.scrim) cScrim = theme.scrim;
        }
        if (typo) {
            if (typo.fontFamily) uiFont = typo.fontFamily;
            if (typo.monoFontFamily) monoFont = typo.monoFontFamily;
            if (typo.fontScale) fontScale = Math.max(0.85, Math.min(1.4, Number(typo.fontScale)));
        }
    }

    function handleMessage(line) {
        if (!line || line.trim().length === 0) return;
        let msg;
        try {
            msg = JSON.parse(line);
        } catch (e) {
            Qt.quit();
            return;
        }

        applyTheme(msg.theme, msg.typography);

        mode = msg.mode || "getpin";
        oneButton = !!msg.one_button;
        titleText = msg.title || (mode === "getpin" ? "GPG Passphrase" : "Confirm");
        promptText = msg.prompt || "Passphrase:";
        repeatPrompt = msg.repeat_prompt || "";
        repeatError = msg.repeat_error || "Passphrases do not match";
        errorText = msg.error || "";
        okLabel = msg.ok || "OK";
        cancelLabel = msg.cancel || "Cancel";
        notOkLabel = msg.notok || "";
        timeoutMs = msg.timeout ? Number(msg.timeout) * 1000 : 0;

        descHeader = msg.desc_header || "";
        keyName = msg.key_name || "";
        keyEmail = msg.key_email || "";
        keyMeta = msg.key_meta || "";
        descHtml = msg.desc_html || "";

        pinValue = "";
        repeatValue = "";
        activeField = 0;

        ready = true;
        if (timeoutMs > 0) {
            inactivityTimer.interval = timeoutMs;
            inactivityTimer.start();
        }
    }

    function sendResponse(payload) {
        if (responded) return;
        responded = true;
        inactivityTimer.stop();
        ipcSocket.write(JSON.stringify(payload) + "\n");
        ipcSocket.flush();
        quitFallbackTimer.start();
    }

    function submitOk() {
        if (mode === "getpin") {
            if (repeatPrompt !== "" && pinValue !== repeatValue) {
                errorText = repeatError;
                repeatValue = "";
                pinValue = "";
                activeField = 0;
                focusRequested();
                return;
            }
            sendResponse({ status: "ok", pin: pinValue, repeated: repeatPrompt !== "" });
        } else {
            sendResponse({ status: "ok" });
        }
    }

    signal focusRequested()

    function submitCancel() {
        if (mode === "message" || (mode === "confirm" && oneButton)) {
            sendResponse({ status: "ok" });
            return;
        }
        sendResponse({ status: "cancel" });
    }

    function submitNotOk() {
        sendResponse({ status: "notok" });
    }

    Socket {
        id: ipcSocket
        path: Quickshell.env("PINENTRY_QS_SOCK")
        connected: path !== ""
        parser: SplitParser {
            onRead: line => root.handleMessage(line)
        }
        onConnectionStateChanged: {
            if (connected) {
                root.wasConnected = true;
            } else if (root.wasConnected) {
                Qt.quit();
            }
        }
        onError: Qt.quit()
    }

    Timer {
        id: quitFallbackTimer
        interval: 150
        repeat: false
        onTriggered: Qt.quit()
    }

    Timer {
        id: inactivityTimer
        repeat: false
        onTriggered: root.sendResponse({ status: "timeout" })
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: overlayWindow
            required property ShellScreen modelData

            screen: modelData
            visible: root.ready
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "pinentry-qs"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            function focusCurrentField() {
                if (!root.ready) return;
                Qt.callLater(function() {
                    if (root.mode === "getpin") {
                        if (root.activeField === 1 && root.repeatPrompt !== "") {
                            repeatInput.forceActiveFocus();
                            repeatInput.cursorPosition = repeatInput.text.length;
                        } else {
                            pinInput.forceActiveFocus();
                            pinInput.cursorPosition = pinInput.text.length;
                        }
                    } else {
                        cardRoot.forceActiveFocus();
                    }
                });
            }

            onVisibleChanged: {
                if (visible) focusCurrentField();
            }

            Connections {
                target: root
                function onFocusRequested() {
                    overlayWindow.focusCurrentField();
                }
                function onActiveFieldChanged() {
                    overlayWindow.focusCurrentField();
                }
            }

            // Translucent backdrop scrim
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(root.cScrim.r, root.cScrim.g, root.cScrim.b, 0.45)
                opacity: root.ready ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }

            // Centered Material 3 modal card
            Rectangle {
                id: cardRoot
                anchors.centerIn: parent
                width: Math.min(root.s(460), parent.width - root.s(48))
                implicitHeight: contentCol.implicitHeight + root.s(44)
                height: implicitHeight
                radius: root.s(20)
                color: root.cSurfaceContainer
                border.color: root.cOutlineVariant
                border.width: 1
                focus: root.mode !== "getpin"

                scale: root.ready ? 1.0 : 0.96
                opacity: root.ready ? 1.0 : 0.0
                Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: root.submitCancel()
                Keys.onReturnPressed: {
                    if (root.mode !== "getpin") root.submitOk();
                }
                Keys.onEnterPressed: {
                    if (root.mode !== "getpin") root.submitOk();
                }

                ColumnLayout {
                    id: contentCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: root.s(22)
                    }
                    spacing: root.s(14)

                    // Header: icon badge + title
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.s(12)

                        Rectangle {
                            width: root.s(38)
                            height: root.s(38)
                            radius: root.s(12)
                            color: root.cPrimaryContainer

                            Image {
                                anchors.centerIn: parent
                                width: root.s(20)
                                height: root.s(20)
                                sourceSize: Qt.size(root.s(20), root.s(20))
                                source: root.keyIconSvg(root.cOnPrimaryContainer.toString())
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.titleText
                            color: root.cOnSurface
                            font.family: root.uiFont
                            font.pixelSize: root.fs(16)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                    }

                    // Structured GPG description (highlighted bold email)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.s(10)
                        visible: root.keyEmail !== ""

                        Text {
                            Layout.fillWidth: true
                            visible: root.descHeader !== ""
                            text: root.descHeader
                            color: root.cOnSurfaceVariant
                            font.family: root.uiFont
                            font.pixelSize: root.fs(12.5)
                            wrapMode: Text.WordWrap
                            lineHeight: 1.25
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: keyInfoCol.implicitHeight + root.s(22)
                            radius: root.s(14)
                            color: root.cSurfaceContainerHigh
                            border.color: root.cOutlineVariant
                            border.width: 1

                            ColumnLayout {
                                id: keyInfoCol
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    margins: root.s(11)
                                }
                                spacing: root.s(4)

                                Text {
                                    Layout.fillWidth: true
                                    visible: root.keyName !== ""
                                    text: root.keyName
                                    color: root.cOnSurface
                                    font.family: root.uiFont
                                    font.pixelSize: root.fs(13)
                                    font.weight: Font.Medium
                                    wrapMode: Text.WordWrap
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: root.keyEmail
                                    color: root.cPrimary
                                    font.family: root.uiFont
                                    font.pixelSize: root.fs(14)
                                    font.bold: true
                                    wrapMode: Text.WrapAnywhere
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: root.keyMeta !== ""
                                    text: root.keyMeta
                                    color: root.cOnSurfaceVariant
                                    font.family: root.monoFont
                                    font.pixelSize: root.fs(11)
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.25
                                    Layout.topMargin: root.s(2)
                                }
                            }
                        }
                    }

                    // Fallback description (non-GPG prompts, still bolds any email)
                    Text {
                        Layout.fillWidth: true
                        visible: root.keyEmail === "" && root.descHtml !== ""
                        text: root.descHtml
                        textFormat: Text.StyledText
                        color: root.cOnSurfaceVariant
                        font.family: root.uiFont
                        font.pixelSize: root.fs(12.5)
                        wrapMode: Text.WordWrap
                        lineHeight: 1.3
                    }

                    // Error banner
                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.errorText !== ""
                        implicitHeight: errRow.implicitHeight + root.s(16)
                        radius: root.s(10)
                        color: root.cErrorContainer

                        RowLayout {
                            id: errRow
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: root.s(12)
                                rightMargin: root.s(12)
                            }
                            spacing: root.s(8)

                            Image {
                                width: root.s(16)
                                height: root.s(16)
                                sourceSize: Qt.size(root.s(16), root.s(16))
                                source: root.errorIconSvg(root.cOnErrorContainer.toString())
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.errorText
                                color: root.cOnErrorContainer
                                font.family: root.uiFont
                                font.pixelSize: root.fs(12)
                                font.weight: Font.Medium
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    // Passphrase input section
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.s(6)
                        visible: root.mode === "getpin"

                        Text {
                            Layout.fillWidth: true
                            text: root.promptText
                            color: root.cOnSurfaceVariant
                            font.family: root.uiFont
                            font.pixelSize: root.fs(12)
                            font.weight: Font.Medium
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: root.s(44)
                            radius: root.s(12)
                            color: root.cSurfaceContainerHighest
                            border.color: (pinInput.activeFocus || root.activeField === 0) ? root.cPrimary : root.cOutlineVariant
                            border.width: (pinInput.activeFocus || root.activeField === 0) ? 2 : 1

                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: root.s(14)
                                    rightMargin: root.s(8)
                                }
                                spacing: root.s(6)

                                TextInput {
                                    id: pinInput
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    color: root.cOnSurface
                                    selectionColor: root.cPrimaryContainer
                                    selectedTextColor: root.cOnPrimaryContainer
                                    font.family: root.showPassword ? root.monoFont : root.uiFont
                                    font.pixelSize: root.fs(13.5)
                                    echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                    clip: true
                                    selectByMouse: true
                                    focus: root.mode === "getpin" && root.activeField === 0

                                    onTextEdited: root.pinValue = text
                                    onActiveFocusChanged: {
                                        if (activeFocus) {
                                            root.activeField = 0;
                                        }
                                    }

                                    Connections {
                                        target: root
                                        function onPinValueChanged() {
                                            if (pinInput.text !== root.pinValue) {
                                                pinInput.text = root.pinValue;
                                                pinInput.cursorPosition = pinInput.text.length;
                                            }
                                        }
                                    }

                                    Keys.onEscapePressed: root.submitCancel()
                                    Keys.onReturnPressed: {
                                        if (root.repeatPrompt !== "") {
                                            root.activeField = 1;
                                            repeatInput.forceActiveFocus();
                                        } else {
                                            root.submitOk();
                                        }
                                    }
                                    Keys.onEnterPressed: {
                                        if (root.repeatPrompt !== "") {
                                            root.activeField = 1;
                                            repeatInput.forceActiveFocus();
                                        } else {
                                            root.submitOk();
                                        }
                                    }
                                    Keys.onPressed: event => {
                                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_R) {
                                            root.showPassword = !root.showPassword;
                                            event.accepted = true;
                                        }
                                    }
                                }

                                Rectangle {
                                    width: root.s(30)
                                    height: root.s(30)
                                    radius: root.s(8)
                                    color: eyeArea.containsMouse ? root.cSurfaceContainerHigh : "transparent"

                                    Image {
                                        anchors.centerIn: parent
                                        width: root.s(18)
                                        height: root.s(18)
                                        sourceSize: Qt.size(root.s(18), root.s(18))
                                        source: root.eyeIconSvg(root.cOnSurfaceVariant.toString(), root.showPassword)
                                    }

                                    MouseArea {
                                        id: eyeArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.showPassword = !root.showPassword;
                                            root.focusRequested();
                                        }
                                    }
                                }
                            }
                        }

                        // Optional repeat passphrase field (SETREPEAT)
                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: root.s(6)
                            visible: root.repeatPrompt !== ""
                            text: root.repeatPrompt
                            color: root.cOnSurfaceVariant
                            font.family: root.uiFont
                            font.pixelSize: root.fs(12)
                            font.weight: Font.Medium
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            visible: root.repeatPrompt !== ""
                            height: root.s(44)
                            radius: root.s(12)
                            color: root.cSurfaceContainerHighest
                            border.color: (repeatInput.activeFocus || root.activeField === 1) ? root.cPrimary : root.cOutlineVariant
                            border.width: (repeatInput.activeFocus || root.activeField === 1) ? 2 : 1

                            TextInput {
                                id: repeatInput
                                anchors {
                                    fill: parent
                                    leftMargin: root.s(14)
                                    rightMargin: root.s(14)
                                }
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.cOnSurface
                                selectionColor: root.cPrimaryContainer
                                selectedTextColor: root.cOnPrimaryContainer
                                font.family: root.showPassword ? root.monoFont : root.uiFont
                                font.pixelSize: root.fs(13.5)
                                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                clip: true
                                selectByMouse: true
                                focus: root.mode === "getpin" && root.activeField === 1

                                onTextEdited: root.repeatValue = text
                                onActiveFocusChanged: {
                                    if (activeFocus) {
                                        root.activeField = 1;
                                    }
                                }

                                Connections {
                                    target: root
                                    function onRepeatValueChanged() {
                                        if (repeatInput.text !== root.repeatValue) {
                                            repeatInput.text = root.repeatValue;
                                            repeatInput.cursorPosition = repeatInput.text.length;
                                        }
                                    }
                                }

                                Keys.onEscapePressed: root.submitCancel()
                                Keys.onReturnPressed: root.submitOk()
                                Keys.onEnterPressed: root.submitOk()
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_R) {
                                        root.showPassword = !root.showPassword;
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                    }

                    // Action buttons
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: root.s(4)
                        spacing: root.s(10)

                        Item { Layout.fillWidth: true }

                        // Cancel button
                        Rectangle {
                            visible: root.mode !== "message" && !(root.mode === "confirm" && root.oneButton)
                            implicitWidth: cancelTxt.implicitWidth + root.s(28)
                            height: root.s(36)
                            radius: root.s(12)
                            color: cancelMouse.containsMouse ? root.cSurfaceContainerHigh : "transparent"
                            border.color: root.cOutlineVariant
                            border.width: 1

                            Text {
                                id: cancelTxt
                                anchors.centerIn: parent
                                text: root.cancelLabel
                                color: root.cOnSurfaceVariant
                                font.family: root.uiFont
                                font.pixelSize: root.fs(12.5)
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: cancelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.submitCancel()
                            }
                        }

                        // Optional Not-OK button for 3-button CONFIRM
                        Rectangle {
                            visible: root.mode === "confirm" && !root.oneButton && root.notOkLabel !== ""
                            implicitWidth: notOkTxt.implicitWidth + root.s(28)
                            height: root.s(36)
                            radius: root.s(12)
                            color: notOkMouse.containsMouse ? root.cSurfaceContainerHighest : root.cSecondaryContainer

                            Text {
                                id: notOkTxt
                                anchors.centerIn: parent
                                text: root.notOkLabel
                                color: root.cOnSecondaryContainer
                                font.family: root.uiFont
                                font.pixelSize: root.fs(12.5)
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: notOkMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.submitNotOk()
                            }
                        }

                        // Primary OK button
                        Rectangle {
                            implicitWidth: Math.max(root.s(82), okTxt.implicitWidth + root.s(32))
                            height: root.s(36)
                            radius: root.s(12)
                            color: okMouse.containsMouse ? Qt.lighter(root.cPrimary, 1.07) : root.cPrimary

                            Text {
                                id: okTxt
                                anchors.centerIn: parent
                                text: root.okLabel
                                color: root.cOnPrimary
                                font.family: root.uiFont
                                font.pixelSize: root.fs(12.5)
                                font.weight: Font.DemiBold
                            }

                            MouseArea {
                                id: okMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.submitOk()
                            }
                        }
                    }
                }
            }
        }
    }
}
