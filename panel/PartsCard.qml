import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// What a project has installed on this machine, or the parts left behind by
// projects that are not here.
Column {
  id: card
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: card.ctl }

  spacing: ctl.sp(10)
  readonly property var shown: ctl.partsShown || ({ path: "", items: [] })

  PlainText {
    width: parent.width
    elide: Text.ElideMiddle
    font.pixelSize: ctl.fs(Style.font.subtitle)
    font.bold: true
    text: card.shown.path !== "" ? ctl.tr.t("parts.title").arg(card.shown.path) : ctl.tr.t("left.title")
  }
  PlainText {
    visible: card.shown.path === ""
    width: parent.width
    wrapMode: Text.Wrap
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.bodySmall)
    text: ctl.tr.t("left.body")
  }
  Repeater {
    model: card.shown.items.slice(0, 16)
    delegate: RowLayout {
      id: line
      required property var modelData
      width: card.width
      spacing: ctl.sp(10)
      PlainText {
        text: ctl.tr.t("part." + line.modelData.type)
        color: ctl.dim
        font.pixelSize: ctl.fs(Style.font.bodySmall)
        Layout.preferredWidth: ctl.sp(90)
      }
      PlainText {
        text: line.modelData.name
        elide: Text.ElideMiddle
        Layout.fillWidth: true
      }
      PlainText {
        visible: !!line.modelData.path
        text: line.modelData.path || ""
        color: ctl.dim
        elide: Text.ElideMiddle
        font.pixelSize: ctl.fs(Style.font.bodySmall)
        Layout.maximumWidth: card.width * 0.4
      }
      PlainText {
        visible: line.modelData.state !== ""
        text: line.modelData.state !== "" ? ctl.tr.t("part.state." + line.modelData.state) : ""
        color: ctl.partsColor(line.modelData.state)
        font.pixelSize: ctl.fs(Style.font.bodySmall)
      }
    }
  }
  PlainText {
    text: ctl.tr.t("help.keys")
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.caption)
  }
}
