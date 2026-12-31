import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// Every piece of text on the panel: plain text, whatever it holds, since
// folder and branch names are not ours.
Text {
  textFormat: Text.PlainText
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  color: ctl.foreground
  font.family: ctl.fontFamily
  font.pixelSize: ctl.fs(Style.font.body)
}
