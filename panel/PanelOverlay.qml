import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// A card over the dimmed panel: a question, a form, something to read.
// What is put in it fills the card; `contentHeight` is how tall that is.
Rectangle {
  id: overlay
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl

  default property alias content: card.data
  property color edge: ctl.accent
  property real maxWidth: ctl.sp(520)
  property real contentHeight: 0
  // A click beside the card.
  signal dismissed()
  z: 30
  anchors.fill: parent
  color: Qt.alpha(Commons.Color.popups.background, 0.88)
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.AllButtons
    onWheel: function(wheel) { wheel.accepted = true }
    onClicked: overlay.dismissed()
  }
  Rectangle {
    id: card
    anchors.centerIn: parent
    width: Math.min(parent.width - ctl.sp(24), overlay.maxWidth)
    height: Math.min(parent.height - ctl.sp(24), overlay.contentHeight + ctl.sp(36))
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    border.width: Math.max(1, ctl.sp(1))
    border.color: Qt.alpha(overlay.edge, 0.8)
    // Clicks on the card stay on it.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
  }
}
