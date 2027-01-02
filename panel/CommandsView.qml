import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// The Commands tab: the user's own notes on the commands they have, read
// from a markdown file and drawn as plain text.
Flickable {
  id: docScroll
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  // How tall the notes are, for the panel to fit them.
  readonly property real docHeight: docColumn.implicitHeight
  component PlainText: PanelText { ctl: docScroll.ctl }

  contentWidth: width
  contentHeight: docColumn.implicitHeight
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  interactive: contentHeight > height

  WheelScroll { flickable: docScroll }

  function scrollBy(delta) {
    contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + delta))
  }
  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Escape || event.key === Qt.Key_F1) ctl.showTab("projects")
    else if (event.key === Qt.Key_Down) scrollBy(ctl.sp(40))
    else if (event.key === Qt.Key_Up) scrollBy(-ctl.sp(40))
    else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Space) scrollBy(height * 0.9)
    else if (event.key === Qt.Key_PageUp) scrollBy(-height * 0.9)
    else if (event.key === Qt.Key_Home) contentY = 0
    else if (event.key === Qt.Key_End) scrollBy(contentHeight)
    else if (event.key === Qt.Key_E && (event.modifiers & Qt.ControlModifier)) ctl.editDoc()
    else return
    event.accepted = true
  }

  Column {
    id: docColumn
    width: Math.min(docScroll.width, ctl.sp(1100))
    spacing: ctl.sp(4)

    PlainText {
      visible: ctl.docLines.length === 0
      width: parent.width
      topPadding: ctl.sp(24)
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: ctl.tr.t("commands.empty").arg(ctl.shownDocFile)
      color: ctl.dim
    }

    Repeater {
      model: ctl.docLines

      delegate: Item {
        id: docLine
        required property var modelData
        readonly property string kind: modelData.kind
        readonly property bool isItem: kind === "item"
        width: docColumn.width
        implicitHeight: kind === "gap" ? ctl.sp(8)
          : Math.max(docTerm.visible ? docTerm.implicitHeight : 0, docBody.implicitHeight)
            + (kind === "code" ? 0 : kind === "title" || kind === "heading" ? ctl.sp(8) : ctl.sp(2))

        // A fenced block reads as one slab.
        Rectangle {
          visible: docLine.kind === "code"
          anchors.fill: parent
          anchors.topMargin: -docColumn.spacing
          color: Qt.alpha(ctl.foreground, 0.07)
        }
        PlainText {
          id: docTerm
          visible: docLine.isItem
          x: ctl.sp(6)
          width: docLine.modelData.term !== "" ? Math.max(implicitWidth, ctl.sp(190)) : implicitWidth
          text: docLine.modelData.term !== "" ? docLine.modelData.term : "\u2022"
          color: docLine.modelData.term !== "" ? ctl.accent : ctl.dim
          font.bold: docLine.modelData.term !== ""
        }
        PlainText {
          id: docBody
          x: docLine.isItem ? docTerm.x + docTerm.width + ctl.sp(12) : docLine.kind === "code" ? ctl.sp(12) : 0
          width: parent.width - x
          wrapMode: docLine.kind === "code" ? Text.NoWrap : Text.Wrap
          elide: docLine.kind === "code" ? Text.ElideRight : Text.ElideNone
          text: docLine.modelData.text
          color: docLine.kind === "title" ? ctl.accent : docLine.kind === "code" ? ctl.green : ctl.foreground
          font.bold: docLine.kind === "title" || docLine.kind === "heading"
          font.pixelSize: ctl.fs(docLine.kind === "title" ? Style.font.title
            : docLine.kind === "heading" ? Style.font.subtitle : Style.font.body)
        }
      }
    }
  }
}
