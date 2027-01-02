import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "panel"

// Projects: a control center for ~/Projects/<group>/<project>.
//
// The bar icon opens a panel with one column per group, its projects sorted
// by name. Each row shows what kind of project it is, its
// branch, uncommitted and unpushed work, when it was last worked on and its
// size. Typing filters; the tiles at the top narrow to projects active this
// week, with uncommitted changes, or with commits to push.
//
// bin/projects-scan reads the folders and git; Model.js makes sense of its
// output. This file holds the settings, the state and what the panel can
// do; the files in panel/ draw it, each reaching back here through its
// `ctl`. Nothing runs while the panel is closed.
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
  // moveCommand: a program of your own to move projects with, run as
  // `<program> <group>/<project> <from-machine> <to-machine>`. bin/project-move
  // when empty, which also takes care of what a project has installed.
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
  readonly property bool customMover: moveProgram !== ""
  readonly property bool canMove: localName !== "" && machineList.length > 0
  readonly property string mover: Qt.resolvedUrl("bin/project-move").toString().replace(/^file:\/\//, "")
  readonly property string partsFinder: Qt.resolvedUrl("bin/project-parts").toString().replace(/^file:\/\//, "")
  // sort: the order the panel opens in: "name", "recent" or "size".
  readonly property string defaultSort: Model.sortSetting(setting("sort", "name"))
  // zoom: scales the panel's text and spacing; 1 is the shell's own size.
  readonly property real zoom: Math.max(0.8, Math.min(2, Number(setting("zoom", 1.3)) || 1.3))
  readonly property int columnWidth: root.sp(530)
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
  readonly property string terminalOpener: Qt.resolvedUrl("bin/open-terminal").toString().replace(/^file:\/\//, "")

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
  readonly property var shown: Model.view(groups, { filter: filter, flag: flag, sort: sort, now: now, pinned: pinned,
    parts: remote ? null : partsInfo.byPath, away: remote ? null : awayInfo })
  property int cursor: -1
  // The project the cursor is on, so it stays there when the rows change.
  property string cursorPath: ""
  function noteCursor() { cursorPath = cursor >= 0 && cursor < shown.flat.length ? shown.flat[cursor].path : "" }
  onCursorChanged: noteCursor()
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
    // The cursor stays on its project, or goes with one that was just pinned
    // or unpinned; on none when that project is no longer shown, so a key
    // never acts on another that took its row.
    var path = followPath !== "" ? followPath : cursorPath
    if (path !== "") cursor = Model.rowOf(shown.flat, path)
    // Put on a row before there were any (a filter typed while the projects
    // are still being read): it waits for that row's project.
    noteCursor()
  }

  // ---- what is installed here, which machines answer, and where the
  // projects moved off this one are. Read beside each scan.
  property string partsText: ""
  readonly property var partsInfo: Model.parts(partsText)
  property string awayText: ""
  readonly property var awayInfo: Model.away(awayText)
  function look() {
    if (!partsProc.running) partsProc.running = true
    if (machineList.length > 0 && !awayProc.running) awayProc.running = true
  }
  Process {
    id: partsProc
    command: ["python3", "-I", root.partsFinder, "list", root.projectsRoot]
    stdout: StdioCollector { id: partsOut; waitForEnd: true }
    onExited: root.partsText = partsOut.text
  }
  Process {
    id: awayProc
    command: [root.cli, "away", root.projectsRoot, root.remoteRoot].concat(root.machineList)
    stdout: StdioCollector { id: awayOut; waitForEnd: true }
    onExited: root.awayText = awayOut.text
  }
  // The parts being read in the panel: { path, items }, path "" for leftovers.
  property var partsShown: null
  function showParts(path, items) { partsShown = { path: path, items: items } }
  function partsColor(state) { return state === "failed" ? orange : state === "running" || state === "on" ? green : soft }
  function partLabel(p) {
    var name = strings.t("part." + p.type) + " " + p.name
    return p.state !== "" ? strings.t("part.with").arg(name).arg(strings.t("part.state." + p.state)) : name
  }
  // What the icon under the pointer does.
  property string tip: ""

  // ---- about
  property string version: ""
  readonly property string homePage: "https://github.com/herremig/omarchy-projects"
  readonly property string installCommand: "omarchy plugin add " + homePage + " --enable"
  function copyInstall() { Quickshell.execDetached(["wl-copy", "--", root.installCommand]) }
  function openHome() { Quickshell.execDetached(["xdg-open", root.homePage]); root.close() }
  FileView {
    path: Qt.resolvedUrl("manifest.json").toString().replace(/^file:\/\//, "")
    printErrors: false
    onLoaded: root.version = Model.version(text())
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
  // For the panel's files (panel/), which reach the strings and the
  // panel's body through the widget.
  readonly property var tr: strings
  readonly property var body: panel.loadedContent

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

  function dayText(then) {
    return new Date(then * 1000).toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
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
    root.look()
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
      root.partsShown = null
      root.tip = ""
    }
  }

  // ---------------------------------------------------------------- check output

  // The project whose check output is being read in the panel, and the text.
  property var checkProject: null
  property string checkOutput: ""
  readonly property bool checkReading: checkReadProc.running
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
    // One on another machine is not opened from here: bring it back first.
    if (root.remote) return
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
    else Quickshell.execDetached([root.terminalOpener, dir])  // see bin/open-terminal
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
    names[Qt.Key_B] = "B"; names[Qt.Key_M] = "M"; names[Qt.Key_1] = "1"; names[Qt.Key_2] = "2"; names[Qt.Key_3] = "3"
    names[Qt.Key_N] = "N"; names[Qt.Key_O] = "O"; names[Qt.Key_P] = "P"; names[Qt.Key_R] = "R"
    return names
  }
  // The action a key press asks for (see Model.keyAction), "" when none.
  function keyAction(event, filterEmpty) {
    // Left and Right swap where the columns run right to left.
    var name = root.keyNames[Util.readingKey(event)] || ""
    var mode = root.helping || root.partsShown ? "help" : root.moving ? "move" : root.checkProject ? "check" : root.pendingMove ? "confirm" : "list"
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
  // A move waiting for a yes: { path, from, to }, machines as "" or a host,
  // `to` null until one is picked. An archive has archiveKey for `to`.
  property var pendingMove: null
  readonly property bool moving: pendingMove !== null && pendingMove.to !== archiveKey
  // What bin/project-move says about the project, and the choices made.
  property var movePlan: null
  property string movePlanError: ""
  property string moveParts: ""
  property bool moveNoBuild: false
  readonly property bool moveReady: moving && pendingMove.to !== null
    && (pendingMove.to === "" || awayInfo.hosts[pendingMove.to] !== "down")
    && (customMover || (movePlan !== null && (moveParts !== "" || !Model.asksParts(movePlan))))
  property string planFor: ""
  function readPlan() {
    if (planProc.running || !moving || customMover) return
    planFor = pendingMove.from + "\t" + pendingMove.path
    planProc.command = [mover, "plan", projectsRoot, remoteRoot, pendingMove.path, pendingMove.from]
    planProc.running = true
  }
  Process {
    id: planProc
    stdout: StdioCollector { id: planOut; waitForEnd: true }
    stderr: StdioCollector { id: planErr; waitForEnd: true }
    onExited: function(code) {
      if (!root.moving) return
      // The card was closed and opened on another project meanwhile.
      if (root.planFor !== root.pendingMove.from + "\t" + root.pendingMove.path) { Qt.callLater(root.readPlan); return }
      root.movePlan = code === 0 ? Model.movePlan(planOut.text) : null
      if (!root.movePlan) root.movePlanError = Model.checkText(planErr.text).split("\n").pop().slice(0, 200) || String(code)
    }
  }
  function pickTarget(key) {
    if (moving) pendingMove = { path: pendingMove.path, from: pendingMove.from, to: key }
  }
  function cycleTarget(direction) {
    if (!moving || pendingMove.from !== "") return
    var up = machineList.filter(function(m) { return root.awayInfo.hosts[m] !== "down" })
    if (up.length === 0) return
    var at = up.indexOf(pendingMove.to)
    pickTarget(up[at < 0 ? (direction > 0 ? 0 : up.length - 1) : (at + direction + up.length) % up.length])
  }

  function machineLabel(key) {
    return key === root.archiveKey ? strings.t("archive.label") : key === "" ? (root.localName !== "" ? root.localName : strings.t("machine.local")) : key
  }

  function dragMove(project, point) {
    root.dragProject = project
    root.dragPos = point
    var over = panel.loadedContent ? panel.loadedContent.machineAt(point) : null
    root.dropTarget = over === null ? null
      : over === root.archiveKey ? (root.canArchive && !root.remote ? over : null)
      : root.canMove && Model.canMove(root.machine, over) && root.awayInfo.hosts[over] !== "down" ? over : null
  }

  function dragEnd() {
    if (root.dragProject && root.dropTarget === root.archiveKey) root.askArchive(root.dragProject.path)
    else if (root.dragProject && root.dropTarget !== null)
      root.askMove(root.dragProject.path, root.machine, root.dropTarget)
    root.dragProject = null
    root.dropTarget = null
  }

  // `to` null asks which machine.
  function askMove(path, from, to) {
    if (!root.canMove || !Model.movable(path) || (to === null ? from !== "" : !Model.canMove(from, to))) return false
    if (to && root.machineList.indexOf(to) === -1) return false
    if (from !== "" && root.machineList.indexOf(from) === -1) return false
    root.movePlan = null
    root.movePlanError = ""
    root.moveParts = ""
    root.moveNoBuild = false
    root.pendingMove = { path: path, from: from, to: to }
    root.readPlan()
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
    if (!m || (root.moving && !root.moveReady)) return
    root.pendingMove = null
    var args = m.to === root.archiveKey
      ? Model.archiveArgs(root.archiver, root.projectsRoot, m.path, root.archiveRoot,
        { ok: strings.t("archive.done"), failed: strings.t("archive.failed"), key: strings.t("move.key") })
      : root.customMover ? Model.moveArgs(root.moveProgram, m.path, m.from, m.to, root.localName,
        { ok: strings.t("move.done"), failed: strings.t("move.failed"), key: strings.t("move.key") })
      : Model.projectMoveArgs(root.mover, root.projectsRoot, root.remoteRoot,
        { path: m.path, from: m.from, to: m.to, parts: root.moveParts || "leave", nobuild: root.moveNoBuild,
          busy: root.movePlan.busy.length > 0 }, root.localName,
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
    // `omarchy-shell herremig.projects move work/api macbook`; an empty name
    // asks which. Opens the panel on its choices; nothing moves until they
    // are confirmed there.
    function move(path: string, to: string): string {
      var target = to === root.localName ? "" : to === "" && !root.remote ? null : to
      if (!root.canMove) return "no other machines set"
      if (!root.askMove(path, root.machine, target)) return "cannot move that"
      root.open()
      return "ok"
    }
    // Ask to bring a project back from another machine to this one:
    // `omarchy-shell herremig.projects bring work/api laptop`.
    function bring(path: string, from: string): string {
      if (!root.canMove) return "no other machines set"
      if (!root.askMove(path, from, "")) return "cannot bring that back"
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

    content: PanelBody { ctl: root }
  }
}
