import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Le menu de placement d'une fenêtre : clic droit n'importe où sur sa barre, il s'ouvre sous la souris.
// hyprbars signale le clic par macspaces.menu (hypr/macshell-spaces.lua) ; macspaces.arrange place la fenêtre.
Scope {
    id: root
    required property var hub
    property string address: ""
    property string state: ""           // "" | full | placed : ce que « Taille précédente » peut défaire
    property real gx: 0                 // où la souris a cliqué, dans l'espace des écrans
    property real gy: 0
    property bool opened: false
    readonly property bool dark: hub.bar.panelDarkMode
    readonly property color label: dark ? "#f5f5f7" : "#1d1d1f"
    readonly property color accent: hub.bar.accent

    function show(addr, x, y, st) {
        if (!/^(0x)?[0-9a-fA-F]+$/.test(addr)) return;
        address = addr; gx = x; gy = y; state = st;
        opened = true;
    }
    function run(where) {
        opened = false;
        Quickshell.execDetached(["hyprctl", "eval", "macspaces.arrange('" + address + "','" + where + "')"]);
    }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name !== "custom") return;
            var f = ev.data.split(",");
            if (f[0] === "macshell-menu") root.show(f[1], Number(f[2]), Number(f[3]), f[4]);
        }
    }
    component Entry: Rectangle {
        id: en
        property string text: ""
        property string where: ""
        width: parent.width; height: 26; radius: 7
        color: ema.containsMouse ? root.accent : "transparent"
        Accessible.role: Accessible.MenuItem
        Accessible.name: text
        Accessible.onPressAction: root.run(where)
        Text {
            x: 9; anchors.verticalCenter: parent.verticalCenter
            text: en.text
            color: ema.containsMouse ? "white" : root.label
            font.family: root.hub.bar.fontFamily; font.pixelSize: 13
        }
        MouseArea { id: ema; anchors.fill: parent; hoverEnabled: true; onClicked: root.run(en.where) }
    }
    component Tile: Rectangle {
        id: ti
        required property var modelData
        width: 46; height: 34; radius: 7
        color: tma.containsMouse ? root.accent : "transparent"
        Accessible.role: Accessible.MenuItem
        Accessible.name: modelData.label
        Accessible.onPressAction: root.run(modelData.where)
        readonly property color ink: tma.containsMouse ? "white" : root.label
        Rectangle {
            anchors.centerIn: parent
            width: 28; height: 20; radius: 4
            color: "transparent"; border.width: 1.5; border.color: ti.ink
            Rectangle {
                x: 3 + ti.modelData.x * 22; y: 3 + ti.modelData.y * 14
                width: ti.modelData.w * 22; height: ti.modelData.h * 14
                radius: 1.5; color: ti.ink
            }
        }
        MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; onClicked: root.run(ti.modelData.where) }
    }
    component Heading: Text {
        x: 9
        height: 22; verticalAlignment: Text.AlignBottom
        color: root.label; opacity: 0.55
        font.family: root.hub.bar.fontFamily; font.pixelSize: 11
    }
    component Line: Item {
        width: parent.width; height: 11
        Rectangle { x: 9; width: parent.width - 18; height: 1; anchors.verticalCenter: parent.verticalCenter; color: root.label; opacity: 0.16 }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            readonly property bool here: root.gx >= modelData.x && root.gx < modelData.x + modelData.width
                                         && root.gy >= modelData.y && root.gy < modelData.y + modelData.height
            readonly property bool shown: root.opened && here
            // tout l'écran, le temps du menu : un clic à côté le ferme, sur n'importe quel écran
            visible: root.opened || panel.opacity > 0.01
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region { width: root.opened ? win.width : 0; height: root.opened ? win.height : 0 }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "macwindowmenu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.opened = false }
            Rectangle {
                id: panel
                x: Math.max(6, Math.min(win.width - width - 6, root.gx - win.modelData.x))
                y: Math.max(6, Math.min(win.height - height - 6, root.gy - win.modelData.y + 2))
                width: 208; height: col.height + 12
                radius: 13
                color: root.dark ? Qt.rgba(0.13, 0.13, 0.14, 0.78) : Qt.rgba(0.96, 0.96, 0.97, 0.82)
                border.width: 1; border.color: root.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
                opacity: win.shown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: root.hub.bar.reduceMotion ? 0 : 130; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }   // un clic entre deux lignes ne ferme pas
                Column {
                    id: col
                    x: 6; y: 6; width: parent.width - 12
                    Entry { text: "Agrandir"; where: "fill" }
                    Entry { text: "Plein écran"; where: "full" }
                    Line {}
                    Heading { text: "Moitié de l’écran" }
                    Row {
                        x: 3; spacing: 2
                        Repeater {
                            model: [{ where: "left", label: "Moitié gauche", x: 0, y: 0, w: 0.5, h: 1 }, { where: "right", label: "Moitié droite", x: 0.5, y: 0, w: 0.5, h: 1 },
                                    { where: "top", label: "Moitié haute", x: 0, y: 0, w: 1, h: 0.5 }, { where: "bottom", label: "Moitié basse", x: 0, y: 0.5, w: 1, h: 0.5 }]
                            Tile {}
                        }
                    }
                    Heading { text: "Quart de l’écran" }
                    Row {
                        x: 3; spacing: 2
                        Repeater {
                            model: [{ where: "topleft", label: "Quart en haut à gauche", x: 0, y: 0, w: 0.5, h: 0.5 }, { where: "topright", label: "Quart en haut à droite", x: 0.5, y: 0, w: 0.5, h: 0.5 },
                                    { where: "bottomleft", label: "Quart en bas à gauche", x: 0, y: 0.5, w: 0.5, h: 0.5 }, { where: "bottomright", label: "Quart en bas à droite", x: 0.5, y: 0.5, w: 0.5, h: 0.5 }]
                            Tile {}
                        }
                    }
                    Line { visible: root.state !== "" }
                    Entry { visible: root.state !== ""; text: "Taille précédente"; where: "restore" }
                }
            }
        }
    }
}
