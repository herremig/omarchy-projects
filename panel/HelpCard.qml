import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// Every key the panel answers to; the footer has room for a few.
Column {
  id: helpCard
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: helpCard.ctl }

  spacing: ctl.sp(12)

  PlainText {
    text: ctl.tr.t("help.title")
    font.pixelSize: ctl.fs(Style.font.subtitle)
    font.bold: true
  }
  GridLayout {
    width: parent.width
    columns: 4
    columnSpacing: ctl.sp(14)
    rowSpacing: ctl.sp(5)
    Repeater {
      // Keys keep their names; what they do is translated.
      model: [
        { k: "\u2191 \u2193", t: "help.move" }, { k: "Enter", t: "help.terminal" },
        { k: "Alt+\u2190 \u2192", t: "help.column" }, { k: "Shift+Enter", t: "help.files" },
        { k: "Tab", t: "help.group" }, { k: "Ctrl+Enter", t: "help.editor" },
        { k: "Ctrl+Tab", t: "help.machine" }, { k: "Ctrl+O", t: "help.readme" },
        { k: "F1", t: "help.commands" }, { k: "Ctrl+I", t: "help.page" },
        { k: "Ctrl+R", t: "help.rescan" }, { k: "Ctrl+K", t: "help.check" },
        { k: "Ctrl+N", t: "help.new" }, { k: "Ctrl+Delete", t: "help.archive" },
        { k: "Ctrl+P", t: "help.pin" }, { k: "", t: "help.none" },
        { k: "?", t: "help.help" }, { k: "Esc", t: "help.back" }
      ]
      delegate: PlainText {
        required property var modelData
        required property int index
        // Two to a row: the key, then what it does.
        Layout.column: (index % 2) * 2
        Layout.row: Math.floor(index / 2)
        text: modelData.k
        color: ctl.accent
        font.bold: true
        font.pixelSize: ctl.fs(Style.font.bodySmall)
      }
    }
    Repeater {
      model: ["help.move", "help.terminal", "help.column", "help.files", "help.group", "help.editor", "help.machine",
        "help.readme", "help.commands", "help.page", "help.rescan", "help.check", "help.new", "help.archive",
        "help.pin", "help.none", "help.help", "help.back"]
      delegate: PlainText {
        required property string modelData
        required property int index
        Layout.column: (index % 2) * 2 + 1
        Layout.row: Math.floor(index / 2)
        Layout.fillWidth: true
        text: modelData === "help.none" ? "" : ctl.tr.t(modelData)
        elide: Text.ElideRight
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
