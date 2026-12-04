// 3×3 numpad-arranged workspace grid, ported from the pre-Quattro GlassPill
// Workspaces.qml into an omarchy-shell bar widget. The cells map 1:1 to
// Raymond's Corne v4.1 numpad layer (KC_1..KC_9, see memory
// hardware_corne.md). Layout matches a physical numpad: top row 7-8-9,
// middle 4-5-6, bottom 1-2-3.
//
// Cell colors (bar theme colors, live-updated by the host):
//   - focused          : accent at 0.85 alpha
//   - exists in model  : bar background at 0.45 alpha
//   - otherwise        : bar background at 0.18 alpha (empty placeholder)
//   - border (all)     : bar foreground at 0.25 alpha, 1 px
//
// "Exists in model" is the working proxy for "has windows" because
// Hyprland.workspaces only contains workspaces that Hyprland keeps alive
// (those with windows + any currently-active workspace on a monitor).
//
// Omarchy 4.5 gave every monitor a block of ten workspace ids of its own (the
// laptop panel 1-10, the next monitor 11-20; see
// default/hypr/monitor-workspaces.lua). A cell is therefore a slot, not an id:
// slot 5 is workspace 5 on the laptop panel and workspace 15 on the dock
// monitor. The block lookup below follows the stock omarchy.workspaces widget.
//
// Cells touch (spacing 0); the 1 px per-cell border supplies the visible
// grid lines between adjacent cells — no enclosing chrome, the 3×3
// arrangement is strong enough Gestalt to read as a group.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "raymond.workspaces-numpad"

  // Row-major numpad order.
  readonly property var numpadIds: [7, 8, 9, 4, 5, 6, 1, 2, 3]

  readonly property int slots: 10

  // The monitor this bar is on.
  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""

  // Connector -> block, from the state file Hyprland keeps.
  property var blocks: ({})

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  readonly property int activeId: root.monitor && root.monitor.activeWorkspace
    ? root.monitor.activeWorkspace.id : -1

  // Until Hyprland has written the file, the workspace the monitor shows is
  // in its own block.
  readonly property int block: {
    var block = root.blocks[root.monitorName]
    if (block !== undefined) return block
    return root.activeId > 0 ? Math.floor((root.activeId - 1) / root.slots) : 0
  }

  // The left section paints no pill (see Bar.qml), so the grid is the whole
  // mark: three touching rows nearly filling the bar thickness.
  readonly property int cellSize: Math.max(6, Math.floor((root.barSize - 2) / 3))

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }
    return null
  }

  function focusSlot(slot) {
    if (!root.bar) return
    root.bar.run("hyprctl dispatch " + Util.shellQuote("o.workspaces.focus(" + slot + ", \"" + root.monitorName + "\")"))
  }

  // A reload starts from whatever Quickshell last heard, which can predate a
  // renumbering.
  Component.onCompleted: {
    Hyprland.refreshMonitors()
    Hyprland.refreshWorkspaces()
  }

  // Quickshell credits every workspace switch to the focused monitor and does
  // not learn a changed workspace id by itself, so ask Hyprland (as the stock
  // widget does).
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      var switched = name === "workspacev2" && root.monitor !== null && root.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  implicitWidth: grid.width
  implicitHeight: root.barSize

  Grid {
    id: grid
    anchors.centerIn: parent
    columns: 3
    rowSpacing: 0
    columnSpacing: 0

    Repeater {
      model: root.numpadIds

      Rectangle {
        id: cell

        required property int modelData
        readonly property int workspaceId: root.block * root.slots + modelData
        readonly property var ws: root.workspaceById(workspaceId)
        readonly property bool focused: root.activeId === workspaceId
        readonly property bool exists: ws !== null

        width: root.cellSize
        height: root.cellSize
        radius: 0
        color: focused
          ? Qt.rgba(Color.accent.r, Color.accent.g, Color.accent.b, 0.85)
          : exists
            ? Qt.rgba(root.bar.background.r, root.bar.background.g, root.bar.background.b, 0.45)
            : Qt.rgba(root.bar.background.r, root.bar.background.g, root.bar.background.b, 0.18)
        border.color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.25)
        border.width: 1

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.focusSlot(cell.modelData)
        }
      }
    }
  }
}
