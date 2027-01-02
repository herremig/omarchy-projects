import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// An icon in a column of its own that opens something the project has:
// its README, its page, its check. The column stays, empty, on a row
// whose project has none.
Item {
  id: cell
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: cell.ctl }

  property bool shown: false
  property string glyph: ""
  property color tint: ctl.dim
  // What a click does, said at the bottom of the panel.
  property string tip: ""
  signal entered()
  signal activated()
  Layout.preferredWidth: ctl.sp(22)
  Layout.fillHeight: true
  PlainText {
    anchors.centerIn: parent
    visible: cell.shown
    text: cell.glyph
    color: cellMouse.containsMouse ? ctl.accent : cell.tint
    font.pixelSize: ctl.fs(Style.font.title)
  }
  Rectangle {
    anchors.centerIn: parent
    width: parent.width
    height: width
    radius: Style.cornerRadius
    color: cellMouse.containsMouse ? Qt.alpha(ctl.accent, 0.18) : "transparent"
    z: -1
  }
  MouseArea {
    id: cellMouse
    anchors.fill: parent
    enabled: cell.shown
    visible: enabled
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onContainsMouseChanged: {
      if (containsMouse) { cell.entered(); ctl.tip = cell.tip }
      else if (ctl.tip === cell.tip) ctl.tip = ""
    }
    onClicked: cell.activated()
  }
}
