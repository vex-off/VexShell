import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland

Scope {
    id: root
    required property var hub
    property bool opened: false
    property bool expose: false
    property string appClass: ""
    property var clients: []
    property var workspaces: []
    property var monitors: []
    property var groups: []
    FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/macshell-spaces.state"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var byNumber = {};
            var lines = text().trim().split("\n");
            for (var i = 0; i < lines.length; i++) {
                var fields = lines[i].split("\t"), id = Number(fields[0]), number = Number(fields[2] || 1);
                if (fields.length < 2 || !/^[\w.-]+$/.test(fields[1]) || !(id > 0 && id < 100000) || !(number > 0 && number < 100000)) continue;
                if (!byNumber[number]) byNumber[number] = {number: number, spaces: {}};
                byNumber[number].spaces[fields[1]] = id;
            }
            root.groups = Object.values(byNumber).sort(function(a,b) { return a.number-b.number; });
        }
    }
    function desktopCards(output) {
        var cards = [];
        for (var i = 0; i < groups.length; i++) {
            var g = groups[i];
            if (g.spaces[output]) cards.push({id:g.spaces[output], name:"desktop", spaces:g.spaces, label:"Bureau " + (i+1), removable:i>0});
        }
        return cards;
    }
    // the desktop a window belongs to: also when it is hidden by "show desktop" or is a fullscreen app set aside (hypr/macshell-spaces.lua)
    function desktopOf(c) {
        var m = /^special:mac(?:desktop-|full-)(\d+)/.exec(c.workspace.name);
        return m ? Number(m[1]) : c.workspace.id;
    }
    function monitorWidth(m) { return (m.transform % 2 ? m.height : m.width) / m.scale; }
    function monitorHeight(m) { return (m.transform % 2 ? m.width : m.height) / m.scale; }
    readonly property var desktopBounds: {
        if (!monitors.length) return {x:0,y:0,width:1,height:1};
        var left=Infinity,top=Infinity,right=-Infinity,bottom=-Infinity;
        for (var i=0;i<monitors.length;i++) {
            var m=monitors[i]; left=Math.min(left,m.x); top=Math.min(top,m.y);
            right=Math.max(right,m.x+monitorWidth(m)); bottom=Math.max(bottom,m.y+monitorHeight(m));
        }
        return {x:left,y:top,width:right-left,height:bottom-top};
    }
    property string error: ""
    readonly property string font: hub.bar.fontFamily
    readonly property color glass: Qt.rgba(0.06, 0.06, 0.07, 0.62)
    readonly property color label: "#f5f5f7"
    property string pendingAction: ""
    function bare(address) { return String(address || "").replace(/^0x/, ""); }
    function iconFor(cls) {
        var entry = DesktopEntries.heuristicLookup(cls);
        return Quickshell.iconPath(entry ? entry.icon : cls, "application-x-executable");
    }
    function wallpaper(name) {
        var p = hub.wallpaperMap[name] || hub.bar.wallpaperPath || "";
        return p ? (p.indexOf("file:") === 0 ? p : "file://" + p) : "";
    }
    function command(lua, dismiss) {
        if (dismiss) opened = false;
        pendingAction = lua;
        actionTimer.restart();
    }
    Timer {
        id: actionTimer; interval: 70
        onTriggered: {
            Quickshell.execDetached(["hyprctl", "eval", root.pendingAction]);
            refreshDelay.restart();
        }
    }
    Timer { id: refreshDelay; interval: 180; onTriggered: root.refresh(); }
    function activate(address) {
        if (!/^(0x)?[0-9a-fA-F]+$/.test(address)) return;
        command("macspaces.activate(" + JSON.stringify("0x" + bare(address)) + ")", true);
    }
    function activateToplevel(tl) {
        var t = Hyprland.toplevels.values.find(function(t) { return t.wayland === tl; });
        if (t) activate(String(t.address));
        else if (tl) tl.activate();
    }
    function moveWindow(address, id) {
        if (!/^(0x)?[0-9a-fA-F]+$/.test(address) || !(id > 0)) return;
        command("macspaces.move(" + JSON.stringify("0x" + bare(address)) + "," + Number(id) + ")", false);
    }
    function focusWorkspace(id) {
        command("macspaces.focus(" + Number(id) + ")", true);
    }
    function refresh() { if (!query.running) query.running = true; }
    Component.onCompleted: refresh()
    function showOverview(appOnly) {
        expose = appOnly;
        appClass = Hyprland.activeToplevel && Hyprland.activeToplevel.lastIpcObject ? Hyprland.activeToplevel.lastIpcObject.class || "" : "";
        error = "";
        refresh();
        opened = true;
    }
    function toggle(appOnly) { if (opened && expose === appOnly) opened = false; else showOverview(appOnly); }
    Process {
        id: query
        command: ["sh", "-c", "printf '{\"clients\":%s,\"workspaces\":%s,\"monitors\":%s}' \"$(hyprctl clients -j)\" \"$(hyprctl workspaces -j)\" \"$(hyprctl monitors -j)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text);
                    root.clients = data.clients.filter(function(c) { return c.mapped && !c.hidden && c.class && c.workspace; });
                    root.workspaces = data.workspaces.filter(function(w) { return w.id > 0; });
                    root.monitors = data.monitors;
                    root.error = "";
                } catch (e) { root.error = "Impossible de lire les bureaux. Échap pour fermer."; }
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (/^(openwindow|closewindow|activewindow|workspace|movewindow|createworkspace|destroyworkspace|focusedmon|fullscreen|monitor)/.test(event.name)) refreshDelay.restart();
        }
    }
    IpcHandler {
        target: "spaces"
        function open(): void { root.showOverview(false); }
        function close(): void { root.opened = false; }
        function toggleMission(): void { root.toggle(false); }
        function toggleExpose(): void { root.toggle(true); }
        function state(): string { return JSON.stringify({open: root.opened, expose: root.expose, app: root.appClass, desktops: root.workspaces, groups: root.groups, clients: root.clients, error: root.error}); }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: mission
            required property var modelData
            screen: modelData
            visible: root.opened
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "macspaces"
            WlrLayershell.keyboardFocus: Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === modelData.name ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            readonly property var monitor: root.monitors.find(function(m) { return m.name === modelData.name; }) || null
            readonly property var desktops: root.desktopCards(modelData.name)
            readonly property var windows: monitor ? root.clients.filter(function(c) {
                return c.monitor === monitor.id && (root.expose ? c.class === root.appClass : root.desktopOf(c) === monitor.activeWorkspace.id);
            }) : []
            property int selected: 0
            onWindowsChanged: selected = Math.min(selected, Math.max(0, windows.length - 1))
            onVisibleChanged: if (visible) selected = 0
            Item {
                anchors.fill: parent
                focus: true
                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) root.opened = false;
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        if (mission.windows[mission.selected]) root.activate(mission.windows[mission.selected].address);
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) mission.selected = (mission.selected + 1) % Math.max(1, mission.windows.length);
                    else if (event.key === Qt.Key_Left) mission.selected = (mission.selected - 1 + mission.windows.length) % Math.max(1, mission.windows.length);
                    else if (event.key === Qt.Key_Up) mission.selected = Math.max(0, mission.selected - stage.grid.cols);
                    else if (event.key === Qt.Key_Down) mission.selected = Math.min(mission.windows.length - 1, mission.selected + stage.grid.cols);
                    else return;
                    event.accepted = true;
                }
                Image { anchors.fill: parent; source: root.wallpaper(mission.modelData.name); fillMode: Image.PreserveAspectCrop; opacity: 1 }
                Rectangle { anchors.fill: parent; color: "#66000000" }
                MouseArea { anchors.fill: parent; onClicked: root.opened = false }
                Rectangle { width: parent.width; height: 184; color: root.glass }
                Flickable {
                    id: stripScroll
                    x: 40; y: 18; width: parent.width - 80; height: 158
                    contentWidth: Math.max(width, strip.width); contentHeight: height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Row {
                        id: strip
                        x: Math.max(0, (stripScroll.width - width) / 2)
                        spacing: 22
                        Repeater {
                            model: mission.desktops
                            Item {
                                id: desk
                                required property var modelData
                                required property int index
                                readonly property bool current: root.monitors.length > 0 && root.monitors.every(function(m) { return desk.modelData.spaces[m.name] === m.activeWorkspace.id; })
                                readonly property var members: root.clients.filter(function(c) { return Object.values(desk.modelData.spaces).indexOf(root.desktopOf(c)) >= 0; })
                                width: 184; height: 145
                                Rectangle {
                                    id: deskFrame
                                    width: 184; height: 104; radius: 9
                                    color: "#333336"
                                    border.width: desk.current || drop.containsDrag ? 2 : 1
                                    border.color: drop.containsDrag ? "#ffffff" : desk.current ? "#eeeeee" : "#66ffffff"
                                    readonly property real previewScale: Math.min(176/root.desktopBounds.width,96/root.desktopBounds.height)
                                    Repeater {
                                        model: root.monitors
                                        Rectangle {
                                            id: miniMonitor
                                            required property var modelData
                                            readonly property int workspaceId: desk.modelData.spaces[modelData.name] || 0
                                            visible: workspaceId > 0
                                            x: 4+(176-root.desktopBounds.width*deskFrame.previewScale)/2+(modelData.x-root.desktopBounds.x)*deskFrame.previewScale
                                            y: 4+(96-root.desktopBounds.height*deskFrame.previewScale)/2+(modelData.y-root.desktopBounds.y)*deskFrame.previewScale
                                            width: root.monitorWidth(modelData)*deskFrame.previewScale
                                            height: root.monitorHeight(modelData)*deskFrame.previewScale
                                            clip: true; color: "#151518"
                                            border.width: 1; border.color: "#99ffffff"
                                            Image { anchors.fill: parent; anchors.margins: 1; source: root.wallpaper(miniMonitor.modelData.name); fillMode: Image.PreserveAspectCrop }
                                            Repeater {
                                                model: desk.members.filter(function(c) { return root.desktopOf(c) === miniMonitor.workspaceId; })
                                                Rectangle {
                                                    required property var modelData
                                                    x: Math.max(1,(modelData.at[0]-miniMonitor.modelData.x)*deskFrame.previewScale)
                                                    y: Math.max(1,(modelData.at[1]-miniMonitor.modelData.y)*deskFrame.previewScale)
                                                    width: Math.max(4,modelData.size[0]*deskFrame.previewScale)
                                                    height: Math.max(4,modelData.size[1]*deskFrame.previewScale)
                                                    color: "#df303034"; radius: 2; border.color: "#55ffffff"
                                                    IconImage { anchors.centerIn: parent; implicitSize: Math.min(18,parent.width,parent.height); source: root.iconFor(parent.modelData.class) }
                                                }
                                            }
                                        }
                                    }
                                    MouseArea { id: deskMouse; anchors.fill: parent; hoverEnabled: true; onClicked: root.focusWorkspace(desk.modelData.id) }
                                    DropArea {
                                        id: drop
                                        anchors.fill: parent
                                        keys: ["macspaces-window"]
                                        onDropped: function(event) {
                                            root.moveWindow(event.source.address, desk.modelData.id);
                                            event.acceptProposedAction();
                                        }
                                    }
                                    Rectangle {
                                        visible: desk.modelData.removable && (deskMouse.containsMouse || removeMouse.containsMouse)
                                        x: -8; y: -8; width: 24; height: 24; radius: 12; color: "#e03d3d40"
                                        Text { anchors.centerIn: parent; text: "×"; color: "white"; font.pixelSize: 20 }
                                        MouseArea {
                                            anchors.fill: parent
                                            id: removeMouse; hoverEnabled: true
                                            onClicked: root.command("macspaces.remove(" + desk.modelData.id + ")", false)
                                        }
                                    }
                                }
                                Text {
                                    y: 114; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                    text: desk.modelData.label
                                    color: root.label; font.family: root.font; font.pixelSize: 13; font.weight: desk.current ? Font.DemiBold : Font.Normal
                                }
                            }
                        }
                        Item {
                            width: 60; height: 104
                            Rectangle {
                                anchors.centerIn: parent; width: 46; height: 46; radius: 12
                                color: addMouse.containsMouse ? "#33ffffff" : "transparent"
                                Text { anchors.centerIn: parent; text: "+"; color: root.label; font.pixelSize: 38; font.weight: Font.Light }
                                MouseArea {
                                    id: addMouse; anchors.fill: parent; hoverEnabled: true
                                    onClicked: root.command("macspaces.add(" + JSON.stringify(mission.modelData.name) + ")", false)
                                }
                                DropArea {
                                    anchors.fill: parent; keys: ["macspaces-window"]
                                    onDropped: function(event) {
                                        var address = String(event.source.address);
                                        if (!/^(0x)?[0-9a-fA-F]+$/.test(address)) return;
                                        root.command("local id = macspaces.add(" + JSON.stringify(mission.modelData.name) + "); if id then macspaces.move(" + JSON.stringify(address) + ", id) end", false);
                                        event.acceptProposedAction();
                                    }
                                }
                            }
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 202
                    text: root.error || (root.expose ? "Fenêtres de l’application" : "Mission Control · Bureaux sur tous les écrans")
                    font.family: root.font; font.pixelSize: 16; font.weight: Font.DemiBold; color: root.label
                }
                Item {
                    id: stage
                    x: 56; y: 242; width: parent.width - 112; height: parent.height - 310
                    readonly property int count: mission.windows.length
                    readonly property var grid: {
                        var best = {cols:1,rows:1}, score = -1;
                        for (var c=1;c<=Math.max(1,count);c++) {
                            var r=Math.ceil(Math.max(1,count)/c), s=Math.min(width/c/16,height/r/10);
                            if (s>score) { score=s; best={cols:c,rows:r}; }
                        }
                        return best;
                    }
                    readonly property real cellW: width / grid.cols
                    readonly property real cellH: height / grid.rows
                    Text { anchors.centerIn: parent; visible: stage.count === 0; text: "Aucune fenêtre sur ce bureau"; color: "#bbffffff"; font.family: root.font; font.pixelSize: 16 }
                    Repeater {
                        model: mission.windows
                        Item {
                            id: tile
                            required property var modelData
                            required property int index
                            readonly property real ratio: modelData.size[0] / Math.max(1,modelData.size[1])
                            readonly property real thumbW: Math.min(stage.cellW*0.86,(stage.cellH*0.86-28)*ratio)
                            readonly property real thumbH: thumbW/ratio
                            readonly property var toplevel: Hyprland.toplevels.values.find(function(t) { return root.bare(t.address) === root.bare(tile.modelData.address); }) || null
                            x: (index%stage.grid.cols)*stage.cellW+(stage.cellW-thumbW)/2
                            y: Math.floor(index/stage.grid.cols)*stage.cellH+(stage.cellH-thumbH-28)/2
                            width: thumbW; height: thumbH+28; z: tileMouse.drag.active ? 100 : 1
                            Item {
                                id: dragCard
                                width: tile.width; height: tile.height
                                property string address: tile.modelData.address
                                property point grabPoint: Qt.point(width/2,12)
                                Drag.active: tileMouse.drag.active
                                Drag.source: dragCard
                                Drag.keys: ["macspaces-window"]
                                Drag.hotSpot.x: grabPoint.x
                                Drag.hotSpot.y: grabPoint.y
                                ClippingRectangle {
                                    id: thumb
                                    width: tile.thumbW; height: tile.thumbH; radius: 12
                                    color: root.glass; contentUnderBorder: true
                                    border.color: tileMouse.containsMouse || mission.selected === tile.index ? "#eeeeee" : "#55ffffff"
                                    border.width: tileMouse.containsMouse || mission.selected === tile.index ? 2 : 1
                                    SafeCapture {
                                        id: shot; anchors.fill: parent
                                        want: root.opened && tile.toplevel && !root.hub.captureQuiet && !root.hub.storm ? tile.toplevel.wayland : null
                                        wantLive: false
                                    }
                                    IconImage { anchors.centerIn: parent; visible: !shot.hasContent; implicitSize: Math.min(parent.width,parent.height)*0.25; source: root.iconFor(tile.modelData.class) }
                                }
                                Text {
                                    y: thumb.height+8; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                    text: tile.modelData.title || tile.modelData.class; color: root.label; font.family: root.font; font.pixelSize: 13
                                }
                            }
                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent; hoverEnabled: true; drag.target: dragCard
                                onEntered: mission.selected = tile.index
                                onPressed: function(mouse) { dragCard.grabPoint = Qt.point(mouse.x,mouse.y); }
                                onClicked: root.activate(tile.modelData.address)
                                onReleased: { dragCard.Drag.drop(); dragCard.x=0; dragCard.y=0; }
                                onCanceled: { dragCard.x=0; dragCard.y=0; }
                            }
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 22
                    text: "Chaque bureau couvre tous les écrans   ·   Glisse une fenêtre vers un bureau   ·   Échap pour revenir"
                    color: "#bbffffff"; font.family: root.font; font.pixelSize: 12
                }
            }
        }
    }
    MacWindowMenu { id: windowMenu; hub: root.hub }
    MacFullscreenControls {
        hub: root.hub
        menu: windowMenu
        clients: root.clients
        monitors: root.monitors
        overviewOpen: root.opened
    }

}
