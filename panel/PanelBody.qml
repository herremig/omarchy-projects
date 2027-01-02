import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// What the panel holds: the tabs and machines, the tiles, the filter, the
// groups of projects, the cards that come up over them, and the footer.
FocusScope {
  id: body
  // The widget (BarWidget.qml): its state, colours, sizes and strings.
  required property var ctl
  component PlainText: PanelText { ctl: body.ctl }
  component Pill: PanelPill { ctl: body.ctl }
  component StatTile: PanelStatTile { ctl: body.ctl }
  component Overlay: PanelOverlay { ctl: body.ctl }
  anchors.fill: parent
  property alias field: field
  readonly property real gap: ctl.sp(12)
  readonly property bool onCommands: ctl.tab === "commands"
  // As tall as the list, or as a card over it when that needs more.
  implicitHeight: Math.max(listHeight, ctl.sp(60) + (ctl.moving ? moveCard.implicitHeight : ctl.partsShown ? partsCard.implicitHeight : 0))
  readonly property real listHeight: head.implicitHeight + gap
    + (onCommands ? Math.max(docScroll.docHeight, ctl.sp(160))
      : ctl.shown.groups.length > 0 ? groupsRow.implicitHeight : message.implicitHeight + ctl.sp(24))
    + gap + footer.height + ctl.sp(4) + about.height

  // The keyboard goes to whichever tab is showing.
  function refocus() {
    if (onCommands) docScroll.forceActiveFocus()
    else if (ctl.creating) createCard.reset()
    else field.forceActiveFocus()
  }

  // The machine button under a point of the panel, or null.
  function machineAt(point) {
    for (var i = 0; i < machineRow.children.length; i++) {
      var item = machineRow.children[i]
      if (!item || item.machineKey === undefined || item.machineKey === null || !item.visible) continue
      var p = body.mapToItem(item, point.x, point.y)
      if (p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height) return item.machineKey
    }
    return null
  }

  // Keep the keyboard's row in view.
  function reveal(item) {
    var p = item.mapToItem(groupsRow, 0, 0)
    if (p.y < scroll.contentY) scroll.contentY = p.y
    else if (p.y + item.height > scroll.contentY + scroll.height) scroll.contentY = p.y + item.height - scroll.height
    if (p.x < scroll.contentX) scroll.contentX = p.x
    else if (p.x + item.width > scroll.contentX + scroll.width) scroll.contentX = p.x + item.width - scroll.width
  }

  Column {
    id: head
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: body.gap

    // One line: the tabs, then the machines, then what there is to say
    // about the one showing. Something always fills the rest of the
    // line, so the buttons keep their places from tab to tab.
    RowLayout {
      id: machineRow
      readonly property bool machines: ctl.machineList.length > 0 && !body.onCommands
      width: parent.width
      spacing: ctl.sp(8)

      Pill {
        text: ctl.tr.t("tab.projects")
        selected: !body.onCommands
        onClicked: ctl.showTab("projects")
      }
      Pill {
        text: ctl.tr.t("tab.commands")
        selected: body.onCommands
        onClicked: ctl.showTab("commands")
      }
      Rectangle {
        visible: machineRow.machines
        Layout.leftMargin: ctl.sp(6)
        Layout.rightMargin: ctl.sp(6)
        implicitWidth: Math.max(1, ctl.sp(1))
        implicitHeight: ctl.sp(18)
        color: Qt.alpha(ctl.foreground, 0.25)
      }
      Pill {
        visible: machineRow.machines
        machineKey: ""
        text: ctl.machineLabel("")
        selected: ctl.machine === ""
        onClicked: { ctl.machine = ""; field.forceActiveFocus() }
      }
      Repeater {
        model: ctl.machineList
        delegate: Pill {
          required property string modelData
          visible: machineRow.machines
          machineKey: modelData
          text: modelData
          selected: ctl.machine === modelData
          onClicked: { ctl.machine = modelData; field.forceActiveFocus() }
        }
      }
      Pill {
        visible: !ctl.remote && !body.onCommands
        text: "\u{F0415} " + ctl.tr.t("create.label")
        onClicked: ctl.startCreate()
      }
      // Drop a project here to archive it; a click archives the one the
      // keyboard is on.
      Pill {
        visible: ctl.canArchive && !ctl.remote && !body.onCommands
        machineKey: ctl.archiveKey
        text: "\u{F003C} " + ctl.tr.t("archive.label")
        onClicked: { if (ctl.chosen) ctl.askArchive(ctl.chosen.path); field.forceActiveFocus() }
      }
      PlainText {
        visible: body.onCommands
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideMiddle
        text: ctl.shownDocFile
        color: ctl.dim
        font.pixelSize: ctl.fs(Style.font.bodySmall)
      }
      Pill {
        visible: body.onCommands
        text: ctl.tr.t("commands.edit")
        onClicked: ctl.editDoc()
      }
      PlainText {
        visible: !body.onCommands
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
        font.pixelSize: ctl.fs(Style.font.bodySmall)
        color: ctl.scanInfo.offline ? ctl.orange : ctl.dim
        text: ctl.dragProject ? ctl.tr.t("drag.hint")
          : !ctl.remote ? (ctl.canMove && ctl.canArchive ? ctl.tr.t("hint.drag.both") : ctl.canMove ? ctl.tr.t("hint.drag")
            : ctl.canArchive ? ctl.tr.t("hint.drag.archive") : "")
          : ctl.scanInfo.offline && ctl.scanInfo.scannedAt > 0
            ? (ctl.scanInfo.reason !== ""
              ? ctl.tr.t("remote.stale.why").arg(ctl.machine).arg(ctl.scanInfo.reason).arg(ctl.dateText(ctl.scanInfo.scannedAt))
              : ctl.tr.t("remote.stale").arg(ctl.machine).arg(ctl.dateText(ctl.scanInfo.scannedAt)))
          : ctl.scanInfo.offline ? ctl.unreachableText
          : !ctl.loaded ? ctl.tr.t("remote.connecting").arg(ctl.machine)
          : ctl.tr.t("remote.live").arg(ctl.shownRoot)
      }
    }

    // A setting the panel had to ignore, or a check program that is not
    // installed: said here, where it would otherwise just go missing.
    PlainText {
      visible: ctl.problemText !== ""
      width: parent.width
      wrapMode: Text.Wrap
      text: "\u{F0026} " + ctl.problemText
      color: ctl.orange
      font.pixelSize: ctl.fs(Style.font.bodySmall)
    }
    // Jobs, links and launchers of projects that are not on this machine.
    PlainText {
      visible: !ctl.remote && !body.onCommands && ctl.partsInfo.left.length > 0
      text: "\u{F0026} " + ctl.tr.tn("left.line", ctl.partsInfo.left.length).arg(ctl.fmt(ctl.partsInfo.left.length))
      color: leftMouse.containsMouse ? ctl.accent : ctl.yellow
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      MouseArea {
        id: leftMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ctl.showParts("", ctl.partsInfo.left)
      }
    }

    RowLayout {
      visible: !body.onCommands
      width: parent.width
      spacing: ctl.sp(10)

      StatTile {
        value: ctl.fmt(ctl.totals.projects)
        label: ctl.tr.tn("stat.projects", ctl.totals.projects)
        tint: ctl.accent
        flag: "all"
      }
      StatTile {
        value: ctl.fmt(ctl.totals.week)
        label: ctl.tr.t("stat.week")
        tint: ctl.green
        flag: "week"
      }
      StatTile {
        value: ctl.fmt(ctl.totals.dirty)
        label: ctl.tr.t("stat.dirty")
        tint: ctl.yellow
        flag: "dirty"
      }
      StatTile {
        value: ctl.fmt(ctl.totals.unpushed)
        label: ctl.tr.t("stat.unpushed")
        tint: ctl.blue
        flag: "unpushed"
      }
      StatTile {
        value: ctl.totals.sized > 0 ? ctl.sizeLabel(ctl.totals.sizeKb) : ctl.tr.t("size.unknown")
        label: ctl.tr.t("stat.size")
        tint: ctl.orange
      }
    }

    RowLayout {
      visible: !body.onCommands
      width: parent.width
      spacing: ctl.sp(8)

      PlainText {
        text: "\u{F0349}"
        color: ctl.dim
        font.pixelSize: ctl.fs(Style.font.title)
      }
      TextField {
        id: field
        focus: true
        Layout.fillWidth: true
        placeholderText: ctl.tr.t("filter.placeholder")
        maximumLength: 80
        Component.onCompleted: ctl.applyPendingFilter()
        foreground: ctl.foreground
        font.family: ctl.fontFamily
        font.pixelSize: ctl.fs(Style.font.body)
        onTextChanged: {
          ctl.filter = text
          ctl.cursor = text !== "" ? 0 : -1
          scroll.contentY = 0
        }
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          // Which key does what is Model.keyAction's to say; this does it.
          var action = ctl.keyAction(event, text === "")
          if (action === "") return
          event.accepted = true
          switch (action) {
          // The list of keys.
          case "help": ctl.helping = true; break
          // Reading a check's output, or the list of keys.
          case "close": if (ctl.partsShown) ctl.partsShown = null; else if (ctl.helping) ctl.helping = false; else ctl.hideCheck(); break
          case "open": ctl.openCheck(); break
          case "scroll-down": checkCard.scrollBy(ctl.sp(40)); break
          case "scroll-up": checkCard.scrollBy(-ctl.sp(40)); break
          case "page-down": checkCard.scrollBy(checkCard.pageHeight * 0.9); break
          case "page-up": checkCard.scrollBy(-checkCard.pageHeight * 0.9); break
          // The question before a move or an archive.
          case "yes": ctl.confirmMove(); break
          case "next-target": ctl.cycleTarget(1); break
          case "previous-target": ctl.cycleTarget(-1); break
          case "parts-1": case "parts-2": case "parts-3":
            if (Model.asksParts(ctl.movePlan)) ctl.moveParts = Model.PART_CHOICES[Number(action.slice(6)) - 1]
            break
          case "build": if (ctl.movePlan && ctl.movePlan.skipKb > 0) ctl.moveNoBuild = !ctl.moveNoBuild; break
          case "no": ctl.pendingMove = null; break
          // The list.
          case "down": ctl.move(1); break
          case "up": ctl.move(-1); break
          case "left": ctl.moveColumn(-1); break
          case "right": ctl.moveColumn(1); break
          case "next-group": ctl.jumpGroup(1); break
          case "previous-group": ctl.jumpGroup(-1); break
          case "next-machine": ctl.cycleMachine(1); break
          case "previous-machine": ctl.cycleMachine(-1); break
          case "commands": ctl.showTab("commands"); break
          case "terminal": case "files": case "editor": ctl.activate(action); break
          case "readme": case "page": case "check": ctl.launch(ctl.chosen, action); break
          case "back":
            if (text !== "") text = ""
            else if (ctl.flag !== "all") ctl.flag = "all"
            else ctl.close()
            break
          case "rescan": ctl.scan(true); break
          case "new": ctl.startCreate(); break
          case "pin": ctl.togglePin(ctl.chosen); break
          case "move": if (ctl.chosen) ctl.askMove(ctl.chosen.path, ctl.machine, ctl.remote ? "" : null); break
          case "archive": if (ctl.chosen) ctl.askArchive(ctl.chosen.path); break
          }
        }
      }
      Repeater {
        model: Model.SORTS
        delegate: Pill {
          required property string modelData
          text: ctl.tr.t("sort." + modelData)
          selected: ctl.sort === modelData
          onClicked: { ctl.sort = modelData; ctl.cursor = -1; field.forceActiveFocus() }
        }
      }
      Pill {
        id: refresh
        implicitWidth: implicitHeight
        onClicked: { ctl.scan(true); field.forceActiveFocus() }
        PlainText {
          anchors.centerIn: parent
          text: "\u{F0450}"
          color: ctl.busy ? ctl.accent : ctl.foreground
          font.pixelSize: ctl.fs(Style.font.title)
          RotationAnimation on rotation {
            running: ctl.busy && ctl.opened && Style.duration(900) > 0
            from: 0; to: 360; duration: 900; loops: Animation.Infinite
            onRunningChanged: if (!running) refreshGlyphReset.restart()
          }
          Timer { id: refreshGlyphReset; interval: 0; onTriggered: parent.rotation = 0 }
        }
      }
    }
  }

  PlainText {
    id: message
    visible: ctl.shown.groups.length === 0 && !body.onCommands
    anchors.top: head.bottom
    anchors.topMargin: body.gap + ctl.sp(12)
    anchors.horizontalCenter: parent.horizontalCenter
    text: !ctl.loaded && ctl.groups.length === 0 ? ctl.tr.t("scanning")
      : ctl.scanInfo.offline && ctl.groups.length === 0 ? ctl.unreachableText
      : ctl.groups.length === 0 ? ctl.tr.t("empty").arg(ctl.shownRoot) : ctl.tr.t("empty.filtered")
    color: ctl.dim
  }

  // Scrolls both ways when the groups outgrow the screen.
  Flickable {
    id: scroll
    visible: ctl.shown.groups.length > 0 && !body.onCommands
    anchors.top: head.bottom
    anchors.topMargin: body.gap
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer.top
    anchors.bottomMargin: body.gap
    contentWidth: groupsRow.implicitWidth
    contentHeight: groupsRow.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height || contentWidth > width

    WheelScroll { flickable: scroll }

    Row {
      id: groupsRow
      spacing: ctl.sp(18)

      Repeater {
        model: ctl.shown.groups

        delegate: GroupColumn {
          ctl: body.ctl
          width: Math.max(ctl.columnWidth,
            (scroll.width - (ctl.shown.groups.length - 1) * groupsRow.spacing) / Math.max(1, ctl.shown.groups.length))
        }
      }
    }
  }

  // The dragged project, following the pointer.
  Rectangle {
    visible: ctl.dragProject !== null
    z: 20
    x: Math.max(0, Math.min(body.width - width, ctl.dragPos.x + ctl.sp(12)))
    y: Math.max(0, Math.min(body.height - height, ctl.dragPos.y + ctl.sp(10)))
    width: ghostText.implicitWidth + ctl.sp(20)
    height: ghostText.implicitHeight + ctl.sp(10)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    border.width: Math.max(1, ctl.sp(1))
    border.color: ctl.dropTarget !== null ? ctl.green : Qt.alpha(ctl.foreground, 0.4)
    PlainText {
      id: ghostText
      anchors.centerIn: parent
      font.pixelSize: ctl.fs(Style.font.bodySmall)
      color: ctl.dropTarget !== null ? ctl.green : ctl.foreground
      text: !ctl.dragProject ? ""
        : ctl.dropTarget !== null ? ctl.tr.t("drag.to").arg(ctl.dragProject.path).arg(ctl.machineLabel(ctl.dropTarget))
        : ctl.dragProject.path
    }
  }

  // The choices for a move. Nothing moves until they are confirmed.
  Overlay {
    visible: ctl.moving
    maxWidth: ctl.sp(640)
    contentHeight: moveCard.implicitHeight

    MoveCard {
      id: moveCard
      ctl: body.ctl
      anchors.fill: parent
      anchors.margins: ctl.sp(18)
      onDone: field.forceActiveFocus()
    }
  }

  // What a project has installed, or what others left behind.
  Overlay {
    visible: ctl.partsShown !== null
    maxWidth: ctl.sp(720)
    contentHeight: partsCard.implicitHeight
    onDismissed: { ctl.partsShown = null; field.forceActiveFocus() }

    PartsCard {
      id: partsCard
      ctl: body.ctl
      anchors.fill: parent
      anchors.margins: ctl.sp(18)
    }
  }

  // The question before an archive.
  Overlay {
    visible: ctl.pendingMove !== null && !ctl.moving
    edge: ctl.orange
    contentHeight: ask.implicitHeight

    ConfirmCard {
      id: ask
      ctl: body.ctl
      anchors.fill: parent
      anchors.margins: ctl.sp(18)
      onDone: field.forceActiveFocus()
    }
  }

  // The new-project box: a name, and the group it goes into.
  Overlay {
    visible: ctl.creating
    maxWidth: ctl.sp(560)
    contentHeight: createCard.implicitHeight

    CreateCard {
      id: createCard
      ctl: body.ctl
      anchors.fill: parent
      anchors.margins: ctl.sp(18)
    }
  }

  // What the check program printed for one project, read in place.
  Overlay {
    visible: ctl.checkProject !== null
    edge: ctl.checkColor(checkCard.p.check)
    maxWidth: ctl.sp(900)
    contentHeight: checkCard.implicitHeight
    onDismissed: ctl.hideCheck()

    CheckCard {
      id: checkCard
      ctl: body.ctl
      anchors.fill: parent
      anchors.margins: ctl.sp(18)
    }
  }

  // Every key the panel answers to; the footer has room for a few.
  Overlay {
    visible: ctl.helping
    maxWidth: ctl.sp(860)
    contentHeight: helpCard.implicitHeight
    onDismissed: { ctl.helping = false; field.forceActiveFocus() }

    HelpCard {
      id: helpCard
      ctl: body.ctl
      anchors.fill: parent
      anchors.margins: ctl.sp(18)
    }
  }

  // The Commands tab: the user's own notes on the commands they have,
  // read from a markdown file and drawn as plain text.
  CommandsView {
    id: docScroll
    ctl: body.ctl
    visible: body.onCommands
    anchors.top: head.bottom
    anchors.topMargin: body.gap
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer.top
    anchors.bottomMargin: body.gap
  }

  // What the pointer or the keyboard is on; the keys when on nothing.
  DetailFooter {
    id: footer
    ctl: body.ctl
    onCommands: body.onCommands
    anchors.bottom: about.top
    anchors.bottomMargin: ctl.sp(4)
  }
  PanelAbout {
    id: about
    ctl: body.ctl
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
  }
}
