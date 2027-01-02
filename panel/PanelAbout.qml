import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// The last line: which version this is, how to install it, and its home.
Item {
  id: about
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component Link: PanelText {
    id: link
    signal clicked()
    ctl: about.ctl
    color: linkMouse.containsMouse ? ctl.accent : ctl.soft
    font.pixelSize: ctl.fs(Style.font.caption)
    MouseArea {
      id: linkMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: link.clicked()
    }
  }
  property bool copied: false
  height: ctl.sp(20)

  Rectangle {
    anchors.top: parent.top
    width: parent.width
    height: Math.max(1, ctl.sp(1))
    color: Qt.alpha(ctl.foreground, 0.12)
  }
  PanelText {
    id: versionText
    ctl: about.ctl
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    text: ctl.tr.t("about.version").arg(ctl.version)
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.caption)
  }
  Link {
    anchors.left: versionText.right
    anchors.leftMargin: ctl.sp(16)
    anchors.right: home.left
    anchors.rightMargin: ctl.sp(16)
    anchors.bottom: parent.bottom
    elide: Text.ElideRight
    text: about.copied ? ctl.tr.t("about.copied") : "\u{F018F} " + ctl.installCommand
    onClicked: { ctl.copyInstall(); about.copied = true; copiedReset.restart() }
  }
  Link {
    id: home
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    text: "\u{F02A4} " + ctl.homePage.replace("https://", "")
    onClicked: ctl.openHome()
  }
  Timer { id: copiedReset; interval: 2000; onTriggered: about.copied = false }
}
