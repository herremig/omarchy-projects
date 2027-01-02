import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// Before a move: which machine, what happens to what the project has
// installed, and whether build output goes too. Nothing moves until Move.
Column {
  id: ask
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  // Cancelled with the button.
  signal done()
  component PlainText: PanelText { ctl: ask.ctl }
  component Pill: PanelPill { ctl: ask.ctl }
  component Note: PanelText {
    ctl: ask.ctl
    width: ask.width
    wrapMode: Text.Wrap
    color: ctl.dim
    font.pixelSize: ctl.fs(Style.font.bodySmall)
  }

  spacing: ctl.sp(12)
  readonly property var m: ctl.pendingMove || ({ path: "", from: "", to: null })
  readonly property bool back: m.from !== ""
  readonly property var plan: ctl.movePlan
  readonly property string source: ctl.machineLabel(m.from)
  readonly property string target: m.to === null ? "" : ctl.machineLabel(m.to)
  function listed(hand) {
    return (plan ? plan.parts : []).filter(function(p) { return p.hand === hand }).map(ctl.partLabel).join(", ")
  }

  PlainText {
    width: parent.width
    wrapMode: Text.Wrap
    font.pixelSize: ctl.fs(Style.font.subtitle)
    font.bold: true
    text: ask.back ? ctl.tr.t("move.title.back").arg(ask.m.path).arg(ask.source) : ctl.tr.t("move.title.out").arg(ask.m.path)
  }

  // The machines it can go to. One that did not answer can't be picked.
  Flow {
    visible: !ask.back
    width: parent.width
    spacing: ctl.sp(8)
    Repeater {
      model: ctl.machineList
      delegate: Pill {
        required property string modelData
        readonly property bool down: ctl.awayInfo.hosts[modelData] === "down"
        enabled: !down
        text: down ? ctl.tr.t("move.down").arg(modelData) : modelData
        selected: ask.m.to === modelData
        onClicked: ctl.pickTarget(modelData)
      }
    }
  }

  Note {
    visible: !ctl.customMover
    color: ctl.movePlanError !== "" ? ctl.orange : ctl.dim
    text: ctl.movePlanError !== "" ? ctl.tr.t("move.plan.failed").arg(ctl.movePlanError)
      : !ask.plan ? ctl.tr.t("move.plan.reading")
      : ask.plan.blind ? ctl.tr.t("move.plan.blind").arg(ask.source)
      : ctl.tr.t("move.plan.size").arg(ctl.sizeLabel(ask.plan.sizeKb - (ctl.moveNoBuild ? ask.plan.skipKb : 0)))
  }
  Note {
    visible: !!ask.plan && ask.plan.busy.length > 0
    color: ctl.yellow
    text: ask.plan ? "\u{F0026} " + ctl.tr.t("move.busy").arg(ask.plan.busy.join(", ")) : ""
  }

  // What is installed, and the choice that has to be made about it.
  Column {
    visible: Model.asksParts(ask.plan)
    width: parent.width
    spacing: ctl.sp(6)
    Note { color: ctl.foreground; text: ctl.tr.t("move.parts").arg(ask.source).arg(ask.listed(false)) }
    Flow {
      width: parent.width
      spacing: ctl.sp(8)
      Repeater {
        model: Model.PART_CHOICES
        delegate: Pill {
          required property string modelData
          required property int index
          text: (index + 1) + "  " + ctl.tr.t("move.parts." + modelData)
            .replace("%1", modelData === "setup" ? (ask.target !== "" ? ask.target : ctl.tr.t("move.there")) : ask.source)
          selected: ctl.moveParts === modelData
          onClicked: ctl.moveParts = modelData
        }
      }
    }
    Note { text: ctl.tr.t(ctl.moveParts === "" ? "move.parts.choose" : "move.parts." + ctl.moveParts + ".why") }
  }
  Note {
    visible: ask.listed(true) !== ""
    text: ctl.tr.t("move.parts.hand").arg(ask.listed(true))
  }
  Pill {
    visible: !!ask.plan && ask.plan.skipKb > 0
    text: (ctl.moveNoBuild ? "\u{F0132}  " : "\u{F0131}  ") + ctl.tr.t("move.nobuild").arg(ctl.sizeLabel(ask.plan ? ask.plan.skipKb : 0))
    selected: ctl.moveNoBuild
    onClicked: ctl.moveNoBuild = !ctl.moveNoBuild
  }

  Note { text: ctl.tr.t("move.body").arg(ask.source) }
  Row {
    spacing: ctl.sp(8)
    Pill {
      enabled: ctl.moveReady
      text: ask.back ? ctl.tr.t("move.confirm.back") : ask.target !== "" ? ctl.tr.t("move.confirm.to").arg(ask.target) : ctl.tr.t("move.confirm")
      selected: true
      onClicked: ctl.confirmMove()
    }
    Pill { text: ctl.tr.t("move.cancel"); onClicked: { ctl.pendingMove = null; ask.done() } }
  }
  Note {
    font.pixelSize: ctl.fs(Style.font.caption)
    text: ask.back ? ctl.tr.t("move.keys.back") : ctl.tr.t("move.keys")
  }
}
