import QtQuick

// The bottom bubble, after Apple Music's: the tab bar and the mini player as one floating shape of clear glass, the
// song on top (when one plays) and Media, Music and Profile under it; the chosen tab full white, the others dimmer.
// Scrolled down, it folds with a spring: the tabs slide together into one round home button on the left, showing the
// tab you're on, and the song becomes a capsule beside it. Click the home button (or scroll up) to open it again.
// On a page over the tabs there are no tabs: just the song, in its own capsule.
Item {
    id: bubble
    readonly property bool tabsOn: win.tabBarShown
    readonly property bool songOn: win.miniShown
    readonly property bool collapsed: tabsOn && win.barCompact
    // 0 open, 1 folded: everything follows this one spring.
    property real t: collapsed ? 1 : 0
    Behavior on t { SpringAnimation { spring: 4; damping: 0.42; epsilon: 0.001 } }
    // 1 while a song shows in the bubble.
    property real p: songOn ? 1 : 0
    Behavior on p { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
    readonly property real tc: Math.max(0, Math.min(1, t))
    readonly property real openH: Theme.barHeight + 54 * p
    function lerp(a, b, k) { return a + (b - a) * k }

    height: tabsOn ? Math.max(0, lerp(openH, 54, t)) : (songOn ? Theme.barHeight : 0)

    FloatingGlass {
        id: glass
        visible: bubble.tabsOn
        anchors.bottom: parent.bottom
        source: win.glassSource
        width: Math.max(0, bubble.lerp(bubble.width, 54, bubble.t))
        height: Math.max(0, bubble.lerp(bubble.openH, 54, bubble.t))
        radius: Math.min(height / 2, 31)
    }

    // The tabs. Folded, they all sit on the home button and only the chosen one shows.
    Item {
        id: tabs
        visible: bubble.tabsOn
        x: 4
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: bubble.width - 8
        height: 54
        Repeater {
            model: win.tabs
            Item {
                id: slot
                readonly property bool chosen: modelData.id === win.currentTab
                readonly property real slotW: tabs.width / Math.max(1, win.tabs.length)
                x: index * slotW + (23 - (index + 0.5) * slotW) * bubble.t
                width: slotW
                height: tabs.height
                opacity: chosen ? 1 : 1 - bubble.tc
                // Under the mouse, a lens of brighter glass.
                GlassCard {
                    anchors.fill: parent
                    lens: true
                    opacity: !bubble.collapsed && press.containsMouse ? (press.pressed ? 0.9 : 0.55) : 0
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }
                Column {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 7 * bubble.t
                    spacing: 1
                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: modelData.icon
                        size: 24
                        color: slot.chosen ? Theme.text : Theme.alpha(Theme.text, 0.62)
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        opacity: 1 - bubble.tc
                        text: modelData.title
                        color: slot.chosen ? Theme.text : Theme.alpha(Theme.text, 0.62)
                        font.pixelSize: 11
                        font.weight: slot.chosen ? Font.DemiBold : Font.Medium
                    }
                }
                Press { id: press; enabled: !bubble.collapsed; onClicked: win.tab = modelData.id }
            }
        }
    }

    // A hairline between the song and the tabs while they share the bubble.
    Rectangle {
        visible: bubble.tabsOn
        x: 24
        width: bubble.width - 48
        height: 1
        y: bubble.height - 58
        color: Qt.rgba(1, 1, 1, 0.10)
        opacity: (1 - bubble.tc) * bubble.p
    }

    // The song: a row inside the bubble; folded, a capsule of its own beside the home button.
    MiniPlayer {
        visible: bubble.p > 0.01
        opacity: bubble.p
        glassOpacity: bubble.tabsOn ? bubble.tc : 1
        x: bubble.tabsOn ? bubble.lerp(4, 62, bubble.t) : 0
        width: bubble.tabsOn ? Math.max(0, bubble.lerp(bubble.width - 8, bubble.width - 62, bubble.t)) : bubble.width
        height: bubble.tabsOn ? 54 : Theme.barHeight
        y: bubble.height - height - (bubble.tabsOn ? bubble.lerp(58, 0, bubble.t) : 0)
    }

    // Folded, the home button: click it to open the bar.
    Item {
        visible: bubble.collapsed
        anchors.bottom: parent.bottom
        width: 54
        height: 54
        Press { onClicked: win.barCompact = false }
    }
}
