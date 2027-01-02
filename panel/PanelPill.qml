import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// A button: a tab, a machine, a sort order, an answer.
Rectangle {
  id: pill
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: pill.ctl }

  property string text: ""
  property bool selected: false
  // For a machine button: the machine it stands for, "" being this one.
  property var machineKey: null
  readonly property bool dropOk: machineKey !== null && ctl.dragProject !== null
    && (machineKey === ctl.archiveKey ? ctl.canArchive && !ctl.remote : ctl.canMove && Model.canMove(ctl.machine, machineKey))
  readonly property bool dropHot: dropOk && ctl.dropTarget === machineKey
  signal clicked()
  implicitWidth: pillText.implicitWidth + ctl.sp(20)
  implicitHeight: ctl.sp(26)
  radius: Style.cornerRadius
  opacity: enabled ? 1 : 0.45
  color: dropHot ? Qt.alpha(ctl.green, 0.35) : dropOk ? Qt.alpha(ctl.green, 0.12)
    : selected ? Qt.alpha(ctl.accent, 0.22) : pillMouse.containsMouse ? Style.hoverFill : "transparent"
  border.width: Math.max(1, ctl.sp(dropOk ? 2 : 1))
  border.color: dropOk ? Qt.alpha(ctl.green, dropHot ? 1 : 0.7)
    : selected ? Qt.alpha(ctl.accent, 0.8) : Qt.alpha(ctl.foreground, 0.18)
  PlainText {
    id: pillText
    anchors.centerIn: parent
    text: pill.text
    color: pill.selected ? ctl.accent : ctl.foreground
    font.pixelSize: ctl.fs(Style.font.bodySmall)
  }
  MouseArea {
    id: pillMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: pill.clicked()
  }
}
