import QtQuick

// The bottom bubble, after Apple Music's: the tab bar and the mini player as one floating shape of clear glass, the
// song on top (when one plays) and Media, Music and Profile under it; the chosen tab full white, the others dimmer.
// Scrolled down, it folds with a spring: the tabs slide together into one round home button and the song becomes a
// capsule beside it, the two in one centred group at the bubble's own bottom margin. Click the home button (or scroll
// up) to open it again. Drag the tabs down to tuck the bar into a chevron button; drag the song down to tuck it into a
// small cover pill: beside the home button when folded, above the bubble when open, alone when both are tucked.
// On a page over the tabs there are no tabs: just the song, in its own capsule (or its pill).
Item {
    id: bubble
    readonly property bool tabsOn: win.tabBarShown
    readonly property bool songOn: win.miniShown && !win.songTucked
    readonly property bool pillOn: win.miniShown && win.songTucked
    readonly property bool tucked: tabsOn && win.barTucked
    readonly property bool folded: tabsOn && (win.barCompact || win.barTucked)
    readonly property bool leadOn: tabsOn && !(tucked && pillOn)
    readonly property real fh: Theme.floatH
    readonly property real gap: Theme.floatGap
    readonly property real pillW: Theme.pillW
    // 0 open, 1 folded: everything follows this one spring.
    property real t: folded ? 1 : 0
    Behavior on t { SpringAnimation { spring: 4; damping: 0.42; epsilon: 0.001 } }
    // 1 while a song shows in the bubble; 1 while it is a tucked pill; 1 while the bar is tucked; 1 while the home button shows.
    property real p: songOn ? 1 : 0
    Behavior on p { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
    property real s: pillOn ? 1 : 0
    Behavior on s { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
    property real tk: tucked ? 1 : 0
    Behavior on tk { NumberAnimation { duration: 200 } }
    property real lead: leadOn ? 1 : 0
    Behavior on lead { NumberAnimation { duration: 200 } }
    readonly property real tc: Math.max(0, Math.min(1, t))
    readonly property real openH: Theme.barHeight + fh * p
    function lerp(a, b, k) { return a + (b - a) * k }

    // The folded group: home button (or chevron) and the song's capsule or pill, centred with one gap.
    readonly property real capW: Math.max(0, Math.min(width - fh - gap - 24, 300))
    readonly property real trailTarget: pillOn ? pillW : (songOn ? capW : 0)
    readonly property real groupW: (leadOn ? fh : 0) + (leadOn && trailTarget > 0 ? gap : 0) + trailTarget
    property real leadX: (width - groupW) / 2
    property real trailX: (width - groupW) / 2 + (leadOn ? fh + gap : 0)
    Behavior on leadX { SpringAnimation { spring: 4; damping: 0.42; epsilon: 0.01 } }
    Behavior on trailX { SpringAnimation { spring: 4; damping: 0.42; epsilon: 0.01 } }

    readonly property real bubbleH: Math.max(0, lerp(openH, fh, t))
    // Room above the open bubble for the tucked song's pill.
    readonly property real extra: tabsOn ? (fh + gap) * s * (1 - tc) : 0
    height: tabsOn ? bubbleH + extra : ((songOn || pillOn) ? fh : 0)

    FloatingGlass {
        id: glass
        visible: bubble.tabsOn && bubble.lead > 0.01
        opacity: bubble.lead
        scale: bubble.lerp(0.6, 1, bubble.lead)
        anchors.bottom: parent.bottom
        source: win.glassSource
        shadowSize: 16
        x: bubble.lerp(0, bubble.leadX, bubble.t)
        width: Math.max(0, bubble.lerp(bubble.width, bubble.fh, bubble.t))
        height: bubble.bubbleH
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
        // Drag the tabs down to tuck the bar.
        DragHandler {
            target: null
            enabled: !bubble.folded
            yAxis.enabled: true
            xAxis.enabled: false
            onActiveChanged: if (!active && activeTranslation.y > 30) win.barTucked = true
        }
        Repeater {
            model: win.tabs
            Item {
                id: slot
                readonly property bool chosen: modelData.id === win.currentTab
                readonly property real slotW: tabs.width / Math.max(1, win.tabs.length)
                x: index * slotW + (bubble.leadX + 24 - (index + 0.5) * slotW) * bubble.t
                width: slotW
                height: tabs.height
                opacity: 1 - bubble.tc
                // Under the mouse, a lens of brighter glass.
                GlassCard {
                    anchors.fill: parent
                    lens: true
                    opacity: !bubble.folded && press.containsMouse ? (press.pressed ? 0.9 : 0.55) : 0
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
                Press { id: press; enabled: !bubble.folded; onClicked: win.tab = modelData.id }
            }
        }
    }

    // The song: a row inside the bubble; folded, a capsule of its own beside the home button.
    MiniPlayer {
        visible: bubble.p > 0.01
        opacity: bubble.p
        glassOpacity: bubble.tabsOn ? bubble.tc : 1
        x: bubble.tabsOn ? bubble.lerp(4, bubble.trailX, bubble.t) : 0
        width: bubble.tabsOn ? Math.max(0, bubble.lerp(bubble.width - 8, bubble.capW, bubble.t)) : bubble.width
        height: bubble.fh
        y: bubble.height - height - (bubble.tabsOn ? bubble.lerp(58, 0, bubble.t) : 0)
    }

    // The tucked song: a pill above the open bubble, beside the home button when folded, alone on a page.
    FloatingGlass {
        id: pill
        visible: bubble.s > 0.01
        opacity: bubble.s
        scale: bubble.lerp(0.8, 1, bubble.s)
        source: win.glassSource
        tint: Theme.surface
        shadowSize: 16
        width: bubble.pillW
        height: bubble.fh
        x: bubble.tabsOn ? bubble.lerp((bubble.width - width) / 2, bubble.trailX, bubble.t) : (bubble.width - width) / 2
        y: bubble.height - height - (bubble.tabsOn ? bubble.lerp(bubble.bubbleH + bubble.gap, 0, bubble.t) : 0)
        Cover {
            id: pillArt
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            height: 40
            round: true
            source: Theme.image(win.music && win.music.song ? win.music.song : (win.elsewhere ? win.elsewhere.item : null))
        }
        Icon { anchors { left: pillArt.right; leftMargin: 8; verticalCenter: parent.verticalCenter } name: "up"; size: 26 }
        Press { enabled: pill.visible; onClicked: win.bringBack() }
    }

    // The home button (a chevron while the bar is tucked), over the bubble's glass once folded. Click it to open the bar.
    Item {
        visible: bubble.tabsOn && bubble.lead * bubble.tc > 0.01
        opacity: bubble.lead * bubble.tc
        anchors.bottom: parent.bottom
        x: bubble.leadX
        width: bubble.fh
        height: bubble.fh
        Icon { anchors.centerIn: parent; anchors.verticalCenterOffset: -0.5; name: "home"; size: 26; opacity: 1 - bubble.tk }
        Icon { anchors.centerIn: parent; name: "up"; size: 30; opacity: bubble.tk }
        Press { enabled: bubble.folded && bubble.leadOn; onClicked: bubble.tucked ? win.bringBack() : win.barCompact = false }
    }
}
