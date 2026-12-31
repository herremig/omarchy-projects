import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// What the check program printed for one project, read in place.
ColumnLayout {
  id: checkCard
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  function scrollBy(delta) { checkScroll.scrollBy(delta) }
  readonly property real pageHeight: checkScroll.height
  component PlainText: PanelText { ctl: checkCard.ctl }
  component Pill: PanelPill { ctl: checkCard.ctl }

  spacing: ctl.sp(10)
  readonly property var p: ctl.checkProject || ({ path: "", check: "", findings: 0 })

  RowLayout {
    Layout.fillWidth: true
    spacing: ctl.sp(10)
    PlainText {
      text: ctl.checkGlyphs[checkCard.p.check] || ""
      color: ctl.checkColor(checkCard.p.check)
      font.pixelSize: ctl.fs(Style.font.title)
    }
    PlainText {
      text: checkCard.p.path
      font.pixelSize: ctl.fs(Style.font.subtitle)
      font.bold: true
      elide: Text.ElideMiddle
      Layout.fillWidth: true
    }
    PlainText {
      text: ctl.checkLabel(checkCard.p)
      color: ctl.checkColor(checkCard.p.check)
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
  }
  Flickable {
    id: checkScroll
    Layout.fillWidth: true
    Layout.fillHeight: true
    implicitHeight: checkBody.implicitHeight
    contentWidth: width
    contentHeight: checkBody.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    function scrollBy(delta) {
      contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + delta))
    }
    WheelScroll { flickable: checkScroll }
    PlainText {
      id: checkBody
      width: checkScroll.width
      wrapMode: Text.Wrap
      text: ctl.checkOutput !== "" ? ctl.checkOutput : checkReadProc.running ? "" : ctl.tr.t("check.none")
      color: ctl.checkOutput !== "" ? ctl.foreground : ctl.dim
    }
  }
  RowLayout {
    Layout.fillWidth: true
    spacing: ctl.sp(8)
    Pill { text: ctl.tr.t("check.close"); selected: true; onClicked: ctl.hideCheck() }
    Pill { text: ctl.tr.t("check.open"); onClicked: ctl.openCheck() }
    PlainText {
      Layout.fillWidth: true
      leftPadding: ctl.sp(8)
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.caption)
      elide: Text.ElideRight
      text: ctl.tr.t("check.keys")
    }
  }
}
