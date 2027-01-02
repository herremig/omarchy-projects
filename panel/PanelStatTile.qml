import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// A figure with its label; one with a `flag` narrows the list when clicked.
Rectangle {
  id: tile
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: tile.ctl }

  property string value: ""
  property string label: ""
  property color tint: ctl.foreground
  property string flag: ""
  readonly property bool selected: flag !== "" && ctl.flag === flag
  Layout.fillWidth: true
  Layout.preferredWidth: ctl.sp(120)
  implicitHeight: ctl.sp(50)
  radius: Style.cornerRadius
  color: Qt.alpha(tint, selected ? 0.24 : tileMouse.containsMouse && flag !== "" ? 0.16 : 0.09)
  border.width: Math.max(1, ctl.sp(1))
  border.color: Qt.alpha(tint, selected ? 0.9 : 0.28)
  Behavior on color { ColorAnimation { duration: Style.duration(140) } }

  Column {
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: ctl.sp(12)
    anchors.rightMargin: ctl.sp(12)
    spacing: ctl.sp(1)
    PlainText {
      text: tile.value
      color: tile.tint
      font.pixelSize: ctl.fs(Style.font.title) + ctl.sp(4)
      font.bold: true
      width: parent.width
      elide: Text.ElideRight
    }
    PlainText {
      text: tile.label
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.caption)
      width: parent.width
      elide: Text.ElideRight
    }
  }

  MouseArea {
    id: tileMouse
    anchors.fill: parent
    enabled: tile.flag !== ""
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: {
      ctl.flag = tile.selected || tile.flag === "all" ? "all" : tile.flag
      ctl.cursor = -1
    }
  }
}
