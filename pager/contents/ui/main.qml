/*
    Per-screen pager - AI-generated (Claude by Anthropic).

    Companion of the KWin script "per-screen-desktops": that script names desktops
    "<screen>-<number>". This widget shows only the desktops of the screen it sits on,
    labelled with their number, and highlights the one the screen is showing.

    SPDX-License-Identifier: GPL-3.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.ksvg as KSvg
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property string screenName: root.Screen.name
    // Number of this screen in the script's scheme, 0 while it is unknown
    property int block: 0
    // The desktops to show: [{ desktopId, label, slot, current }]
    property var entries: []

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    function rebuild() {
        const pattern = /^(\d+)-(\d+)$/;
        const ids = desktopInfo.desktopIds;
        const names = desktopInfo.desktopNames;
        const current = desktopInfo.currentDesktopByScreenName(root.screenName);

        let block = 0;
        for (let i = 0; i < ids.length; i++) {
            if (ids[i] === current) {
                const match = pattern.exec(names[i]);
                if (match) {
                    block = parseInt(match[1], 10);
                }
            }
        }

        const list = [];
        for (let i = 0; i < ids.length; i++) {
            const match = pattern.exec(names[i]);
            if (block > 0) {
                if (match && parseInt(match[1], 10) === block) {
                    list.push({ desktopId: ids[i], label: match[2], slot: parseInt(match[2], 10), current: ids[i] === current });
                }
            } else {
                // the screen shows a desktop outside the scheme: list everything by name
                list.push({ desktopId: ids[i], label: names[i], slot: 0, current: ids[i] === current });
            }
        }
        if (block > 0) {
            list.sort((a, b) => a.slot - b.slot);
        }
        root.block = block;
        root.entries = list;
    }

    // Let the KWin script do the switch, so a click behaves exactly like the shortcut.
    function switchTo(slot: int) {
        if (root.block < 1 || slot < 1) {
            return;
        }
        DBus.SessionBus.asyncCall({
            "service": "org.kde.kglobalaccel",
            "path": "/component/kwin",
            "iface": "org.kde.kglobalaccel.Component",
            "member": "invokeShortcut",
            "arguments": [new DBus.string("Per-screen desktops: switch screen " + root.block + " to desktop " + slot)],
            "signature": "(s)"
        });
    }

    function step(delta: int) {
        let index = -1;
        for (let i = 0; i < root.entries.length; i++) {
            if (root.entries[i].current) {
                index = i;
            }
        }
        const next = index + delta;
        if (index >= 0 && next >= 0 && next < root.entries.length) {
            root.switchTo(root.entries[next].slot);
        }
    }

    onScreenNameChanged: root.rebuild()
    Component.onCompleted: root.rebuild()

    TaskManager.VirtualDesktopInfo {
        id: desktopInfo
        onDesktopIdsChanged: root.rebuild()
        onDesktopNamesChanged: root.rebuild()
        onCurrentDesktopChanged: root.rebuild()
        onCurrentDesktopForScreenChanged: root.rebuild()
    }

    fullRepresentation: Item {
        id: pager

        readonly property int cell: Math.round((root.vertical ? width : height) * (root.vertical ? 0.7 : 1.3))
        readonly property int count: Math.max(1, root.entries.length)

        Layout.minimumWidth: root.vertical ? 1 : cell * count
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: root.vertical ? Infinity : cell * count
        Layout.minimumHeight: root.vertical ? cell * count : 1
        Layout.preferredHeight: Layout.minimumHeight
        Layout.maximumHeight: root.vertical ? cell * count : Infinity

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: wheel => root.step(wheel.angleDelta.y < 0 ? 1 : -1)
        }

        Grid {
            anchors.fill: parent
            // more than enough cells in the direction of the panel, a single one across
            rows: root.vertical ? 100 : 1
            columns: root.vertical ? 1 : 100

            Repeater {
                model: root.entries

                Item {
                    id: desktop

                    required property var modelData

                    width: root.vertical ? pager.width : pager.cell
                    height: root.vertical ? pager.cell : pager.height

                    KSvg.FrameSvgItem {
                        anchors.fill: parent
                        imagePath: "widgets/pager"
                        prefix: desktop.modelData.current ? "active" : (mouse.containsMouse ? "hover" : "normal")
                    }

                    PlasmaComponents3.Label {
                        anchors.centerIn: parent
                        text: desktop.modelData.label
                        textFormat: Text.PlainText
                        font.pixelSize: Math.min(Math.round(parent.height * 0.5), Kirigami.Theme.defaultFont.pixelSize)
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.switchTo(desktop.modelData.slot)
                    }
                }
            }
        }
    }
}
