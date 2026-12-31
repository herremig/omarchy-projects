import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Projects: a control center for ~/Projects/<group>/<project>.
//
// The bar icon opens a panel with one column per group, its projects sorted
// by name. Each row shows what kind of project it is, its
// branch, uncommitted and unpushed work, when it was last worked on and its
// size. Typing filters; the tiles at the top narrow to projects active this
// week, with uncommitted changes, or with commits to push.
//
// bin/projects-scan reads the folders and git; this file only draws what
// Model.js makes of its output. Nothing runs while the panel is closed.
Panel {
  id: root
  moduleName: "herremig.projects"
  ipcTarget: "herremig.projects"
  manageIpc: false

  // ---- Settings: `omarchy bar set herremig.projects <key> <value>` ----------
  // root: where the projects live, <root>/<group>/<project>. ~/Projects when
  // empty; an absolute path or one starting with ~/ otherwise.
  readonly property string home: Quickshell.env("HOME")
  readonly property string projectsRoot: Model.rootPath(setting("root", ""), home) || home + "/Projects"
  // machines: other machines to list over SSH, as host names ssh can reach
  // without a password, e.g. ["laptop", "macbook"]. None by default.
  readonly property var machineList: Model.machines(setting("machines", []))
  // remoteRoot: the projects folder on those machines; ~/ is the home there.
  readonly property string remoteRoot: Model.remoteRootPath(setting("remoteRoot", "~/Projects")) || "~/Projects"
  // moveCommand: a program that moves a project between machines, run as
  // `<program> <group>/<project> <from-machine> <to-machine>`. With it set,
  // a project can be dragged onto a machine button. None by default.
  readonly property string moveProgram: Model.moveProgram(setting("moveCommand", ""), home)
  // checkCommand: a program run as `<program> [args...] <project-folder>` for
  // each project here whose files changed since its last run.
  readonly property var checkWords: Model.checkCommand(setting("checkCommand", ""), home)
  // archiveRoot: the folder a project is zipped into when archived, as
  // <archiveRoot>/<group>/<project>.zip. Archiving is off when empty.
  readonly property string archiveRoot: Model.archiveRoot(setting("archiveRoot", ""), home)
  readonly property bool canArchive: archiveRoot !== ""
  readonly property string archiver: Qt.resolvedUrl("bin/project-archive").toString().replace(/^file:\/\//, "")
  // What a drop on the Archive button is called where a machine would be.
  readonly property string archiveKey: "@archive"
  // createCommand: a program that makes a new project, run alone in a
  // terminal in the projects folder, where it asks what it needs. Without
  // one, the panel asks for a name and makes an empty folder.
  readonly property var createWords: Model.checkCommand(setting("createCommand", ""), home)
  readonly property bool canDrag: moveProgram !== "" && localName !== "" && machineList.length > 0
  // sort: the order the panel opens in: "name", "recent" or "size".
  readonly property string defaultSort: Model.sortSetting(setting("sort", "name"))
  // zoom: scales the panel's text and spacing; 1 is the shell's own size.
  readonly property real zoom: Math.max(0.8, Math.min(2, Number(setting("zoom", 1.3)) || 1.3))
  readonly property int columnWidth: root.sp(470)
  // Sizes are measured again when the last measurement is older than this.
  readonly property int sizeMaxAgeSec: 900
  // Settings that hold something unusable are ignored; the panel says which.
  readonly property var settingProblems: Model.settingProblems({
    root: setting("root", ""), remoteRoot: setting("remoteRoot", ""), sort: setting("sort", ""), zoom: setting("zoom", ""),
    machines: setting("machines", ""), moveCommand: setting("moveCommand", ""), checkCommand: setting("checkCommand", ""),
    createCommand: setting("createCommand", ""), archiveRoot: setting("archiveRoot", ""), commands: setting("commands", "")
  }, home)
  readonly property bool checkMissing: checkWords.length > 0 && Model.checkMissing(current.checks)
  readonly property string problemText: {
    var parts = []
    if (settingProblems.length > 0)
      parts.push(strings.tn("settings.unusable", settingProblems.length).arg(settingProblems.join(", ")))
    if (checkMissing) parts.push(strings.t("settings.checkMissing").arg(checkWords[0]))
    return parts.join("  ·  ")
  }
  // -------------------------------------------------------------------------

  readonly property string cli: Qt.resolvedUrl("bin/projects-scan").toString().replace(/^file:\/\//, "")
  readonly property string markdownOpener: Qt.resolvedUrl("bin/open-markdown").toString().replace(/^file:\/\//, "")

  // ---- data: the scanner's raw lines, kept per machine and root.
  // The machine shown: "" is this one, otherwise one of machineList.
  property string machine: ""
  readonly property bool remote: machine !== ""
  readonly property string scanRoot: remote ? remoteRoot : projectsRoot
  readonly property string storeKey: machine + "\t" + scanRoot
  property var store: ({})
  readonly property var current: store[storeKey] || ({ meta: "", size: "", checks: "", loaded: false })
  readonly property string metaText: current.meta
  readonly property string sizeText: current.size
  readonly property bool loaded: current.loaded
  readonly property var scanInfo: Model.info(metaText)
  property real now: Date.now() / 1000
  property string localName: ""

  function put(key, patch) {
    var next = ({})
    for (var k in store) next[k] = store[k]
    var entry = next[key] || ({ meta: "", size: "", checks: "", loaded: false })
    next[key] = {
      meta: patch.meta !== undefined ? patch.meta : entry.meta,
      size: patch.size !== undefined ? patch.size : entry.size,
      checks: patch.checks !== undefined ? patch.checks : entry.checks,
      loaded: patch.loaded !== undefined ? patch.loaded : entry.loaded
    }
    store = next
  }

  // commands: the markdown file the Commands tab shows; <root>/COMMANDS.md
  // when empty.
  readonly property string docFile: Model.docPath(setting("commands", ""), home, projectsRoot)
  readonly property string shownDocFile: Model.tilde(docFile, home)
  property string docText: ""
  readonly property var docLines: Model.doc(docText)
  // "projects" or "commands": which tab of the panel is showing.
  property string tab: "projects"
  function showTab(name) {
    tab = name === "commands" ? "commands" : "projects"
    if (panel.loadedContent) panel.loadedContent.refocus()
  }
  function editDoc() { Quickshell.execDetached(["omarchy-launch-editor", root.docFile]) }

  // Read only while the panel is open; follows the file as it is edited.
  FileView {
    id: docView
    path: root.opened ? root.docFile : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.docText = String(text()).slice(0, 200000)
    onLoadFailed: root.docText = ""
  }

  onMachineListChanged: if (machine !== "" && machineList.indexOf(machine) === -1) machine = ""

  FileView {
    path: "/etc/hostname"
    printErrors: false
    onLoaded: {
      var name = String(text()).trim().slice(0, 64)
      root.localName = Model.validHost(name) ? name : ""
    }
  }
  readonly property var groups: Model.parse(metaText + "\n" + sizeText + "\n" + current.checks)
  readonly property var totals: Model.stats(groups, now)

  // ---- view
  property string filter: ""
  property string flag: "all"
  property string sort: "name"
  readonly property var shown: Model.view(groups, { filter: filter, flag: flag, sort: sort, now: now, pinned: pinned })
  property int cursor: -1
  property var pointed: null
  readonly property var focused: pointed ? pointed
    : (cursor >= 0 && cursor < shown.flat.length ? shown.flat[cursor] : null)
  // What a keyboard shortcut acts on: the keyboard's own row when it has
  // one, and only otherwise the row the pointer happens to rest on.
  readonly property var chosen: cursor >= 0 && cursor < shown.flat.length ? shown.flat[cursor] : pointed
  readonly property bool busy: metaProc.running || sizesProc.running || checksProc.running
  property bool forceSizes: false

  // Another machine or root is another set of projects.
  onStoreKeyChanged: {
    cursor = -1
    if (opened) scan(false)
  }

  onShownChanged: {
    pointed = null
    // A project that was just pinned or unpinned moved: go with it.
    if (followPath !== "") {
      for (var i = 0; i < shown.flat.length; i++) if (shown.flat[i].path === followPath) { cursor = i; break }
    }
    if (cursor >= shown.flat.length) cursor = shown.flat.length - 1
  }

  // ---- pinned projects: kept at the top of their group, in a file of
  // their own (see bin/project-pin), per machine.
  readonly property string pinner: Qt.resolvedUrl("bin/project-pin").toString().replace(/^file:\/\//, "")
  readonly property string pinsFile: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/herremig.projects/pinned"
  property string pinsText: ""
  readonly property var pinned: Model.pins(pinsText, machine)
  property string followPath: ""
  FileView {
    id: pinsView
    path: root.opened ? root.pinsFile : ""
    printErrors: false
    onLoaded: {
      root.pinsText = String(text()).slice(0, 65536)
      root.followPath = ""
    }
    onLoadFailed: { root.pinsText = ""; root.followPath = "" }
  }
  function togglePin(project) {
    if (!project || pinProc.running) return
    root.followPath = project.path
    pinProc.command = [root.pinner, root.machine, project.path]
    pinProc.running = true
  }
  Process {
    id: pinProc
    onExited: pinsView.reload()
  }

  // ---- colours
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color accent: Commons.Color.accent
  // Quieter text: the foreground part of the way to the panel's background,
  // so it recedes on a light theme as well as on a dark one.
  readonly property color dim: {
    var f = foreground, b = Commons.Color.popups.background, k = 0.62
    return Qt.rgba(f.r * k + b.r * (1 - k), f.g * k + b.g * (1 - k), f.b * k + b.b * (1 - k), 1)
  }
  // Between the two: icons that are there to be clicked.
  readonly property color soft: {
    var f = foreground, b = Commons.Color.popups.background, k = 0.82
    return Qt.rgba(f.r * k + b.r * (1 - k), f.g * k + b.g * (1 - k), f.b * k + b.b * (1 - k), 1)
  }
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  property var palette: ({})
  function themed(name, fallback) { return palette[name] ? palette[name] : fallback }
  readonly property color green: themed("green", accent)
  readonly property color yellow: themed("yellow", Commons.Color.warning)
  readonly property color blue: themed("blue", accent)
  readonly property color magenta: themed("magenta", accent)
  readonly property color orange: themed("orange", Commons.Color.warning)

  FileView {
    id: themeColors
    path: Commons.Color.currentThemePath + "/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.palette = Model.parseThemeColors(text())
    onLoadFailed: root.palette = ({})
  }
  Connections {
    target: Commons.Color
    function onAccentChanged() { themeColors.reload() }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---------------------------------------------------------------- helpers

  function sp(n) { return Style.space(n * root.zoom) }
  function fs(px) { return Math.round(px * root.zoom) }

  function fmt(n, decimals) { return Commons.I18n.formatNumber(n, decimals || 0) }

  function heatColor(heat) {
    return heat === "hot" ? green : heat === "warm" ? yellow : heat === "mild" ? blue : dim
  }

  readonly property var kindGlyphs: ({
    dotnet: "\u{F0AAE}", rust: "\u{F1617}", go: "\u{F07D3}", terraform: "\u{F1062}", azure: "\u{F0805}",
    python: "\u{F0320}", typescript: "\u{F06E6}", node: "\u{F0399}", ruby: "\u{F0D2D}", docker: "\u{F0868}",
    notebook: "\u{F0EBF}", qml: "\u{F1355}", web: "\u{F059F}", shell: "\u{F018D}", docs: "\u{F09EE}", folder: "\u{F0256}"
  })

  // One glyph per row says where a project's history lives.
  readonly property var gitGlyphs: ({ remote: "\u{F12CC}", local: "\u{F02A2}", none: "\u{F09DF}" })
  function gitColor(state) { return state === "remote" ? blue : state === "local" ? orange : Qt.alpha(dim, 0.6) }
  readonly property var checkGlyphs: ({ ok: "\u{F08A8}", findings: "\u{F0CF7}", failed: "\u{F161D}" })
  function checkColor(state) { return state === "ok" ? green : state === "findings" ? yellow : orange }
  function checkLabel(p) {
    return p.check === "ok" ? strings.t("check.ok") : p.check === "failed" ? strings.t("check.failed")
      : p.check === "findings" ? strings.tn("check.findings", p.findings).arg(root.fmt(p.findings)) : ""
  }
  function gitLabel(state) {
    return state === "remote" ? strings.t("git.remote") : state === "local" ? strings.t("git.local") : strings.t("git.none")
  }

  function ageText(then) {
    var a = Model.age(root.now, then)
    if (a.unit === "now" || a.unit === "never") return strings.t("age." + a.unit)
    return strings.t("age." + a.unit).arg(fmt(a.n))
  }

  function sizeLabel(kb) {
    var s = Model.size(kb)
    return s ? strings.t("size").arg(fmt(s.value, s.decimals)).arg(s.unit) : strings.t("size.unknown")
  }

  function dateText(then) {
    if (!(then > 0)) return strings.t("age.never")
    return new Date(then * 1000).toLocaleString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
  }

  // ---------------------------------------------------------------- scanning

  // What the running scan is for; the machine can change while it runs.
  property string procHost: ""
  property string procRoot: ""
  property string procKey: ""
  property bool forceNext: false
  property bool again: false

  function scan(force) {
    if (force) root.forceNext = true
    if (metaProc.running || sizesProc.running || checksProc.running) {
      root.again = root.again || !!force || root.procKey !== root.storeKey
      return
    }
    root.again = false
    root.procHost = root.machine
    root.procRoot = root.scanRoot
    root.procKey = root.storeKey
    root.forceSizes = root.forceNext
    root.forceNext = false
    if (!root.current.loaded && root.current.meta === "" && !cachedProc.running) cachedProc.running = true
    metaProc.running = true
  }

  function scanDone() {
    root.forceSizes = false
    root.resolvePendingCheck(true)
    if (root.again || root.procKey !== root.storeKey) {
      root.again = false
      if (root.opened) root.scan(false)
    }
  }

  // The last results, so the panel has something to show at once.
  Process {
    id: cachedProc
    command: [root.cli, "cached", root.procRoot, root.procHost]
    stdout: StdioCollector { id: cachedOut; waitForEnd: true }
    onExited: {
      var entry = root.store[root.procKey]
      if (!entry || !entry.loaded) root.put(root.procKey, { meta: cachedOut.text })
      root.resolvePendingCheck(false)
    }
  }

  // For another machine this goes over SSH; when it can't be reached the
  // scanner answers with its last results and an X line.
  Process {
    id: metaProc
    command: [root.cli, "meta", root.procRoot, root.procHost]
    stdout: StdioCollector { id: metaOut; waitForEnd: true }
    onExited: {
      root.put(root.procKey, { meta: metaOut.text, loaded: true })
      root.now = Date.now() / 1000
      if (Model.info(metaOut.text).offline) root.scanDone()
      else sizesProc.running = true
    }
  }

  // Prints nothing when its cache is fresh enough.
  Process {
    id: sizesProc
    command: [root.cli, "sizes", root.procRoot, root.forceSizes ? "0" : String(root.sizeMaxAgeSec), root.procHost]
    stdout: StdioCollector { id: sizesOut; waitForEnd: true }
    onExited: {
      if (sizesOut.text.trim() !== "") root.put(root.procKey, { size: sizesOut.text })
      if (root.procHost === "" && (root.checkWords.length > 0 || /^C\t/m.test(metaOut.text))) checksProc.running = true
      else root.scanDone()
    }
  }

  // This machine only. Runs the check program on the projects that changed
  // since their last check and reports them all; with no program set it
  // clears what an earlier one left.
  Process {
    id: checksProc
    command: [root.cli, "checks", root.procRoot].concat(root.checkWords)
    stdout: StdioCollector { id: checksOut; waitForEnd: true }
    onExited: {
      // A line that says nothing still replaces the results the scan carried.
      root.put(root.procKey, { checks: checksOut.text.trim() !== "" ? checksOut.text : "\n" })
      root.scanDone()
    }
  }

  onOpenedChanged: {
    if (opened) {
      root.now = Date.now() / 1000
      root.cursor = -1
      root.tab = "projects"
      // Every opening starts the same way: all projects, in the set order.
      root.flag = "all"
      root.sort = root.defaultSort
      root.scan(false)
      Qt.callLater(function() {
        if (!panel.loadedContent) return
        if (root.pendingFilter === "") panel.loadedContent.field.text = ""
        else root.applyPendingFilter()
        panel.loadedContent.forceActiveFocus()
        panel.loadedContent.refocus()
      })
    } else {
      root.pointed = null
      root.dragProject = null
      root.dropTarget = null
      root.pendingMove = null
      root.checkProject = null
      root.checkOutput = ""
      root.pendingCheck = ""
      root.creating = false
      root.helping = false
    }
  }

  // ---------------------------------------------------------------- check output

  // The project whose check output is being read in the panel, and the text.
  property var checkProject: null
  property string checkOutput: ""
  function showCheck(project) {
    if (!project || !project.check || root.remote) return
    if (checkReadProc.running) return
    root.checkOutput = ""
    root.checkProject = project
    checkReadProc.command = [root.cli, "show-check", root.projectsRoot, project.group, project.name]
    checkReadProc.running = true
  }
  // A check asked for by path before the projects were read (the panel
  // reads them only when it opens): shown once a scan knows the project.
  property string pendingCheck: ""
  function findProject(path) {
    for (var i = 0; i < root.groups.length; i++) {
      var list = root.groups[i].projects
      for (var j = 0; j < list.length; j++) if (list[j].path === path) return list[j]
    }
    return null
  }
  function resolvePendingCheck(last) {
    if (root.pendingCheck === "") return
    var project = root.remote ? null : root.findProject(root.pendingCheck)
    if (project && project.check) { root.pendingCheck = ""; root.showCheck(project) }
    else if (last) root.pendingCheck = ""
  }
  function hideCheck() {
    root.checkProject = null
    root.checkOutput = ""
    if (panel.loadedContent) panel.loadedContent.refocus()
  }
  function openCheck() {
    var p = root.checkProject
    if (p) Quickshell.execDetached([root.cli, "open-check", root.projectsRoot, p.group, p.name])
  }
  Process {
    id: checkReadProc
    stdout: StdioCollector { id: checkReadOut; waitForEnd: true }
    onExited: if (root.checkProject) root.checkOutput = Model.checkText(checkReadOut.text)
  }

  // ---------------------------------------------------------------- adding

  // The new-project box is showing; the group a bare name goes into; and
  // what was wrong with the last try: "", "invalid", "exists" or "failed".
  property bool creating: false
  property string createGroup: ""
  // The group in effect: the first one until one is picked, also when the
  // groups arrive after the box opened.
  readonly property string createIn: groupNames.indexOf(createGroup) !== -1 ? createGroup : groupNames.length > 0 ? groupNames[0] : ""
  property string createError: ""
  property var createTarget: null
  readonly property var groupNames: groups.map(function(g) { return g.name })

  // For this machine. With a create command it runs in a terminal;
  // otherwise the panel asks for a name.
  function startCreate() {
    if (root.remote) return
    if (root.createWords.length > 0) {
      var args = Model.createArgs(root.createWords,
        { ok: strings.t("create.done"), failed: strings.t("create.failed.run"), key: strings.t("move.key") })
      Quickshell.execDetached(["omarchy-launch-terminal", "--dir=" + root.projectsRoot, "--"].concat(args))
      root.close()
      return
    }
    root.createGroup = root.chosen ? root.chosen.group : ""
    root.createError = ""
    root.creating = true
    if (panel.loadedContent) panel.loadedContent.refocus()
  }
  function hideCreate() {
    root.creating = false
    if (panel.loadedContent) panel.loadedContent.refocus()
  }
  function cycleCreateGroup(direction) {
    var n = root.groupNames.length
    if (n === 0) return
    root.createGroup = root.groupNames[(root.groupNames.indexOf(root.createIn) + direction + n) % n]
  }
  function submitCreate(text) {
    if (createProc.running) return
    var target = Model.newProject(text, root.createIn)
    if (!target) { root.createError = "invalid"; return }
    if (Model.hasProject(root.groups, target.path)) { root.createError = "exists"; return }
    root.createTarget = target
    createProc.command = ["mkdir", "-p", "--", root.projectsRoot + "/" + target.path]
    createProc.running = true
  }
  Process {
    id: createProc
    onExited: function(code) {
      if (code !== 0 || !root.createTarget) { root.createError = "failed"; return }
      root.creating = false
      if (panel.loadedContent) {
        panel.loadedContent.field.text = root.createTarget.name
        panel.loadedContent.refocus()
      }
      root.scan(false)
    }
  }

  // ---------------------------------------------------------------- actions

  // `project.path` comes from Model.parse: two validated segments under the
  // root. Arguments go straight to the program, never through a shell.
  function launch(project, how) {
    if (!project) return
    if (root.remote) {
      // Only a terminal reaches another machine: an SSH session in the folder.
      if (how !== "terminal" || !Model.validHost(root.machine)) return  // a README there has no program here
      Quickshell.execDetached(["omarchy-launch-terminal", "--", "ssh", "-t", root.machine,
        Model.remoteCommand(root.remoteRoot, project.path)])
      root.close()
      return
    }
    // Read in the panel, which stays open for it.
    if (how === "check") { root.showCheck(project); return }
    var dir = root.projectsRoot + "/" + project.path
    if (how === "readme") {
      // The default program for markdown files; see bin/open-markdown for
      // why this is not xdg-open.
      if (!project.readme) return
      Quickshell.execDetached([root.markdownOpener, dir + "/" + project.readme])
    } else if (how === "page") {
      if (!project.page) return
      Quickshell.execDetached(["xdg-open", dir + "/" + project.page])
    } else if (how === "files") Quickshell.execDetached(["xdg-open", dir])
    else if (how === "editor") Quickshell.execDetached(["omarchy-launch-editor", dir])
    else Quickshell.execDetached(["omarchy-launch-terminal", "--dir=" + dir])
    root.close()
  }

  function activate(how) {
    var flat = root.shown.flat
    var project = root.cursor >= 0 && root.cursor < flat.length ? flat[root.cursor]
      : (flat.length > 0 && (root.filter !== "" || flat.length === 1) ? flat[0] : null)
    root.launch(project, how)
  }

  // To the same row of the column beside this one.
  function moveColumn(direction) {
    var next = Model.columnStep(root.shown.groups, root.cursor, direction)
    if (next < 0) return
    root.pointed = null
    root.cursor = next
  }

  // ---------------------------------------------------------------- keys

  // The list of keys is showing.
  property bool helping: false
  // The names Model.keyAction knows keys by.
  readonly property var keyNames: {
    var names = ({})
    names[Qt.Key_Down] = "Down"; names[Qt.Key_Up] = "Up"; names[Qt.Key_Left] = "Left"; names[Qt.Key_Right] = "Right"
    names[Qt.Key_PageDown] = "PageDown"; names[Qt.Key_PageUp] = "PageUp"
    names[Qt.Key_Return] = "Return"; names[Qt.Key_Enter] = "Enter"; names[Qt.Key_Escape] = "Escape"
    names[Qt.Key_Tab] = "Tab"; names[Qt.Key_Backtab] = "Backtab"; names[Qt.Key_F1] = "F1"
    names[Qt.Key_Delete] = "Delete"; names[Qt.Key_Question] = "?"
    names[Qt.Key_E] = "E"; names[Qt.Key_H] = "H"; names[Qt.Key_I] = "I"; names[Qt.Key_K] = "K"
    names[Qt.Key_N] = "N"; names[Qt.Key_O] = "O"; names[Qt.Key_P] = "P"; names[Qt.Key_R] = "R"
    return names
  }
  // The action a key press asks for (see Model.keyAction), "" when none.
  function keyAction(event, filterEmpty) {
    // Left and Right swap where the columns run right to left.
    var name = root.keyNames[Util.readingKey(event)] || ""
    var mode = root.helping ? "help" : root.checkProject ? "check" : root.pendingMove ? "confirm" : "list"
    return Model.keyAction(mode, name, {
      ctrl: !!(event.modifiers & Qt.ControlModifier), shift: !!(event.modifiers & Qt.ShiftModifier),
      alt: !!(event.modifiers & Qt.AltModifier) }, filterEmpty)
  }

  function move(delta) {
    var n = root.shown.flat.length
    if (n === 0) return
    root.pointed = null
    root.cursor = root.cursor < 0 ? (delta > 0 ? 0 : n - 1) : Math.max(0, Math.min(n - 1, root.cursor + delta))
  }

  // To the first project of the next or previous group that has any.
  function jumpGroup(direction) {
    var firsts = []
    for (var i = 0; i < root.shown.groups.length; i++) {
      if (root.shown.groups[i].first >= 0) firsts.push(root.shown.groups[i].first)
    }
    if (firsts.length === 0) return
    var at = -1
    for (var j = 0; j < firsts.length; j++) if (firsts[j] <= root.cursor) at = j
    var next = root.cursor < 0 ? (direction > 0 ? 0 : firsts.length - 1)
      : (at + direction + firsts.length) % firsts.length
    root.pointed = null
    root.cursor = firsts[next]
  }

  // ---------------------------------------------------------------- moving

  // The project being dragged, where the pointer is in the panel, and the
  // machine button under it when a move there is possible (null otherwise).
  property var dragProject: null
  property point dragPos: Qt.point(0, 0)
  property var dropTarget: null
  // A move waiting for a yes: { path, from, to }, machines as "" or a host.
  property var pendingMove: null

  function machineLabel(key) {
    return key === root.archiveKey ? strings.t("archive.label") : key === "" ? (root.localName !== "" ? root.localName : strings.t("machine.local")) : key
  }

  function dragMove(project, point) {
    root.dragProject = project
    root.dragPos = point
    var over = panel.loadedContent ? panel.loadedContent.machineAt(point) : null
    root.dropTarget = over === null ? null
      : over === root.archiveKey ? (root.canArchive && !root.remote ? over : null)
      : root.canDrag && Model.canMove(root.machine, over) ? over : null
  }

  function dragEnd() {
    if (root.dragProject && root.dropTarget === root.archiveKey) root.askArchive(root.dragProject.path)
    else if (root.dragProject && root.dropTarget !== null)
      root.askMove(root.dragProject.path, root.machine, root.dropTarget)
    root.dragProject = null
    root.dropTarget = null
  }

  function askMove(path, from, to) {
    if (!root.canDrag || !Model.movable(path) || !Model.canMove(from, to)) return false
    if (to !== "" && root.machineList.indexOf(to) === -1) return false
    if (from !== "" && root.machineList.indexOf(from) === -1) return false
    root.pendingMove = { path: path, from: from, to: to }
    return true
  }

  // Archiving is for this machine's projects, and asks like a move does.
  function askArchive(path) {
    if (!root.canArchive || root.remote || !Model.movable(path)) return false
    root.pendingMove = { path: path, from: "", to: root.archiveKey }
    return true
  }

  // The move runs in a terminal, where its progress and any error show.
  function confirmMove() {
    var m = root.pendingMove
    root.pendingMove = null
    if (!m) return
    var args = m.to === root.archiveKey
      ? Model.archiveArgs(root.archiver, root.projectsRoot, m.path, root.archiveRoot,
        { ok: strings.t("archive.done"), failed: strings.t("archive.failed"), key: strings.t("move.key") })
      : Model.moveArgs(root.moveProgram, m.path, m.from, m.to, root.localName,
      { ok: strings.t("move.done"), failed: strings.t("move.failed"), key: strings.t("move.key") })
    if (!args) return
    Quickshell.execDetached(["omarchy-launch-terminal", "--"].concat(args))
    root.close()
  }

  function cycleMachine(direction) {
    var all = [""].concat(root.machineList)
    if (all.length < 2) return
    root.machine = all[(all.indexOf(root.machine) + direction + all.length) % all.length]
  }

  // A moved note points at the machine the project went to: show it there.
  function follow(note) {
    if (root.machineList.indexOf(note.to) === -1) return
    root.machine = note.to
    if (panel.loadedContent) panel.loadedContent.field.text = note.name
  }

  readonly property string unreachableText: scanInfo.reason !== ""
    ? strings.t("remote.unreachable.why").arg(machine).arg(scanInfo.reason)
    : strings.t("remote.unreachable").arg(machine)

  readonly property string shownRoot: remote ? machine + ":" + remoteRoot
    : Model.tilde(projectsRoot, home)

  property string pendingFilter: ""
  function applyPendingFilter() {
    if (!panel.loadedContent || root.pendingFilter === "") return
    panel.loadedContent.field.text = root.pendingFilter
    root.pendingFilter = ""
  }

  function reveal(item) {
    if (panel.loadedContent) panel.loadedContent.reveal(item)
  }

  // `omarchy-shell herremig.projects toggle` opens it from a key binding.
  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { root.scan(true); return "ok" }
    // Open on another machine's projects: `omarchy-shell herremig.projects machine macbook`;
    // an empty name is this machine.
    function machine(name: string): string {
      if (name !== "" && root.machineList.indexOf(name) === -1) return "no such machine"
      root.machine = name
      root.open()
      return "ok"
    }
    // Ask to move a project from the machine it is listed on to another:
    // `omarchy-shell herremig.projects move work/api macbook`. Opens the panel
    // on its confirmation; nothing moves until that is answered there.
    function move(path: string, to: string): string {
      var target = to === root.localName ? "" : to
      if (!root.canDrag) return "no move command set"
      if (!root.askMove(path, root.machine, target)) return "cannot move that"
      root.open()
      return "ok"
    }
    // Ask to archive one of this machine's projects:
    // `omarchy-shell herremig.projects archive personal/old-notes`. Opens the
    // panel on its confirmation; nothing happens until that is answered.
    function archive(path: string): string {
      if (!root.canArchive) return "no archive folder set"
      root.machine = ""
      if (!root.askArchive(path)) return "cannot archive that"
      root.open()
      return "ok"
    }
    // Add a project on this machine: `omarchy-shell herremig.projects add`.
    function add(): void {
      root.machine = ""
      if (root.createWords.length === 0) root.open()
      root.startCreate()
    }
    // Open on the Commands tab: `omarchy-shell herremig.projects commands`.
    function commands(): void {
      root.open()
      root.tab = "commands"
      Qt.callLater(function() { root.showTab("commands") })
    }
    // Open on what the check program said about a project:
    // `omarchy-shell herremig.projects check personal/notes`.
    function check(path: string): string {
      var project = root.remote ? null : root.findProject(path)
      if (project) {
        if (!project.check) return "no check for that"
        root.open()
        root.showCheck(project)
        return "ok"
      }
      // Not read yet, or showing another machine: open on this one and
      // show the check when the scan has it.
      var parts = String(path || "").split("/")
      if ((root.loaded && !root.remote) || parts.length !== 2 || !Model.validName(parts[0]) || !Model.validName(parts[1]))
        return "no such project"
      root.machine = ""
      root.pendingCheck = path
      root.open()
      return "ok"
    }
    // Open with the filter filled in: `omarchy-shell herremig.projects find api`.
    function find(text: string): void {
      root.open()
      root.pendingFilter = String(text || "").replace(/[\x00-\x1f\x7f]/g, "").slice(0, 80)
      Qt.callLater(root.applyPendingFilter)
    }
  }

  // ---------------------------------------------------------------- bar icon

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0253}"
    tooltipText: root.opened ? "" : strings.t("tooltip")
    onPressed: function(mouseButton) { root.toggle() }
  }

  // ---------------------------------------------------------------- look

  component PlainText: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: root.fs(Style.font.body)
  }

  // A figure with its label; one with a `flag` narrows the list when clicked.
  component StatTile: Rectangle {
    id: tile
    property string value: ""
    property string label: ""
    property color tint: root.foreground
    property string flag: ""
    readonly property bool selected: flag !== "" && root.flag === flag
    Layout.fillWidth: true
    Layout.preferredWidth: root.sp(120)
    implicitHeight: root.sp(50)
    radius: Style.cornerRadius
    color: Qt.alpha(tint, selected ? 0.24 : tileMouse.containsMouse && flag !== "" ? 0.16 : 0.09)
    border.width: Math.max(1, root.sp(1))
    border.color: Qt.alpha(tint, selected ? 0.9 : 0.28)
    Behavior on color { ColorAnimation { duration: Style.duration(140) } }

    Column {
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: root.sp(12)
      anchors.rightMargin: root.sp(12)
      spacing: root.sp(1)
      PlainText {
        text: tile.value
        color: tile.tint
        font.pixelSize: root.fs(Style.font.title) + root.sp(4)
        font.bold: true
        width: parent.width
        elide: Text.ElideRight
      }
      PlainText {
        text: tile.label
        color: root.dim
        font.pixelSize: root.fs(Style.font.caption)
        width: parent.width
        elide: Text.ElideRight
      }
    }

    MouseArea {
      id: tileMouse
      anchors.fill: parent
      enabled: tile.flag !== ""
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        root.flag = tile.selected || tile.flag === "all" ? "all" : tile.flag
        root.cursor = -1
      }
    }
  }

  component Pill: Rectangle {
    id: pill
    property string text: ""
    property bool selected: false
    // For a machine button: the machine it stands for, "" being this one.
    property var machineKey: null
    readonly property bool dropOk: machineKey !== null && root.dragProject !== null
      && (machineKey === root.archiveKey ? root.canArchive && !root.remote : root.canDrag && Model.canMove(root.machine, machineKey))
    readonly property bool dropHot: dropOk && root.dropTarget === machineKey
    signal clicked()
    implicitWidth: pillText.implicitWidth + root.sp(20)
    implicitHeight: root.sp(26)
    radius: Style.cornerRadius
    color: dropHot ? Qt.alpha(root.green, 0.35) : dropOk ? Qt.alpha(root.green, 0.12)
      : selected ? Qt.alpha(root.accent, 0.22) : pillMouse.containsMouse ? Style.hoverFill : "transparent"
    border.width: Math.max(1, root.sp(dropOk ? 2 : 1))
    border.color: dropOk ? Qt.alpha(root.green, dropHot ? 1 : 0.7)
      : selected ? Qt.alpha(root.accent, 0.8) : Qt.alpha(root.foreground, 0.18)
    PlainText {
      id: pillText
      anchors.centerIn: parent
      text: pill.text
      color: pill.selected ? root.accent : root.foreground
      font.pixelSize: root.fs(Style.font.bodySmall)
    }
    MouseArea {
      id: pillMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: pill.clicked()
    }
  }

  // An icon in a column of its own that opens something the project has:
  // its README, its page, its check. The column stays, empty, on a row
  // whose project has none.
  component IconCell: Item {
    id: cell
    property bool shown: false
    property string glyph: ""
    property color tint: root.dim
    signal entered()
    signal activated()
    Layout.preferredWidth: root.sp(22)
    Layout.fillHeight: true
    PlainText {
      anchors.centerIn: parent
      visible: cell.shown
      text: cell.glyph
      color: cellMouse.containsMouse ? root.accent : cell.tint
      font.pixelSize: root.fs(Style.font.title)
    }
    Rectangle {
      anchors.centerIn: parent
      width: parent.width
      height: width
      radius: Style.cornerRadius
      color: cellMouse.containsMouse ? Qt.alpha(root.accent, 0.18) : "transparent"
      z: -1
    }
    MouseArea {
      id: cellMouse
      anchors.fill: parent
      enabled: cell.shown
      visible: enabled
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onContainsMouseChanged: if (containsMouse) cell.entered()
      onClicked: cell.activated()
    }
  }

  // A card over the dimmed panel: a question, a form, something to read.
  // What is put in it fills the card; `contentHeight` is how tall that is.
  component Overlay: Rectangle {
    id: overlay
    default property alias content: card.data
    property color edge: root.accent
    property real maxWidth: root.sp(520)
    property real contentHeight: 0
    // A click beside the card.
    signal dismissed()
    z: 30
    anchors.fill: parent
    color: Qt.alpha(Commons.Color.popups.background, 0.88)
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.AllButtons
      onWheel: function(wheel) { wheel.accepted = true }
      onClicked: overlay.dismissed()
    }
    Rectangle {
      id: card
      anchors.centerIn: parent
      width: Math.min(parent.width - root.sp(24), overlay.maxWidth)
      height: Math.min(parent.height - root.sp(24), overlay.contentHeight + root.sp(36))
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      border.width: Math.max(1, root.sp(1))
      border.color: Qt.alpha(overlay.edge, 0.8)
      // Clicks on the card stay on it.
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }
  }

  component ProjectRow: Rectangle {
    id: row
    required property var modelData
    readonly property var project: modelData
    readonly property bool isCursor: root.cursor === project.flat
    readonly property color tint: root.heatColor(Model.heat(root.now, project.activity))
    readonly property bool movable: (root.canDrag || (root.canArchive && !root.remote)) && Model.movable(project.path)

    width: parent ? parent.width : 0
    height: root.sp(Style.spacing.popupRowHeight)
    radius: Style.cornerRadius
    color: isCursor ? Qt.alpha(root.accent, 0.2) : rowMouse.containsMouse ? Style.hoverFill : "transparent"
    onIsCursorChanged: if (isCursor) root.reveal(row)

    RowLayout {
      // Above the row's own mouse area, so the README and page icons get their clicks;
      // the texts take none and let the row have the rest.
      z: 1
      anchors.fill: parent
      anchors.leftMargin: root.sp(8)
      anchors.rightMargin: root.sp(8)
      spacing: root.sp(7)

      PlainText {
        text: root.kindGlyphs[row.project.kind] || root.kindGlyphs.folder
        color: row.tint
        font.pixelSize: root.fs(Style.font.title)
        horizontalAlignment: Text.AlignHCenter
        Layout.preferredWidth: root.sp(18)
      }
      // Git with a remote, git on this machine only, or no git.
      PlainText {
        text: root.gitGlyphs[row.project.gitState] || root.gitGlyphs.none
        color: root.gitColor(row.project.gitState)
        font.pixelSize: root.fs(Style.font.body)
        horizontalAlignment: Text.AlignHCenter
        Layout.preferredWidth: root.sp(16)
      }
      // The name, and a pin beside it when the project is pinned. The
      // narrowest it gets leaves room for every detail column at once.
      Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: root.sp(110)
        PlainText {
          id: nameText
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, parent.width - (pinMark.visible ? pinMark.width + root.sp(6) : 0))
          text: row.project.name
          elide: Text.ElideRight
        }
        PlainText {
          id: pinMark
          visible: row.project.pinned === true
          anchors.left: nameText.right
          anchors.leftMargin: root.sp(6)
          anchors.verticalCenter: parent.verticalCenter
          text: "\u{F0403}"
          color: root.accent
          font.pixelSize: root.fs(Style.font.bodySmall)
        }
      }
      // Every detail below keeps a fixed column, shown or empty, as long as
      // some project in view has it: the rows line up down the panel.

      // Opens the project's README.md in the default markdown program.
      IconCell {
        visible: !root.remote && root.shown.cols.readme
        shown: row.project.readme !== ""
        glyph: "\u{F0F5B}"
        tint: root.soft
        onEntered: root.pointed = row.project
        onActivated: root.launch(row.project, "readme")
      }
      // Opens the project's index.html in the default browser.
      IconCell {
        visible: !root.remote && root.shown.cols.page
        shown: row.project.page !== ""
        glyph: "\u{F059F}"
        tint: root.soft
        onEntered: root.pointed = row.project
        onActivated: root.launch(row.project, "page")
      }
      // What the check program made of the project; opens what it printed.
      IconCell {
        visible: !root.remote && root.shown.cols.check
        shown: row.project.check !== ""
        glyph: root.checkGlyphs[row.project.check] || ""
        tint: root.checkColor(row.project.check)
        onEntered: root.pointed = row.project
        onActivated: root.launch(row.project, "check")
      }
      PlainText {
        visible: root.shown.cols.dirty
        text: row.project.dirty > 0 ? "\u{F09DE}" + root.fmt(row.project.dirty) : row.project.dirty < 0 ? "\u{F09DE}?" : ""
        color: root.yellow
        font.pixelSize: root.fs(Style.font.bodySmall)
        horizontalAlignment: Text.AlignRight
        Layout.preferredWidth: root.sp(36)
      }
      PlainText {
        visible: root.shown.cols.ahead
        text: row.project.toPush > 0 ? "\u{F005D}" + root.fmt(row.project.toPush) : ""
        color: root.blue
        font.pixelSize: root.fs(Style.font.bodySmall)
        horizontalAlignment: Text.AlignRight
        Layout.preferredWidth: root.sp(26)
      }
      PlainText {
        visible: root.shown.cols.behind
        text: row.project.behind > 0 ? "\u{F0045}" + root.fmt(row.project.behind) : ""
        color: root.magenta
        font.pixelSize: root.fs(Style.font.bodySmall)
        horizontalAlignment: Text.AlignRight
        Layout.preferredWidth: root.sp(26)
      }
      PlainText {
        text: root.ageText(row.project.activity)
        color: row.tint
        font.pixelSize: root.fs(Style.font.bodySmall)
        horizontalAlignment: Text.AlignRight
        Layout.preferredWidth: root.sp(32)
      }
      PlainText {
        text: root.sizeLabel(row.project.sizeKb)
        color: root.dim
        font.pixelSize: root.fs(Style.font.bodySmall)
        horizontalAlignment: Text.AlignRight
        Layout.preferredWidth: root.sp(52)
      }
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      // Dragging a row onto a machine button moves the project there.
      property real pressX: 0
      property real pressY: 0
      property bool dragged: false
      preventStealing: row.movable
      onPressed: function(mouse) { pressX = mouse.x; pressY = mouse.y; dragged = false }
      onPositionChanged: function(mouse) {
        if (!pressed || !row.movable || !(mouse.buttons & Qt.LeftButton) || !panel.loadedContent) return
        if (!dragged && Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) < root.sp(12)) return
        dragged = true
        root.dragMove(row.project, rowMouse.mapToItem(panel.loadedContent, mouse.x, mouse.y))
      }
      onReleased: if (dragged) root.dragEnd()
      onCanceled: { dragged = false; root.dragProject = null; root.dropTarget = null }
      onContainsMouseChanged: {
        if (containsMouse) root.pointed = row.project
        else if (root.pointed === row.project) root.pointed = null
      }
      onClicked: function(mouse) {
        if (dragged) { dragged = false; return }
        root.launch(row.project, mouse.button === Qt.RightButton ? "files"
          : mouse.button === Qt.MiddleButton ? "editor" : "terminal")
      }
    }
  }

  // ---------------------------------------------------------------- panel

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(panel.padding * 2 + Math.max(root.sp(900),
      Math.max(1, root.shown.groups.length) * root.columnWidth
      + Math.max(0, root.shown.groups.length - 1) * root.sp(18)))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: FocusScope {
      id: body
      anchors.fill: parent
      property alias field: field
      readonly property real gap: root.sp(12)
      readonly property bool onCommands: root.tab === "commands"
      implicitHeight: head.implicitHeight + gap
        + (onCommands ? Math.max(docColumn.implicitHeight, root.sp(160))
          : root.shown.groups.length > 0 ? groupsRow.implicitHeight : message.implicitHeight + root.sp(24))
        + gap + footer.height

      // The keyboard goes to whichever tab is showing.
      function refocus() {
        if (onCommands) docScroll.forceActiveFocus()
        else if (root.creating) { nameField.text = ""; nameField.forceActiveFocus() }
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
          readonly property bool machines: root.machineList.length > 0 && !body.onCommands
          width: parent.width
          spacing: root.sp(8)

          Pill {
            text: strings.t("tab.projects")
            selected: !body.onCommands
            onClicked: root.showTab("projects")
          }
          Pill {
            text: strings.t("tab.commands")
            selected: body.onCommands
            onClicked: root.showTab("commands")
          }
          Rectangle {
            visible: machineRow.machines
            Layout.leftMargin: root.sp(6)
            Layout.rightMargin: root.sp(6)
            implicitWidth: Math.max(1, root.sp(1))
            implicitHeight: root.sp(18)
            color: Qt.alpha(root.foreground, 0.25)
          }
          Pill {
            visible: machineRow.machines
            machineKey: ""
            text: root.machineLabel("")
            selected: root.machine === ""
            onClicked: { root.machine = ""; field.forceActiveFocus() }
          }
          Repeater {
            model: root.machineList
            delegate: Pill {
              required property string modelData
              visible: machineRow.machines
              machineKey: modelData
              text: modelData
              selected: root.machine === modelData
              onClicked: { root.machine = modelData; field.forceActiveFocus() }
            }
          }
          Pill {
            visible: !root.remote && !body.onCommands
            text: "\u{F0415} " + strings.t("create.label")
            onClicked: root.startCreate()
          }
          // Drop a project here to archive it; a click archives the one the
          // keyboard is on.
          Pill {
            visible: root.canArchive && !root.remote && !body.onCommands
            machineKey: root.archiveKey
            text: "\u{F003C} " + strings.t("archive.label")
            onClicked: { if (root.chosen) root.askArchive(root.chosen.path); field.forceActiveFocus() }
          }
          PlainText {
            visible: body.onCommands
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideMiddle
            text: root.shownDocFile
            color: root.dim
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          Pill {
            visible: body.onCommands
            text: strings.t("commands.edit")
            onClicked: root.editDoc()
          }
          PlainText {
            visible: !body.onCommands
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            font.pixelSize: root.fs(Style.font.bodySmall)
            color: root.scanInfo.offline ? root.orange : root.dim
            text: root.dragProject ? strings.t("drag.hint")
              : !root.remote ? (root.canDrag && root.canArchive ? strings.t("hint.drag.both") : root.canDrag ? strings.t("hint.drag")
                : root.canArchive ? strings.t("hint.drag.archive") : "")
              : root.scanInfo.offline && root.scanInfo.scannedAt > 0
                ? (root.scanInfo.reason !== ""
                  ? strings.t("remote.stale.why").arg(root.machine).arg(root.scanInfo.reason).arg(root.dateText(root.scanInfo.scannedAt))
                  : strings.t("remote.stale").arg(root.machine).arg(root.dateText(root.scanInfo.scannedAt)))
              : root.scanInfo.offline ? root.unreachableText
              : !root.loaded ? strings.t("remote.connecting").arg(root.machine)
              : strings.t("remote.live").arg(root.shownRoot)
          }
        }

        // A setting the panel had to ignore, or a check program that is not
        // installed: said here, where it would otherwise just go missing.
        PlainText {
          visible: root.problemText !== ""
          width: parent.width
          wrapMode: Text.Wrap
          text: "\u{F0026} " + root.problemText
          color: root.orange
          font.pixelSize: root.fs(Style.font.bodySmall)
        }

        RowLayout {
          visible: !body.onCommands
          width: parent.width
          spacing: root.sp(10)

          StatTile {
            value: root.fmt(root.totals.projects)
            label: strings.tn("stat.projects", root.totals.projects)
            tint: root.accent
            flag: "all"
          }
          StatTile {
            value: root.fmt(root.totals.week)
            label: strings.t("stat.week")
            tint: root.green
            flag: "week"
          }
          StatTile {
            value: root.fmt(root.totals.dirty)
            label: strings.t("stat.dirty")
            tint: root.yellow
            flag: "dirty"
          }
          StatTile {
            value: root.fmt(root.totals.unpushed)
            label: strings.t("stat.unpushed")
            tint: root.blue
            flag: "unpushed"
          }
          StatTile {
            value: root.totals.sized > 0 ? root.sizeLabel(root.totals.sizeKb) : strings.t("size.unknown")
            label: strings.t("stat.size")
            tint: root.orange
          }
        }

        RowLayout {
          visible: !body.onCommands
          width: parent.width
          spacing: root.sp(8)

          PlainText {
            text: "\u{F0349}"
            color: root.dim
            font.pixelSize: root.fs(Style.font.title)
          }
          TextField {
            id: field
            focus: true
            Layout.fillWidth: true
            placeholderText: strings.t("filter.placeholder")
            maximumLength: 80
            Component.onCompleted: root.applyPendingFilter()
            foreground: root.foreground
            font.family: root.fontFamily
            font.pixelSize: root.fs(Style.font.body)
            onTextChanged: {
              root.filter = text
              root.cursor = text !== "" ? 0 : -1
              scroll.contentY = 0
            }
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: function(event) {
              // Which key does what is Model.keyAction's to say; this does it.
              var action = root.keyAction(event, text === "")
              if (action === "") return
              event.accepted = true
              switch (action) {
              // The list of keys.
              case "help": root.helping = true; break
              // Reading a check's output, or the list of keys.
              case "close": if (root.helping) root.helping = false; else root.hideCheck(); break
              case "open": root.openCheck(); break
              case "scroll-down": checkScroll.scrollBy(root.sp(40)); break
              case "scroll-up": checkScroll.scrollBy(-root.sp(40)); break
              case "page-down": checkScroll.scrollBy(checkScroll.height * 0.9); break
              case "page-up": checkScroll.scrollBy(-checkScroll.height * 0.9); break
              // The question before a move or an archive.
              case "yes": root.confirmMove(); break
              case "no": root.pendingMove = null; break
              // The list.
              case "down": root.move(1); break
              case "up": root.move(-1); break
              case "left": root.moveColumn(-1); break
              case "right": root.moveColumn(1); break
              case "next-group": root.jumpGroup(1); break
              case "previous-group": root.jumpGroup(-1); break
              case "next-machine": root.cycleMachine(1); break
              case "previous-machine": root.cycleMachine(-1); break
              case "commands": root.showTab("commands"); break
              case "terminal": case "files": case "editor": root.activate(action); break
              case "readme": case "page": case "check": root.launch(root.chosen, action); break
              case "back":
                if (text !== "") text = ""
                else if (root.flag !== "all") root.flag = "all"
                else root.close()
                break
              case "rescan": root.scan(true); break
              case "new": root.startCreate(); break
              case "pin": root.togglePin(root.chosen); break
              case "archive": if (root.chosen) root.askArchive(root.chosen.path); break
              }
            }
          }
          Repeater {
            model: Model.SORTS
            delegate: Pill {
              required property string modelData
              text: strings.t("sort." + modelData)
              selected: root.sort === modelData
              onClicked: { root.sort = modelData; root.cursor = -1; field.forceActiveFocus() }
            }
          }
          Pill {
            id: refresh
            implicitWidth: implicitHeight
            onClicked: { root.scan(true); field.forceActiveFocus() }
            PlainText {
              anchors.centerIn: parent
              text: "\u{F0450}"
              color: root.busy ? root.accent : root.foreground
              font.pixelSize: root.fs(Style.font.title)
              RotationAnimation on rotation {
                running: root.busy && root.opened && Style.duration(900) > 0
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
        visible: root.shown.groups.length === 0 && !body.onCommands
        anchors.top: head.bottom
        anchors.topMargin: body.gap + root.sp(12)
        anchors.horizontalCenter: parent.horizontalCenter
        text: !root.loaded && root.groups.length === 0 ? strings.t("scanning")
          : root.scanInfo.offline && root.groups.length === 0 ? root.unreachableText
          : root.groups.length === 0 ? strings.t("empty").arg(root.shownRoot) : strings.t("empty.filtered")
        color: root.dim
      }

      // Scrolls both ways when the groups outgrow the screen.
      Flickable {
        id: scroll
        visible: root.shown.groups.length > 0 && !body.onCommands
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
          spacing: root.sp(18)

          Repeater {
            model: root.shown.groups

            delegate: Column {
              id: groupColumn
              required property var modelData
              width: Math.max(root.columnWidth,
                (scroll.width - (root.shown.groups.length - 1) * groupsRow.spacing) / Math.max(1, root.shown.groups.length))
              spacing: root.sp(1)

              Item {
                width: parent.width
                height: groupName.implicitHeight + root.sp(10)

                PlainText {
                  id: groupName
                  text: groupColumn.modelData.name
                  color: root.accent
                  font.pixelSize: root.fs(Style.font.subtitle)
                  font.bold: true
                  elide: Text.ElideRight
                  anchors.left: parent.left
                  anchors.leftMargin: root.sp(8)
                  anchors.right: groupSummary.left
                  anchors.rightMargin: root.sp(8)
                }
                PlainText {
                  id: groupSummary
                  readonly property int n: groupColumn.modelData.projects.length
                  text: groupColumn.modelData.sizeKb > 0
                    ? strings.tn("group.summary", n).arg(root.fmt(n)).arg(root.sizeLabel(groupColumn.modelData.sizeKb))
                    : strings.tn("group.count", n).arg(root.fmt(n))
                  color: root.dim
                  font.pixelSize: root.fs(Style.font.caption)
                  anchors.right: parent.right
                  anchors.rightMargin: root.sp(8)
                  anchors.baseline: groupName.baseline
                }
                Rectangle {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: root.sp(3)
                  height: Math.max(1, root.sp(1))
                  color: Qt.alpha(root.accent, 0.3)
                }
              }

              PlainText {
                visible: groupColumn.modelData.projects.length === 0 && groupColumn.modelData.moved.length === 0
                text: strings.t("group.empty")
                color: root.dim
                leftPadding: root.sp(8)
                topPadding: root.sp(4)
              }

              Repeater {
                model: groupColumn.modelData.projects
                delegate: ProjectRow {}
              }

              // Projects that were moved to another machine: click to go there.
              Repeater {
                model: groupColumn.modelData.moved
                delegate: Rectangle {
                  id: note
                  required property var modelData
                  readonly property bool known: root.machineList.indexOf(modelData.to) !== -1
                  width: groupColumn.width
                  height: root.sp(Style.spacing.popupRowHeight)
                  radius: Style.cornerRadius
                  color: noteMouse.containsMouse && known ? Style.hoverFill : "transparent"

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: root.sp(8)
                    anchors.rightMargin: root.sp(8)
                    spacing: root.sp(7)
                    PlainText {
                      text: "\u{F0256}"
                      color: root.dim
                      font.pixelSize: root.fs(Style.font.title)
                      horizontalAlignment: Text.AlignHCenter
                      Layout.preferredWidth: root.sp(18)
                    }
                    PlainText {
                      text: note.modelData.name
                      color: root.dim
                      elide: Text.ElideRight
                      Layout.fillWidth: true
                    }
                    PlainText {
                      text: strings.t("moved.to").arg(note.modelData.to)
                      color: note.known ? root.accent : root.dim
                      font.pixelSize: root.fs(Style.font.bodySmall)
                    }
                  }
                  MouseArea {
                    id: noteMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: note.known ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.follow(note.modelData)
                  }
                }
              }
            }
          }
        }
      }

      // The dragged project, following the pointer.
      Rectangle {
        visible: root.dragProject !== null
        z: 20
        x: Math.max(0, Math.min(body.width - width, root.dragPos.x + root.sp(12)))
        y: Math.max(0, Math.min(body.height - height, root.dragPos.y + root.sp(10)))
        width: ghostText.implicitWidth + root.sp(20)
        height: ghostText.implicitHeight + root.sp(10)
        radius: Style.cornerRadius
        color: Commons.Color.popups.background
        border.width: Math.max(1, root.sp(1))
        border.color: root.dropTarget !== null ? root.green : Qt.alpha(root.foreground, 0.4)
        PlainText {
          id: ghostText
          anchors.centerIn: parent
          font.pixelSize: root.fs(Style.font.bodySmall)
          color: root.dropTarget !== null ? root.green : root.foreground
          text: !root.dragProject ? ""
            : root.dropTarget !== null ? strings.t("drag.to").arg(root.dragProject.path).arg(root.machineLabel(root.dropTarget))
            : root.dragProject.path
        }
      }

      // The question a drop asks. Nothing moves until it is answered.
      Overlay {
        visible: root.pendingMove !== null
        edge: root.orange
        contentHeight: ask.implicitHeight

        Column {
          id: ask
          anchors.fill: parent
          anchors.margins: root.sp(18)
          spacing: root.sp(10)
          readonly property var m: root.pendingMove || ({ path: "", from: "", to: "" })
          readonly property bool archive: m.to === root.archiveKey
          // The project as the last scan knows it, to say what state it is in.
          readonly property var project: root.pendingMove ? root.findProject(m.path) : null
          readonly property bool unsaved: !!project && project.dirty !== 0
          readonly property bool unpushed: !!project && (project.toPush > 0 || project.gitState === "local")

          PlainText {
            width: parent.width
            wrapMode: Text.WordWrap
            font.pixelSize: root.fs(Style.font.subtitle)
            font.bold: true
            text: ask.archive ? strings.t("archive.title").arg(ask.m.path)
              : strings.t("move.title").arg(ask.m.path).arg(root.machineLabel(ask.m.from)).arg(root.machineLabel(ask.m.to))
          }
          PlainText {
            width: parent.width
            wrapMode: Text.WordWrap
            color: root.dim
            font.pixelSize: root.fs(Style.font.bodySmall)
            text: ask.archive ? strings.t("archive.body").arg(root.archiveRoot + "/" + ask.m.path + ".zip")
              : strings.t("move.body").arg(root.machineLabel(ask.m.from))
          }
          // Work that exists nowhere else goes into the zip with the rest,
          // but it is worth knowing before the folder leaves this machine.
          PlainText {
            visible: ask.archive && (ask.unsaved || ask.unpushed)
            width: parent.width
            wrapMode: Text.WordWrap
            color: root.yellow
            font.pixelSize: root.fs(Style.font.bodySmall)
            text: "\u{F0026} " + (ask.unsaved && ask.unpushed ? strings.t("archive.warn.both")
              : ask.unsaved ? strings.t("archive.warn.dirty") : strings.t("archive.warn.unpushed"))
          }
          PlainText {
            visible: ask.archive && !!ask.project && ask.project.sizeKb >= 0
            width: parent.width
            color: root.dim
            font.pixelSize: root.fs(Style.font.bodySmall)
            text: ask.project ? strings.t("archive.size").arg(root.sizeLabel(ask.project.sizeKb)) : ""
          }
          Row {
            spacing: root.sp(8)
            Pill { text: ask.archive ? strings.t("archive.confirm") : strings.t("move.confirm"); selected: true; onClicked: { root.confirmMove() } }
            Pill { text: strings.t("move.cancel"); onClicked: { root.pendingMove = null; field.forceActiveFocus() } }
            PlainText {
              anchors.verticalCenter: parent.verticalCenter
              leftPadding: root.sp(8)
              color: root.dim
              font.pixelSize: root.fs(Style.font.caption)
              text: ask.archive ? strings.t("archive.keys") : strings.t("move.keys")
            }
          }
        }
      }

      // The new-project box: a name, and the group it goes into.
      Overlay {
        visible: root.creating
        maxWidth: root.sp(560)
        contentHeight: createCard.implicitHeight

        Column {
          id: createCard
          anchors.fill: parent
          anchors.margins: root.sp(18)
          spacing: root.sp(10)
          readonly property var target: Model.newProject(nameField.text, root.createIn)

          PlainText {
            width: parent.width
            font.pixelSize: root.fs(Style.font.subtitle)
            font.bold: true
            text: strings.t("create.title")
          }
          Flow {
            width: parent.width
            spacing: root.sp(8)
            visible: root.groupNames.length > 0
            Repeater {
              model: root.groupNames
              delegate: Pill {
                required property string modelData
                text: modelData
                selected: createCard.target ? createCard.target.group === modelData : root.createIn === modelData
                onClicked: { root.createGroup = modelData; nameField.forceActiveFocus() }
              }
            }
          }
          TextField {
            id: nameField
            width: parent.width
            placeholderText: strings.t("create.placeholder")
            maximumLength: 120
            foreground: root.foreground
            font.family: root.fontFamily
            font.pixelSize: root.fs(Style.font.body)
            onTextChanged: root.createError = ""
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.submitCreate(text)
              else if (event.key === Qt.Key_Escape) root.hideCreate()
              else if (event.key === Qt.Key_Tab) root.cycleCreateGroup(1)
              else if (event.key === Qt.Key_Backtab) root.cycleCreateGroup(-1)
              else return
              event.accepted = true
            }
          }
          // Where it will go, or why it can't.
          PlainText {
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: root.fs(Style.font.bodySmall)
            color: root.createError !== "" ? root.orange : root.dim
            text: root.createError === "exists" ? strings.t("create.exists")
              : root.createError === "failed" ? strings.t("create.failed")
              : root.createError === "invalid" || (nameField.text.trim() !== "" && !createCard.target) ? strings.t("create.invalid")
              : createCard.target ? strings.t("create.body").arg(root.shownRoot + "/" + createCard.target.path)
              : strings.t("create.hint")
          }
          Row {
            spacing: root.sp(8)
            Pill { text: strings.t("create.confirm"); selected: true; onClicked: { root.submitCreate(nameField.text); nameField.forceActiveFocus() } }
            Pill { text: strings.t("move.cancel"); onClicked: root.hideCreate() }
            PlainText {
              anchors.verticalCenter: parent.verticalCenter
              leftPadding: root.sp(8)
              color: root.dim
              font.pixelSize: root.fs(Style.font.caption)
              text: strings.t("create.keys")
            }
          }
        }
      }

      // What the check program printed for one project, read in place.
      Overlay {
        visible: root.checkProject !== null
        edge: root.checkColor(checkCard.p.check)
        maxWidth: root.sp(900)
        contentHeight: checkCard.implicitHeight
        onDismissed: root.hideCheck()

        ColumnLayout {
          id: checkCard
          anchors.fill: parent
          anchors.margins: root.sp(18)
          spacing: root.sp(10)
          readonly property var p: root.checkProject || ({ path: "", check: "", findings: 0 })

          RowLayout {
            Layout.fillWidth: true
            spacing: root.sp(10)
            PlainText {
              text: root.checkGlyphs[checkCard.p.check] || ""
              color: root.checkColor(checkCard.p.check)
              font.pixelSize: root.fs(Style.font.title)
            }
            PlainText {
              text: checkCard.p.path
              font.pixelSize: root.fs(Style.font.subtitle)
              font.bold: true
              elide: Text.ElideMiddle
              Layout.fillWidth: true
            }
            PlainText {
              text: root.checkLabel(checkCard.p)
              color: root.checkColor(checkCard.p.check)
              font.pixelSize: root.fs(Style.font.bodySmall)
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
              text: root.checkOutput !== "" ? root.checkOutput : checkReadProc.running ? "" : strings.t("check.none")
              color: root.checkOutput !== "" ? root.foreground : root.dim
            }
          }
          RowLayout {
            Layout.fillWidth: true
            spacing: root.sp(8)
            Pill { text: strings.t("check.close"); selected: true; onClicked: root.hideCheck() }
            Pill { text: strings.t("check.open"); onClicked: root.openCheck() }
            PlainText {
              Layout.fillWidth: true
              leftPadding: root.sp(8)
              color: root.dim
              font.pixelSize: root.fs(Style.font.caption)
              elide: Text.ElideRight
              text: strings.t("check.keys")
            }
          }
        }
      }

      // Every key the panel answers to; the footer has room for a few.
      Overlay {
        visible: root.helping
        maxWidth: root.sp(860)
        contentHeight: helpCard.implicitHeight
        onDismissed: { root.helping = false; field.forceActiveFocus() }

        Column {
          id: helpCard
          anchors.fill: parent
          anchors.margins: root.sp(18)
          spacing: root.sp(12)

          PlainText {
            text: strings.t("help.title")
            font.pixelSize: root.fs(Style.font.subtitle)
            font.bold: true
          }
          GridLayout {
            width: parent.width
            columns: 4
            columnSpacing: root.sp(14)
            rowSpacing: root.sp(5)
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
                color: root.accent
                font.bold: true
                font.pixelSize: root.fs(Style.font.bodySmall)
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
                text: modelData === "help.none" ? "" : strings.t(modelData)
                elide: Text.ElideRight
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
            }
          }
          PlainText {
            text: strings.t("help.keys")
            color: root.dim
            font.pixelSize: root.fs(Style.font.caption)
          }
        }
      }

      // The Commands tab: the user's own notes on the commands they have,
      // read from a markdown file and drawn as plain text.
      Flickable {
        id: docScroll
        visible: body.onCommands
        anchors.top: head.bottom
        anchors.topMargin: body.gap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.bottomMargin: body.gap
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
          if (event.key === Qt.Key_Escape || event.key === Qt.Key_F1) root.showTab("projects")
          else if (event.key === Qt.Key_Down) scrollBy(root.sp(40))
          else if (event.key === Qt.Key_Up) scrollBy(-root.sp(40))
          else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Space) scrollBy(height * 0.9)
          else if (event.key === Qt.Key_PageUp) scrollBy(-height * 0.9)
          else if (event.key === Qt.Key_Home) contentY = 0
          else if (event.key === Qt.Key_End) scrollBy(contentHeight)
          else if (event.key === Qt.Key_E && (event.modifiers & Qt.ControlModifier)) root.editDoc()
          else return
          event.accepted = true
        }

        Column {
          id: docColumn
          width: Math.min(docScroll.width, root.sp(1100))
          spacing: root.sp(4)

          PlainText {
            visible: root.docLines.length === 0
            width: parent.width
            topPadding: root.sp(24)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: strings.t("commands.empty").arg(root.shownDocFile)
            color: root.dim
          }

          Repeater {
            model: root.docLines

            delegate: Item {
              id: docLine
              required property var modelData
              readonly property string kind: modelData.kind
              readonly property bool isItem: kind === "item"
              width: docColumn.width
              implicitHeight: kind === "gap" ? root.sp(8)
                : Math.max(docTerm.visible ? docTerm.implicitHeight : 0, docBody.implicitHeight)
                  + (kind === "code" ? 0 : kind === "title" || kind === "heading" ? root.sp(8) : root.sp(2))

              // A fenced block reads as one slab.
              Rectangle {
                visible: docLine.kind === "code"
                anchors.fill: parent
                anchors.topMargin: -docColumn.spacing
                color: Qt.alpha(root.foreground, 0.07)
              }
              PlainText {
                id: docTerm
                visible: docLine.isItem
                x: root.sp(6)
                width: docLine.modelData.term !== "" ? Math.max(implicitWidth, root.sp(190)) : implicitWidth
                text: docLine.modelData.term !== "" ? docLine.modelData.term : "\u2022"
                color: docLine.modelData.term !== "" ? root.accent : root.dim
                font.bold: docLine.modelData.term !== ""
              }
              PlainText {
                id: docBody
                x: docLine.isItem ? docTerm.x + docTerm.width + root.sp(12) : docLine.kind === "code" ? root.sp(12) : 0
                width: parent.width - x
                wrapMode: docLine.kind === "code" ? Text.NoWrap : Text.Wrap
                elide: docLine.kind === "code" ? Text.ElideRight : Text.ElideNone
                text: docLine.modelData.text
                color: docLine.kind === "title" ? root.accent : docLine.kind === "code" ? root.green : root.foreground
                font.bold: docLine.kind === "title" || docLine.kind === "heading"
                font.pixelSize: root.fs(docLine.kind === "title" ? Style.font.title
                  : docLine.kind === "heading" ? Style.font.subtitle : Style.font.body)
              }
            }
          }
        }
      }

      // What the pointer or the keyboard is on; the keys when on nothing.
      Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.sp(20)
        clip: true

        // What the git glyph on each row means, with how many there are.
        Row {
          id: legend
          visible: !root.focused && !body.onCommands
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: root.sp(14)
          Repeater {
            model: [
              { state: "remote", n: root.totals.gitRemote },
              { state: "local", n: root.totals.gitLocal },
              { state: "none", n: root.totals.gitNone }
            ]
            delegate: Row {
              required property var modelData
              spacing: root.sp(4)
              PlainText {
                text: root.gitGlyphs[modelData.state]
                color: root.gitColor(modelData.state)
                font.pixelSize: root.fs(Style.font.bodySmall)
              }
              PlainText {
                text: strings.t("legend.item").arg(root.gitLabel(modelData.state)).arg(root.fmt(modelData.n))
                color: root.dim
                font.pixelSize: root.fs(Style.font.caption)
              }
            }
          }
        }

        PlainText {
          visible: body.onCommands
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width
          text: strings.t("hint.commands")
          color: root.dim
          font.pixelSize: root.fs(Style.font.caption)
          elide: Text.ElideRight
        }

        PlainText {
          visible: !root.focused && !body.onCommands
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - legend.width - root.sp(16)
          text: root.remote ? strings.t("hint.remote") : root.machineList.length > 0 ? strings.t("hint.machines") : strings.t("hint")
          color: root.dim
          font.pixelSize: root.fs(Style.font.caption)
          elide: Text.ElideRight
        }

        Row {
          visible: !!root.focused && !body.onCommands
          anchors.verticalCenter: parent.verticalCenter
          spacing: root.sp(14)
          readonly property var p: root.focused || ({})

          PlainText {
            text: parent.p.path || ""
            font.pixelSize: root.fs(Style.font.bodySmall)
            font.bold: true
          }
          PlainText {
            text: strings.t("detail.worked").arg(root.dateText(parent.p.activity))
            color: root.heatColor(Model.heat(root.now, parent.p.activity))
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            visible: !!parent.p.git && parent.p.branch !== ""
            text: "\u{F062C} " + (parent.p.branch || "")
            color: root.dim
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            text: root.gitLabel(parent.p.gitState)
            color: root.gitColor(parent.p.gitState)
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            visible: !!parent.p.git
            text: parent.p.dirty > 0 ? strings.tn("detail.changes", parent.p.dirty).arg(root.fmt(parent.p.dirty))
              : parent.p.dirty < 0 ? strings.t("detail.unknown") : strings.t("detail.clean")
            color: parent.p.dirty !== 0 ? root.yellow : root.dim
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            visible: !!parent.p.git
            text: parent.p.toPush > 0 ? strings.tn("detail.ahead", parent.p.toPush).arg(root.fmt(parent.p.toPush))
              : parent.p.ahead < 0 && parent.p.gitState === "remote" ? strings.t("detail.noUpstream") : ""
            color: parent.p.toPush > 0 ? root.blue : root.dim
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            visible: !!parent.p.check
            text: root.checkLabel(parent.p)
            color: root.checkColor(parent.p.check)
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            visible: parent.p.behind > 0
            text: strings.tn("detail.behind", parent.p.behind || 0).arg(root.fmt(parent.p.behind || 0))
            color: root.magenta
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            text: root.sizeLabel(parent.p.sizeKb)
            color: root.dim
            font.pixelSize: root.fs(Style.font.bodySmall)
          }
          PlainText {
            text: root.remote ? strings.t("hint.mouse.remote") : strings.t("hint.mouse")
            color: root.dim
            font.pixelSize: root.fs(Style.font.caption)
            anchors.verticalCenter: parent.verticalCenter
          }
        }
      }
    }
  }
}
