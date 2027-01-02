import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// One group: its name, count and size, then its projects, then the notes
// of those that moved to another machine.
Column {
  id: groupColumn
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: groupColumn.ctl }
  component IconCell: PanelIconCell { ctl: groupColumn.ctl }

  required property var modelData
  spacing: ctl.sp(1)

  Item {
    width: parent.width
    height: groupName.implicitHeight + ctl.sp(10)

    PlainText {
      id: groupName
      text: groupColumn.modelData.name
      color: ctl.accent
      font.pixelSize: ctl.fs(Style.font.subtitle)
      font.bold: true
      elide: Text.ElideRight
      anchors.left: parent.left
      anchors.leftMargin: ctl.sp(8)
      anchors.right: groupSummary.left
      anchors.rightMargin: ctl.sp(8)
    }
    PlainText {
      id: groupSummary
      readonly property int n: groupColumn.modelData.projects.length
      text: groupColumn.modelData.sizeKb > 0
        ? ctl.tr.tn("group.summary", n).arg(ctl.fmt(n)).arg(ctl.sizeLabel(groupColumn.modelData.sizeKb))
        : ctl.tr.tn("group.count", n).arg(ctl.fmt(n))
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.caption)
      anchors.right: parent.right
      anchors.rightMargin: ctl.sp(8)
      anchors.baseline: groupName.baseline
    }
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.bottomMargin: ctl.sp(3)
      height: Math.max(1, ctl.sp(1))
      color: Qt.alpha(ctl.accent, 0.3)
    }
  }

  PlainText {
    visible: groupColumn.modelData.projects.length === 0 && groupColumn.modelData.moved.length === 0
    text: ctl.tr.t("group.empty")
    color: ctl.dim
    leftPadding: ctl.sp(8)
    topPadding: ctl.sp(4)
  }

  Repeater {
    model: groupColumn.modelData.projects
    delegate: ProjectRow { ctl: groupColumn.ctl }
  }

  // Projects that were moved to another machine: where each is, and the way
  // to bring it back. There is nothing here to open.
  Repeater {
    model: groupColumn.modelData.moved
    delegate: Item {
      id: note
      required property var modelData
      readonly property bool down: !ctl.remote && ctl.awayInfo.hosts[modelData.on] === "down"
      readonly property bool gone: modelData.state === "gone"
      width: groupColumn.width
      height: ctl.sp(Style.spacing.popupRowHeight)

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: ctl.sp(8)
        anchors.rightMargin: ctl.sp(8)
        spacing: ctl.sp(7)
        PlainText {
          text: "\u{F0379}"
          color: ctl.dim
          font.pixelSize: ctl.fs(Style.font.body)
          horizontalAlignment: Text.AlignHCenter
          Layout.preferredWidth: ctl.sp(18)
        }
        PlainText {
          text: note.modelData.name
          color: ctl.dim
          elide: Text.ElideRight
          Layout.fillWidth: true
          Layout.leftMargin: ctl.sp(23)
        }
        PlainText {
          text: note.gone ? ctl.tr.t("away.gone").arg(note.modelData.on)
            : note.down ? ctl.tr.t("away.down").arg(note.modelData.on)
            : note.modelData.at > 0 ? ctl.tr.t("away.since").arg(note.modelData.on).arg(ctl.dayText(note.modelData.at))
            : ctl.tr.t("away.on").arg(note.modelData.on)
          color: note.gone ? ctl.orange : ctl.dim
          font.pixelSize: ctl.fs(Style.font.bodySmall)
        }
        IconCell {
          visible: ctl.canMove && !ctl.remote
          shown: Model.canBring(note.modelData, ctl.machineList, ctl.awayInfo)
          glyph: "\u{F054D}"
          tint: ctl.accent
          tip: ctl.tr.t("tip.bring").arg(note.modelData.on)
          onActivated: ctl.askMove(note.modelData.path, note.modelData.on, "")
        }
      }
    }
  }
}
