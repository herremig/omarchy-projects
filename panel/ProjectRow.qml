import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// One project: its kind, git state, name, the icons that open what it
// has, its changes, age and size. Clicking opens one that is on this machine;
// one on another machine can only be brought here.
Rectangle {
  id: row
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: row.ctl }
  component IconCell: PanelIconCell { ctl: row.ctl }

  required property var modelData
  readonly property var project: modelData
  readonly property bool isCursor: ctl.cursor === project.flat
  readonly property color tint: ctl.heatColor(Model.heat(ctl.now, project.activity))
  readonly property bool opens: !ctl.remote
  readonly property bool movable: (ctl.canMove || (ctl.canArchive && !ctl.remote)) && Model.movable(project.path)

  width: parent ? parent.width : 0
  height: ctl.sp(Style.spacing.popupRowHeight)
  radius: Style.cornerRadius
  color: isCursor ? Qt.alpha(ctl.accent, 0.2) : rowMouse.containsMouse && opens ? Style.hoverFill : "transparent"
  onIsCursorChanged: if (isCursor) ctl.reveal(row)

  RowLayout {
    // Above the row's own mouse area, so the README and page icons get their clicks;
    // the texts take none and let the row have the rest.
    z: 1
    anchors.fill: parent
    anchors.leftMargin: ctl.sp(8)
    anchors.rightMargin: ctl.sp(8)
    spacing: ctl.sp(7)

    PlainText {
      text: ctl.kindGlyphs[row.project.kind] || ctl.kindGlyphs.folder
      color: row.tint
      font.pixelSize: ctl.fs(Style.font.title)
      horizontalAlignment: Text.AlignHCenter
      Layout.preferredWidth: ctl.sp(18)
    }
    // Git with a remote, git on this machine only, or no git.
    PlainText {
      text: ctl.gitGlyphs[row.project.gitState] || ctl.gitGlyphs.none
      color: ctl.gitColor(row.project.gitState)
      font.pixelSize: ctl.fs(Style.font.body)
      horizontalAlignment: Text.AlignHCenter
      Layout.preferredWidth: ctl.sp(16)
    }
    // The name, and a pin beside it when the project is pinned. The
    // narrowest it gets leaves room for every detail column at once.
    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumWidth: ctl.sp(110)
      PlainText {
        id: nameText
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, parent.width - (pinMark.visible ? pinMark.width + ctl.sp(6) : 0))
        text: row.project.name
        elide: Text.ElideRight
      }
      PlainText {
        id: pinMark
        visible: row.project.pinned === true
        anchors.left: nameText.right
        anchors.leftMargin: ctl.sp(6)
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F0403}"
        color: ctl.accent
        font.pixelSize: ctl.fs(Style.font.bodySmall)
      }
    }
    // Every detail below keeps a fixed column, shown or empty, as long as
    // some project in view has it: the rows line up down the panel.

    // Opens the project's README.md in the default markdown program.
    IconCell {
      visible: !ctl.remote && ctl.shown.cols.readme
      shown: row.project.readme !== ""
      glyph: "\u{F0F5B}"
      tint: ctl.soft
      tip: ctl.tr.t("tip.readme")
      onEntered: ctl.pointed = row.project
      onActivated: ctl.launch(row.project, "readme")
    }
    // Opens the project's index.html in the default browser.
    IconCell {
      visible: !ctl.remote && ctl.shown.cols.page
      shown: row.project.page !== ""
      glyph: "\u{F059F}"
      tint: ctl.soft
      tip: ctl.tr.t("tip.page")
      onEntered: ctl.pointed = row.project
      onActivated: ctl.launch(row.project, "page")
    }
    // What the check program made of the project; opens what it printed.
    IconCell {
      visible: !ctl.remote && ctl.shown.cols.check
      shown: row.project.check !== ""
      glyph: ctl.checkGlyphs[row.project.check] || ""
      tint: ctl.checkColor(row.project.check)
      tip: ctl.tr.t("tip.check")
      onEntered: ctl.pointed = row.project
      onActivated: ctl.launch(row.project, "check")
    }
    // It has jobs, plugins, commands or launchers installed on this machine.
    IconCell {
      visible: !ctl.remote && ctl.shown.cols.parts
      shown: row.project.parts.length > 0
      glyph: "\u{F0493}"
      tint: ctl.partsColor(Model.partsState(row.project.parts))
      tip: ctl.tr.t("tip.parts").arg(row.project.parts.map(ctl.partLabel).join(", "))
      onEntered: ctl.pointed = row.project
      onActivated: ctl.showParts(row.project.path, row.project.parts)
    }
    PlainText {
      visible: ctl.shown.cols.dirty
      text: row.project.dirty > 0 ? "\u{F09DE}" + ctl.fmt(row.project.dirty) : row.project.dirty < 0 ? "\u{F09DE}?" : ""
      color: ctl.yellow
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      horizontalAlignment: Text.AlignRight
      Layout.preferredWidth: ctl.sp(36)
    }
    PlainText {
      visible: ctl.shown.cols.ahead
      text: row.project.toPush > 0 ? "\u{F005D}" + ctl.fmt(row.project.toPush) : ""
      color: ctl.blue
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      horizontalAlignment: Text.AlignRight
      Layout.preferredWidth: ctl.sp(26)
    }
    PlainText {
      visible: ctl.shown.cols.behind
      text: row.project.behind > 0 ? "\u{F0045}" + ctl.fmt(row.project.behind) : ""
      color: ctl.magenta
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      horizontalAlignment: Text.AlignRight
      Layout.preferredWidth: ctl.sp(26)
    }
    PlainText {
      text: ctl.ageText(row.project.activity)
      color: row.tint
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      horizontalAlignment: Text.AlignRight
      Layout.preferredWidth: ctl.sp(32)
    }
    PlainText {
      text: ctl.sizeLabel(row.project.sizeKb)
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      horizontalAlignment: Text.AlignRight
      Layout.preferredWidth: ctl.sp(52)
    }
    // To another machine, or from the one shown to this one.
    IconCell {
      visible: ctl.canMove
      shown: Model.movable(row.project.path)
      glyph: ctl.remote ? "\u{F054D}" : "\u{F0252}"
      tint: ctl.remote ? ctl.accent : ctl.soft
      tip: ctl.remote ? ctl.tr.t("tip.bring").arg(ctl.machine) : ctl.tr.t("tip.move")
      onEntered: ctl.pointed = row.project
      onActivated: ctl.askMove(row.project.path, ctl.machine, ctl.remote ? "" : null)
    }
  }

  MouseArea {
    id: rowMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: row.opens ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    // Dragging a row onto a machine button moves the project there.
    property real pressX: 0
    property real pressY: 0
    property bool dragged: false
    preventStealing: row.movable
    onPressed: function(mouse) { pressX = mouse.x; pressY = mouse.y; dragged = false }
    onPositionChanged: function(mouse) {
      if (!pressed || !row.movable || !(mouse.buttons & Qt.LeftButton) || !ctl.body) return
      if (!dragged && Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) < ctl.sp(12)) return
      dragged = true
      ctl.dragMove(row.project, rowMouse.mapToItem(ctl.body, mouse.x, mouse.y))
    }
    onReleased: if (dragged) ctl.dragEnd()
    onCanceled: { dragged = false; ctl.dragProject = null; ctl.dropTarget = null }
    onContainsMouseChanged: {
      if (containsMouse) ctl.pointed = row.project
      else if (ctl.pointed === row.project) ctl.pointed = null
    }
    onClicked: function(mouse) {
      if (dragged) { dragged = false; return }
      ctl.launch(row.project, mouse.button === Qt.RightButton ? "files"
        : mouse.button === Qt.MiddleButton ? "editor" : "terminal")
    }
  }
}
