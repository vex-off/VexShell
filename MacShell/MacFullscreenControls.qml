import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root
    required property var hub
    required property var clients
    required property var monitors
    required property var menu        // MacWindowMenu, ouvert par un clic droit sur la barre
    property bool overviewOpen: false
    function action(address, role) {
        if (!/^(0x)?[0-9a-fA-F]+$/.test(address)) return;
        var selector = JSON.stringify("address:" + address);
        var body = role === "minimize" ? "macspaces.minimize(w.address)"
                 : role === "close" ? "hl.dispatch(hl.dsp.window.close({window=w}))"
                 : "hl.dispatch(hl.dsp.window.fullscreen({window=w,mode='fullscreen',action='unset'}))";
        var run = function() { Quickshell.execDetached(["hyprctl", "eval", "local w=hl.get_window(" + selector + "); if w then " + body + " end"]); };
        if (role === "close") root.hub.closeQuietly(run); else run();
    }
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData
            readonly property var monitor: root.monitors.find(function(m) { return m.name === modelData.name; }) || null
            readonly property var client: monitor ? root.clients.find(function(c) {
                return c.monitor === monitor.id && c.workspace.id === monitor.activeWorkspace.id && c.fullscreen === 2;
            }) || null : null
            readonly property string address: client ? client.address : ""
            property bool revealed: false
            onAddressChanged: revealed = false
            visible: client !== null && !root.overviewOpen
            onVisibleChanged: if (!visible) revealed = false
            anchors { top: true; left: true; right: true }
            implicitHeight: 32
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region { x: 0; y: 0; width: bar.width; height: bar.revealed ? 32 : 2 }
            WlrLayershell.namespace: "macfullscreencontrols"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            Timer { id: hideTimer; interval: 180; onTriggered: if (!hover.hovered) bar.revealed = false }
            Item {
                anchors.fill: parent
                clip: true
                Rectangle {
                    anchors.fill: parent
                    opacity: bar.revealed ? 1 : 0
                    color: "#1c1c1e"
                    Behavior on opacity { NumberAnimation { duration: root.hub.bar.reduceMotion ? 0 : 120 } }
                    HoverHandler {
                        id: hover
                        onHoveredChanged: {
                            if (hovered) { hideTimer.stop(); bar.revealed = true; }
                            else hideTimer.restart();
                        }
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: point => { if (bar.client) root.menu.show(bar.address, bar.modelData.x + point.position.x, bar.modelData.y + point.position.y, "full"); }
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 210
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: bar.client ? bar.client.title : ""
                        color: "#ccf5f5f7"
                        font.family: root.hub.bar.fontFamily
                        font.pixelSize: 11
                    }
                    Row {
                        x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                        Repeater {
                            model: [{role:"close", color:"#ff5f57", glyph:"×", label:"Fermer"},
                                    {role:"minimize", color:"#febc2e", glyph:"−", label:"Réduire"},
                                    {role:"restore", color:"#28c840", glyph:"↙", label:"Quitter le plein écran"}]
                            Rectangle {
                                id: button
                                required property var modelData
                                width: 13; height: 13; radius: 6.5
                                color: modelData.color
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.label
                                Accessible.onPressAction: if (bar.client) root.action(bar.address, modelData.role)
                                Text {
                                    anchors.centerIn: parent
                                    visible: hit.containsMouse
                                    text: button.modelData.glyph
                                    color: "#bb000000"; font.pixelSize: 11; font.bold: true
                                }
                                MouseArea {
                                    id: hit
                                    anchors.fill: parent; anchors.margins: -3
                                    hoverEnabled: true
                                    onClicked: if (bar.client) root.action(bar.address, button.modelData.role)
                                }
                            }
                        }
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#22ffffff" }
                }
            }
        }
    }
}
