import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// The new-project box: a name, and the group it goes into.
Column {
  id: createCard
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  // Start over, with the keyboard in the name box.
  function reset() { nameField.text = ""; nameField.forceActiveFocus() }
  component PlainText: PanelText { ctl: createCard.ctl }
  component Pill: PanelPill { ctl: createCard.ctl }

  spacing: ctl.sp(10)
  readonly property var target: Model.newProject(nameField.text, ctl.createIn)

  PlainText {
    width: parent.width
    font.pixelSize: ctl.fs(Style.font.subtitle)
    font.bold: true
    text: ctl.tr.t("create.title")
  }
  Flow {
    width: parent.width
    spacing: ctl.sp(8)
    visible: ctl.groupNames.length > 0
    Repeater {
      model: ctl.groupNames
      delegate: Pill {
        required property string modelData
        text: modelData
        selected: createCard.target ? createCard.target.group === modelData : ctl.createIn === modelData
        onClicked: { ctl.createGroup = modelData; nameField.forceActiveFocus() }
      }
    }
  }
  TextField {
    id: nameField
    width: parent.width
    placeholderText: ctl.tr.t("create.placeholder")
    maximumLength: 120
    foreground: ctl.foreground
    font.family: ctl.fontFamily
    font.pixelSize: ctl.fs(Style.font.body)
    onTextChanged: ctl.createError = ""
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) ctl.submitCreate(text)
      else if (event.key === Qt.Key_Escape) ctl.hideCreate()
      else if (event.key === Qt.Key_Tab) ctl.cycleCreateGroup(1)
      else if (event.key === Qt.Key_Backtab) ctl.cycleCreateGroup(-1)
      else return
      event.accepted = true
    }
  }
  // Where it will go, or why it can't.
  PlainText {
    width: parent.width
    wrapMode: Text.Wrap
    font.pixelSize: ctl.fs(Style.font.bodySmall)
    color: ctl.createError !== "" ? ctl.orange : ctl.dim
    text: ctl.createError === "exists" ? ctl.tr.t("create.exists")
      : ctl.createError === "failed" ? ctl.tr.t("create.failed")
      : ctl.createError === "invalid" || (nameField.text.trim() !== "" && !createCard.target) ? ctl.tr.t("create.invalid")
      : createCard.target ? ctl.tr.t("create.body").arg(ctl.shownRoot + "/" + createCard.target.path)
      : ctl.tr.t("create.hint")
  }
  Row {
    spacing: ctl.sp(8)
    Pill { text: ctl.tr.t("create.confirm"); selected: true; onClicked: { ctl.submitCreate(nameField.text); nameField.forceActiveFocus() } }
    Pill { text: ctl.tr.t("move.cancel"); onClicked: ctl.hideCreate() }
    PlainText {
      anchors.verticalCenter: parent.verticalCenter
      leftPadding: ctl.sp(8)
      color: ctl.dim
      font.pixelSize: ctl.fs(Style.font.caption)
      text: ctl.tr.t("create.keys")
    }
  }
}
