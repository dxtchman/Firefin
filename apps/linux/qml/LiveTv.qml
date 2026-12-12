import QtQuick
import QtQuick.Controls

// Live TV: the channels with what's on (how far in it is, and what's next), and the guide grid (channels down, time
// across, a line at now). Click a channel or a programme that's on to watch; any other programme shows its details.
Item {
    id: live
    property string accountId: ""
    property bool active: false
    property string view: win.dev.liveView || "channels"   // "channels" or "guide"
    property var guide: null                                // {startMs, endMs, channels: [{..., programs: []}]}
    property var picked: null                               // the programme the dialog shows
    property string problem: ""
    readonly property real pph: 300                         // pixels per hour in the guide
    readonly property int labelW: 150
    readonly property int rowH: 66
    readonly property int headH: 36
    readonly property var channels: win.liveChannels

    function clock(ms) { return Qt.formatDateTime(new Date(ms), "h:mm AP") }
    function airing(p) { return !!p && p.startMs <= win.nowMs && win.nowMs < p.endMs }
    function progress(p) { return p && p.endMs > p.startMs ? Math.max(0, Math.min(1, (win.nowMs - p.startMs) / (p.endMs - p.startMs))) : 0 }
    function watch(channelId) { win.playLive(channelId, live.accountId) }
    function loadGuide() {
        if (live.accountId === "") return
        if (win.dev.liveSample) { guide = win.liveSampleGuide(); positionNow(); return }
        core.call("livetv.guide", { accountId: live.accountId, hours: 6 }, function(ok, r) {
            if (ok) { guide = r; problem = ""; positionNow() } else problem = r.message
        })
    }
    function positionNow() {
        if (!guide) return
        grid.contentX = Math.max(0, (win.nowMs - guide.startMs) / 3600000 * pph - 90)
    }
    onActiveChanged: if (active) { win.refreshLive(); if (view === "guide") loadGuide() }
    onPickedChanged: if (picked) details.open()
    onViewChanged: if (view === "guide" && !guide) loadGuide()
    Component.onCompleted: if (view === "guide") loadGuide()

    Row {
        id: tabs
        x: 16
        y: 2
        spacing: 8
        Chip { label: "Channels"; icon: "tv"; small: true; selected: live.view === "channels"; onClicked: live.view = "channels" }
        Chip { label: "Guide"; small: true; selected: live.view === "guide"; onClicked: live.view = "guide" }
    }
    Text {
        anchors { right: parent.right; rightMargin: 16; verticalCenter: tabs.verticalCenter }
        visible: live.problem !== ""
        text: live.problem
        color: Theme.error
        font.pixelSize: Theme.bodySmall
    }
    Item {
        anchors { left: parent.left; right: parent.right; top: tabs.bottom; topMargin: 10; bottom: parent.bottom }
        clip: true

        // ---------------------------------------------------------------- the channel list
        ListView {
            id: list
            anchors.fill: parent
            visible: live.view === "channels"
            model: live.channels
            spacing: 8
            bottomMargin: win.bottomRoom
            boundsBehavior: Flickable.StopAtBounds
            maximumFlickVelocity: 4000
            ScrollBar.vertical: GlassScrollBar {}
            property real lastY: 0
            onContentYChanged: { win.scrolledBy(contentY - lastY, contentY); lastY = contentY }
            delegate: Item {
                id: row
                width: list.width
                height: 84
                readonly property var c: modelData
                readonly property var now: c.now
                readonly property var nxt: c.next
                GlassCard {
                    x: 16
                    width: parent.width - 32
                    height: 80
                    radius: 18
                    hovered: press.containsMouse
                    Rectangle {
                        id: logoBox
                        x: 10
                        y: 10
                        width: 104
                        height: 60
                        radius: 12
                        color: Qt.rgba(1, 1, 1, 0.07)
                        Image {
                            id: logo
                            anchors.fill: parent
                            anchors.margins: 6
                            source: row.c.logo || ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Text { anchors.centerIn: parent; visible: !logo.visible; text: row.c.number || ""; color: Theme.dim; font.pixelSize: Theme.titleMedium; font.weight: Font.DemiBold }
                    }
                    Column {
                        x: logoBox.x + logoBox.width + 14
                        y: 9
                        width: parent.width - x - 14
                        spacing: 2
                        Row {
                            spacing: 8
                            Text { text: row.c.number || ""; color: Theme.dim; font.pixelSize: Theme.labelLarge; font.weight: Font.DemiBold }
                            Text { text: row.c.name || ""; color: Theme.text; font.pixelSize: Theme.titleSmall; font.weight: Font.DemiBold }
                        }
                        Text {
                            width: parent.width
                            text: row.now ? row.now.name + (row.now.episodeTitle ? "  ·  " + row.now.episodeTitle : "") : "Nothing in the guide"
                            color: Theme.text
                            font.pixelSize: Theme.bodyMedium
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: !!row.now
                            width: parent.width
                            height: 3
                            radius: 2
                            color: Qt.rgba(1, 1, 1, 0.14)
                            Rectangle { width: parent.width * live.progress(row.now); height: parent.height; radius: 2; color: Theme.text }
                        }
                        Text {
                            width: parent.width
                            visible: !!row.nxt
                            text: row.nxt ? "Next · " + live.clock(row.nxt.startMs) + "  " + row.nxt.name : ""
                            color: Theme.dim
                            font.pixelSize: Theme.bodySmall
                            elide: Text.ElideRight
                        }
                    }
                    Press { id: press; onClicked: live.watch(row.c.id) }
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: live.view === "channels" && live.channels.length === 0
            text: "No channels yet."
            color: Theme.dim
            font.pixelSize: Theme.bodyLarge
        }

        // ---------------------------------------------------------------- the guide
        Flickable {
            id: grid
            anchors.fill: parent
            visible: live.view === "guide"
            readonly property var rows: live.guide ? live.guide.channels : []
            contentWidth: live.labelW + (live.guide ? (live.guide.endMs - live.guide.startMs) / 3600000 * live.pph : 0)
            contentHeight: live.headH + rows.length * live.rowH + win.bottomRoom
            flickableDirection: Flickable.HorizontalAndVerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            maximumFlickVelocity: 4000
            ScrollBar.vertical: GlassScrollBar {}
            property real lastY: 0
            onContentYChanged: { win.scrolledBy(contentY - lastY, contentY); lastY = contentY }

            // The programmes.
            Repeater {
                model: grid.rows
                Item {
                    id: lane
                    readonly property var channel: modelData
                    y: live.headH + index * live.rowH
                    width: grid.contentWidth
                    height: live.rowH
                    Repeater {
                        model: lane.channel.programs || []
                        Item {
                            id: cell
                            readonly property var p: modelData
                            readonly property real from: Math.max(p.startMs, live.guide.startMs)
                            x: live.labelW + (from - live.guide.startMs) / 3600000 * live.pph
                            y: 3
                            width: Math.max(8, (p.endMs - from) / 3600000 * live.pph - 4)
                            height: live.rowH - 6
                            GlassCard {
                                anchors.fill: parent
                                radius: 12
                                lens: live.airing(cell.p)
                                hovered: cellPress.containsMouse
                            }
                            Column {
                                x: 10
                                y: 8
                                width: parent.width - 18
                                spacing: 2
                                Text { width: parent.width; text: cell.p.name; color: Theme.text; font.pixelSize: Theme.bodyMedium; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                Text { width: parent.width; text: live.clock(cell.p.startMs) + " – " + live.clock(cell.p.endMs); color: Theme.dim; font.pixelSize: Theme.labelSmall; elide: Text.ElideRight }
                            }
                            Press {
                                id: cellPress
                                onClicked: live.picked = { p: cell.p, channel: lane.channel }
                            }
                        }
                    }
                }
            }
            // The line at now.
            Rectangle {
                visible: !!live.guide
                x: live.labelW + (win.nowMs - (live.guide ? live.guide.startMs : 0)) / 3600000 * live.pph - 1
                y: live.headH
                width: 2
                height: grid.rows.length * live.rowH
                radius: 1
                color: "#FF4D4D"
                opacity: 0.9
            }
            // The times, staying at the top.
            Rectangle {
                x: 0
                y: grid.contentY
                z: 5
                width: grid.contentWidth
                height: live.headH
                color: Qt.rgba(0.04, 0.03, 0.06, 1)
                Repeater {
                    model: live.guide ? Math.ceil((live.guide.endMs - live.guide.startMs) / 1800000) : 0
                    Text {
                        readonly property real at: live.guide.startMs + index * 1800000
                        x: live.labelW + index * live.pph / 2 + 4
                        anchors.verticalCenter: parent.verticalCenter
                        text: live.clock(at)
                        color: Theme.dim
                        font.pixelSize: Theme.labelMedium
                    }
                }
            }
            // The channels, staying at the left.
            Rectangle {
                x: grid.contentX
                y: grid.contentY
                z: 6
                width: live.labelW
                height: live.headH
                color: Qt.rgba(0.04, 0.03, 0.06, 1)
            }
            Repeater {
                model: grid.rows
                Rectangle {
                    readonly property var channel: modelData
                    x: grid.contentX
                    y: live.headH + index * live.rowH
                    z: 6
                    width: live.labelW
                    height: live.rowH
                    color: Qt.rgba(0.04, 0.03, 0.06, 1)
                    Image {
                        id: smallLogo
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 64
                        height: 40
                        source: channel.logo || ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: status === Image.Ready
                    }
                    Text {
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !smallLogo.visible
                        text: channel.number || ""
                        color: Theme.dim
                        font.pixelSize: Theme.titleSmall
                        font.weight: Font.DemiBold
                    }
                    Column {
                        x: 78
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 84
                        Text { text: channel.number || ""; visible: smallLogo.visible; color: Theme.dim; font.pixelSize: Theme.labelSmall; font.weight: Font.DemiBold }
                        Text { width: parent.width; text: channel.name || ""; color: Theme.text; font.pixelSize: Theme.labelMedium; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    }
                    Press { onClicked: live.watch(channel.id) }
                }
            }
        }
    }

    // A programme: what it is and when; Watch when it's on now.
    GlassDialog {
        id: details
        panelWidth: 480
        onIsOpenChanged: if (!isOpen) live.picked = null
        title: live.picked ? live.picked.p.name : ""
        text: live.picked ? (live.picked.channel.number + "  " + live.picked.channel.name + "  ·  " + live.clock(live.picked.p.startMs) + " – " + live.clock(live.picked.p.endMs)
                             + (live.picked.p.episodeTitle ? "\n" + live.picked.p.episodeTitle : "")) : ""
        Text {
            visible: !!live.picked && !!live.picked.p.overview
            width: parent.width
            text: live.picked ? (live.picked.p.overview || "") : ""
            color: Theme.text
            font.pixelSize: Theme.bodyMedium
            wrapMode: Text.WordWrap
            maximumLineCount: 8
            elide: Text.ElideRight
        }
        buttons: [
            PillButton { text: "Close"; kind: "glass"; onClicked: details.close() },
            PillButton {
                visible: !!live.picked && live.airing(live.picked.p)
                text: "Watch now"
                icon: "play"
                onClicked: { var id = live.picked.channel.id; details.close(); live.watch(id) }
            }
        ]
    }
}
