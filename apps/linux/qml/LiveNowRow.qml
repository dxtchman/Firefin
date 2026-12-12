import QtQuick

// Media Home's Live TV row: what's on now, channel by channel, with how far in it is. Click one to watch it.
Column {
    id: row
    width: parent ? parent.width : 800
    visible: win.liveAccounts.length > 0 && win.liveChannels.length > 0
    readonly property real cardWidth: Math.round(Math.max(210, Math.min(260, (width - 32) / 4.6)))

    Text {
        leftPadding: 16
        rightPadding: 16
        topPadding: 20
        bottomPadding: 10
        width: parent.width
        text: "Live TV"
        color: Theme.text
        font.pixelSize: Theme.titleMedium
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
    ListView {
        id: list
        width: parent.width
        height: 92
        orientation: ListView.Horizontal
        spacing: 12
        leftMargin: 16
        rightMargin: 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: win.liveChannels
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: function(w) {
                var d = Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y) ? w.angleDelta.x : w.angleDelta.y
                var max = Math.max(-list.leftMargin, list.contentWidth - list.width + list.rightMargin)
                list.contentX = Math.max(-list.leftMargin, Math.min(max, list.contentX - d))
            }
        }
        delegate: Item {
            id: card
            readonly property var c: modelData
            readonly property var now: c.now
            width: row.cardWidth
            height: 88
            GlassCard {
                anchors.fill: parent
                radius: 18
                hovered: press.containsMouse
                Rectangle {
                    id: logoBox
                    x: 10
                    y: 10
                    width: 64
                    height: 44
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.07)
                    Image {
                        id: logo
                        anchors.fill: parent
                        anchors.margins: 4
                        source: card.c.logo || ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: status === Image.Ready
                    }
                    Text { anchors.centerIn: parent; visible: !logo.visible; text: card.c.number || ""; color: Theme.dim; font.pixelSize: Theme.titleSmall; font.weight: Font.DemiBold }
                }
                Column {
                    x: logoBox.x + logoBox.width + 10
                    y: 10
                    width: parent.width - x - 10
                    spacing: 1
                    Text { width: parent.width; text: (card.c.number ? card.c.number + "  " : "") + (card.c.name || ""); color: Theme.dim; font.pixelSize: Theme.labelMedium; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { width: parent.width; text: card.now ? card.now.name : "Nothing on"; color: Theme.text; font.pixelSize: Theme.bodyMedium; font.weight: Font.DemiBold; elide: Text.ElideRight }
                }
                Rectangle {
                    visible: !!card.now
                    x: 10
                    y: parent.height - 18
                    width: parent.width - 20
                    height: 3
                    radius: 2
                    color: Qt.rgba(1, 1, 1, 0.14)
                    Rectangle {
                        width: parent.width * (card.now && card.now.endMs > card.now.startMs ? Math.max(0, Math.min(1, (win.nowMs - card.now.startMs) / (card.now.endMs - card.now.startMs))) : 0)
                        height: parent.height
                        radius: 2
                        color: Theme.text
                    }
                }
                Press { id: press; onClicked: win.playLive(card.c.id, win.liveAccounts[0]) }
            }
        }
    }
}
