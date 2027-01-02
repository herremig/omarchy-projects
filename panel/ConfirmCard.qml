import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// The question before a move or an archive. Nothing happens until it is
// answered.
Column {
  id: ask
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  // Cancelled with the button.
  signal done()
  component PlainText: PanelText { ctl: ask.ctl }
  component Pill: PanelPill { ctl: ask.ctl }

  spacing: ctl.sp(10)
  readonly property var m: ctl.pendingMove || ({ path: "", from: "", to: "" })
  readonly property bool archive: m.to === ctl.archiveKey
  // The project as the last scan knows it, to say what state it is in.
  readonly property var project: ctl.pendingMove ? ctl.findProject(m.path) : null
  readonly property bool unsaved: !!project && project.dirty !== 0
  readonly property bool unpushed: !!project && (project.toPush > 0 || project.gitState === "local")

  PlainText {
    width: parent.width
    wrapMode: Text.WordWrap
    font.pixelSize: ctl.fs(Style.font.subtitle)
    font.bold: true
    text: ask.archive ? ctl.tr.t("archive.title").arg(ask.m.path)
      : ctl.tr.t("move.title").arg(ask.m.path).arg(ctl.machineLabel(ask.m.from)).arg(ctl.machineLabel(ask.m.to))
  }
  PlainText {
    width: parent.width
    wrapMode: Text.WordWrap
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.bodySmall)
    text: ask.archive ? ctl.tr.t("archive.body").arg(ctl.archiveRoot + "/" + ask.m.path + ".zip")
      : ctl.tr.t("move.body").arg(ctl.machineLabel(ask.m.from))
  }
  // Work that exists nowhere else goes into the zip with the rest,
  // but it is worth knowing before the folder leaves this machine.
  PlainText {
    visible: ask.archive && (ask.unsaved || ask.unpushed)
    width: parent.width
    wrapMode: Text.WordWrap
    color: ctl.yellow
    font.pixelSize: ctl.fs(Style.font.bodySmall)
    text: "\u{F0026} " + (ask.unsaved && ask.unpushed ? ctl.tr.t("archive.warn.both")
      : ask.unsaved ? ctl.tr.t("archive.warn.dirty") : ctl.tr.t("archive.warn.unpushed"))
  }
  PlainText {
    visible: ask.archive && !!ask.project && ask.project.sizeKb >= 0
    width: parent.width
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.bodySmall)
    text: ask.project ? ctl.tr.t("archive.size").arg(ctl.sizeLabel(ask.project.sizeKb)) : ""
  }
  Row {
    spacing: ctl.sp(8)
    Pill { text: ask.archive ? ctl.tr.t("archive.confirm") : ctl.tr.t("move.confirm"); selected: true; onClicked: { ctl.confirmMove() } }
    Pill { text: ctl.tr.t("move.cancel"); onClicked: { ctl.pendingMove = null; ask.done() } }
    PlainText {
      anchors.verticalCenter: parent.verticalCenter
      leftPadding: ctl.sp(8)
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.caption)
      text: ask.archive ? ctl.tr.t("archive.keys") : ctl.tr.t("move.keys")
    }
  }
}
