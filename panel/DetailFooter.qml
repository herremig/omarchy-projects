import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// What the pointer or the keyboard is on; the keys when on nothing.
Item {
  id: footer
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  // The Commands tab is showing.
  property bool onCommands: false
  component PlainText: PanelText { ctl: footer.ctl }

  anchors.left: parent.left
  anchors.right: parent.right
  height: ctl.sp(20)
  clip: true

  // What the git glyph on each row means, with how many there are.
  Row {
    id: legend
    visible: !ctl.focused && !footer.onCommands
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    spacing: ctl.sp(14)
    Repeater {
      model: [
        { state: "remote", n: ctl.totals.gitRemote },
        { state: "local", n: ctl.totals.gitLocal },
        { state: "none", n: ctl.totals.gitNone }
      ]
      delegate: Row {
        required property var modelData
        spacing: ctl.sp(4)
        PlainText {
          text: ctl.gitGlyphs[modelData.state]
          color: ctl.gitColor(modelData.state)
          font.pixelSize: ctl.fs(Style.font.bodySmall)
        }
        PlainText {
          text: ctl.tr.t("legend.item").arg(ctl.gitLabel(modelData.state)).arg(ctl.fmt(modelData.n))
          color: ctl.dim
          font.pixelSize: ctl.fs(Style.font.caption)
        }
      }
    }
  }

  PlainText {
    visible: footer.onCommands
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width
    text: ctl.tr.t("hint.commands")
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.caption)
    elide: Text.ElideRight
  }

  PlainText {
    visible: !ctl.focused && !footer.onCommands
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width - legend.width - ctl.sp(16)
    text: ctl.tip !== "" ? ctl.tip
      : Model.fitHints(ctl.remote ? ctl.tr.t("hint.remote") : ctl.machineList.length > 0 ? ctl.tr.t("hint.machines") : ctl.tr.t("hint"),
        width, function(s) { return Math.ceil(hintMetrics.advanceWidth(s)) })
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.caption)
    elide: Text.ElideRight
  }

  Row {
    id: details
    visible: !!ctl.focused && !footer.onCommands
    anchors.verticalCenter: parent.verticalCenter
    spacing: ctl.sp(14)
    readonly property var p: ctl.focused || ({})

    PlainText {
      text: parent.p.path || ""
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      font.bold: true
    }
    PlainText {
      text: ctl.tr.t("detail.worked").arg(ctl.dateText(parent.p.activity))
      color: ctl.heatColor(Model.heat(ctl.now, parent.p.activity))
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    PlainText {
      visible: !!parent.p.git && parent.p.branch !== ""
      text: "\u{F062C} " + (parent.p.branch || "")
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    PlainText {
      text: ctl.gitLabel(parent.p.gitState)
      color: ctl.gitColor(parent.p.gitState)
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    PlainText {
      visible: !!parent.p.git
      text: parent.p.dirty > 0 ? ctl.tr.tn("detail.changes", parent.p.dirty).arg(ctl.fmt(parent.p.dirty))
        : parent.p.dirty < 0 ? ctl.tr.t("detail.unknown") : ctl.tr.t("detail.clean")
      color: parent.p.dirty !== 0 ? ctl.yellow : ctl.dim
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    PlainText {
      visible: !!parent.p.git
      text: parent.p.toPush > 0 ? ctl.tr.tn("detail.ahead", parent.p.toPush).arg(ctl.fmt(parent.p.toPush))
        : parent.p.ahead < 0 && parent.p.gitState === "remote" ? ctl.tr.t("detail.noUpstream") : ""
      color: parent.p.toPush > 0 ? ctl.blue : ctl.dim
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    PlainText {
      visible: !!parent.p.check
      text: ctl.checkLabel(parent.p)
      color: ctl.checkColor(parent.p.check)
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    PlainText {
      visible: parent.p.behind > 0
      text: ctl.tr.tn("detail.behind", parent.p.behind || 0).arg(ctl.fmt(parent.p.behind || 0))
      color: ctl.magenta
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    PlainText {
      text: ctl.sizeLabel(parent.p.sizeKb)
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
  }

  // What the mouse does, in the room the details leave: whole hints only.
  PlainText {
    id: mouseHint
    visible: details.visible
    anchors.left: details.right
    anchors.leftMargin: details.spacing
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    elide: Text.ElideRight
    text: ctl.tip !== "" ? ctl.tip : Model.fitHints(ctl.remote ? ctl.tr.t("hint.mouse.remote") : ctl.tr.t("hint.mouse"), width,
      function(s) { return Math.ceil(hintMetrics.advanceWidth(s)) })
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.caption)
  }
  FontMetrics { id: hintMetrics; font: mouseHint.font }
}
