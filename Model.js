.pragma library

// Pure rules for the Projects widget, tested in tests/. Everything that comes
// from bin/projects-scan is folder names and git output: untrusted, so it is
// validated and bounded here before the panel draws or opens it.

var MAX_GROUPS = 40
var MAX_PROJECTS = 400
var MAX_NAME = 120
var MAX_INPUT = 1 << 20
var MAX_MACHINES = 8

var KINDS = ["dotnet", "rust", "go", "terraform", "azure", "python", "typescript", "node", "ruby",
  "docker", "notebook", "qml", "web", "shell", "docs", "folder"]
var SORTS = ["name", "recent", "size"]
var CHECKS = ["ok", "findings", "failed"]
var FLAGS = ["all", "week", "dirty", "unpushed"]
var THEME_COLORS = ["green", "red", "yellow", "blue", "cyan", "magenta", "orange"]

var DAY = 86400

// A folder name we are willing to show and open: one path segment, not
// hidden, no control characters, bounded length.
function validName(name) {
  if (typeof name !== "string" || name.length === 0 || name.length > MAX_NAME) return false
  if (name.charAt(0) === ".") return false
  return !/[\/\x00-\x1f\x7f]/.test(name)
}

function count(text, min) {
  if (!/^-?\d{1,15}$/.test(String(text))) return min
  return Math.max(min, parseInt(text, 10))
}

function cleanBranch(text) {
  return String(text || "").replace(/[\x00-\x1f\x7f]/g, "").slice(0, 80)
}

function byName(a, b) {
  var x = a.name.toLowerCase(), y = b.name.toLowerCase()
  return x < y ? -1 : x > y ? 1 : a.name < b.name ? -1 : a.name > b.name ? 1 : 0
}

// Parse the scanner's lines (see bin/projects-scan). Returns
// [{ name, projects: [{ group, name, path, activity, git, branch, dirty,
// ahead, behind, toPush, kind, readme, page, gitState, sizeKb, check, findings }], moved: [{ name, to }] }] with groups in
// name order. sizeKb is -1 until an S line gives it; a later S line for the
// same project wins. toPush is the commits a U line or the upstream count
// says no remote has. check is "" until a C line gives "ok", "findings" or
// "failed", with how many findings. `moved` are the
// <project>.moved-to-<machine> notes: { name, to, at }.
function parse(output) {
  var lines = String(output || "").slice(0, MAX_INPUT).split("\n")
  var byGroup = {}
  var byPath = {}
  var groups = []
  var total = 0

  function group(name) {
    var key = "g:" + name
    if (!byGroup[key]) {
      if (groups.length >= MAX_GROUPS) return null
      byGroup[key] = { name: name, projects: [], moved: [] }
      groups.push(byGroup[key])
    }
    return byGroup[key]
  }

  var sizes = [], checks = [], unpushed = []
  for (var i = 0; i < lines.length; i++) {
    var f = lines[i].split("\t")
    if (f[0] === "G" && f.length === 2) {
      if (validName(f[1])) group(f[1])
    } else if (f[0] === "P" && f.length >= 10 && f.length <= 13) {
      if (!validName(f[1]) || !validName(f[2]) || total >= MAX_PROJECTS) continue
      var path = f[1] + "/" + f[2]
      if (byPath["p:" + path]) continue
      var g = group(f[1])
      if (!g) continue
      var p = {
        group: f[1], name: f[2], path: path,
        activity: count(f[3], 0),
        git: f[4] === "1",
        branch: cleanBranch(f[5]),
        // -1: git status did not answer, so the changes are not known.
        dirty: count(f[6], -1),
        ahead: count(f[7], -1),
        behind: count(f[8], -1),
        kind: KINDS.indexOf(f[9]) !== -1 ? f[9] : "folder",
        // Only ever a file named README.md, in whatever case: it is opened.
        readme: /^readme\.md$/i.test(f[10] || "") ? f[10] : "",
        // Only ever index.html at the project's top: it is opened too.
        page: f[12] === "index.html" ? f[12] : "",
        // "remote": a git repository with a remote; "local": one without;
        // "none": not a repository. Scans from before this was reported
        // only know a remote through the branch's upstream.
        gitState: f[4] !== "1" ? "none" : (f.length >= 12 ? f[11] === "1" : count(f[7], -1) >= 0) ? "remote" : "local",
        toPush: 0,
        sizeKb: -1,
        check: "",
        findings: 0
      }
      // Commits to push: ahead of the upstream, until a U line says more.
      // A repository without a remote has nowhere to push to; its git state
      // says that instead.
      if (p.gitState === "remote") p.toPush = Math.max(0, p.ahead)
      byPath["p:" + path] = p
      g.projects.push(p)
      total++
    } else if (f[0] === "M" && (f.length === 4 || f.length === 5)) {
      if (!validName(f[1]) || !validName(f[2]) || !validHost(f[3])) continue
      var mg = group(f[1])
      if (mg && mg.moved.length < MAX_PROJECTS) mg.moved.push({ name: f[2], to: f[3], at: count(f[4], 0) })
    } else if (f[0] === "S" && f.length === 3) {
      sizes.push(f)
    } else if (f[0] === "C" && f.length === 4) {
      checks.push(f)
    } else if (f[0] === "U" && f.length === 3) {
      unpushed.push(f)
    }
  }
  // Commits no remote has, on any branch: one that was never pushed has no
  // upstream to be ahead of, and the branch checked out is not the only one.
  for (var u = 0; u < unpushed.length; u++) {
    var repo = byPath["p:" + unpushed[u][1]]
    if (repo && repo.gitState === "remote") repo.toPush = Math.max(repo.toPush, count(unpushed[u][2], 0))
  }
  for (var c = 0; c < checks.length; c++) {
    var checked = byPath["p:" + checks[c][1]]
    if (!checked || CHECKS.indexOf(checks[c][2]) === -1) continue
    checked.check = checks[c][2]
    checked.findings = Math.min(count(checks[c][3], 0), 9999)
  }
  for (var s = 0; s < sizes.length; s++) {
    var target = byPath["p:" + sizes[s][1]]
    if (target) target.sizeKb = count(sizes[s][2], -1)
  }

  groups.sort(byName)
  for (var m = 0; m < groups.length; m++) {
    // A note beside the project itself is out of date: it is here.
    groups[m].moved = groups[m].moved.filter(function(n) { return !byPath["p:" + groups[m].name + "/" + n.name] })
    groups[m].moved.sort(byName)
  }
  return groups
}

// When the scan was made, and whether its host could not be reached and what
// ssh said about it (what was parsed is then the last scan that worked).
function info(output) {
  var lines = String(output || "").slice(0, MAX_INPUT).split("\n")
  var out = { scannedAt: 0, offline: false, reason: "" }
  for (var i = 0; i < lines.length; i++) {
    if (lines[i] === "X" || lines[i].indexOf("X\t") === 0) {
      out.offline = true
      out.reason = lines[i].slice(2).replace(/[\x00-\x1f\x7f]/g, " ").trim().slice(0, 160)
    }
    else if (lines[i].indexOf("T\t") === 0) out.scannedAt = count(lines[i].slice(2), 0)
  }
  return out
}

// A host name fit for ssh's command line: nothing that reads as an option.
function validHost(host) {
  return typeof host === "string" && /^[A-Za-z0-9][A-Za-z0-9._-]{0,252}$/.test(host)
}

// The `machines` setting as a list of valid, distinct host names.
function machines(value) {
  var out = []
  if (typeof value === "string") value = value.split(/[\s,]+/)
  if (!Array.isArray(value)) return out
  for (var i = 0; i < value.length && out.length < MAX_MACHINES; i++) {
    var h = String(value[i] || "").trim()
    if (validHost(h) && out.indexOf(h) === -1) out.push(h)
  }
  return out
}

// A path as it is shown: ~ for the home folder at its start.
function tilde(path, home) {
  var p = String(path || ""), h = String(home || "").replace(/\/+$/, "")
  if (h === "") return p
  return p === h ? "~" : p.indexOf(h + "/") === 0 ? "~" + p.slice(h.length) : p
}

// Totals over every project, whatever is filtered.
function stats(groups, now) {
  var out = { projects: 0, week: 0, dirty: 0, unpushed: 0, sizeKb: 0, sized: 0, gitRemote: 0, gitLocal: 0, gitNone: 0 }
  for (var i = 0; i < groups.length; i++) {
    for (var j = 0; j < groups[i].projects.length; j++) {
      var p = groups[i].projects[j]
      out.projects++
      if (matchesFlag(p, "week", now)) out.week++
      if (matchesFlag(p, "dirty", now)) out.dirty++
      if (matchesFlag(p, "unpushed", now)) out.unpushed++
      if (p.gitState === "remote") out.gitRemote++
      else if (p.gitState === "local") out.gitLocal++
      else out.gitNone++
      if (p.sizeKb >= 0) { out.sizeKb += p.sizeKb; out.sized++ }
    }
  }
  return out
}

function matchesFlag(p, flag, now) {
  if (flag === "week") return p.activity > 0 && now - p.activity < 7 * DAY
  // Unknown counts with the uncommitted: it is not known to be clean.
  if (flag === "dirty") return p.dirty !== 0
  if (flag === "unpushed") return p.toPush > 0
  return true
}

// ---- pinned projects

var MAX_PINS = 200

// The pins file (see bin/project-pin) as the set of paths pinned on one
// machine, "" being this one: { "<group>/<project>": true }.
function pins(text, machine) {
  var out = {}
  var lines = String(text || "").slice(0, 65536).split("\n")
  var n = 0
  for (var i = 0; i < lines.length && n < MAX_PINS; i++) {
    var f = lines[i].split("\t")
    if (f.length !== 2 || f[0] !== String(machine || "")) continue
    var parts = f[1].split("/")
    if (parts.length !== 2 || !validName(parts[0]) || !validName(parts[1])) continue
    out["p:" + f[1]] = true
    n++
  }
  return out
}

// Every word of the filter must appear somewhere in the project's group,
// name, branch or kind, without regard to case.
function matchesFilter(p, words) {
  // git-remote, git-local and no-git can be typed to find projects by that.
  var state = p.gitState === "remote" ? "git-remote" : p.gitState === "local" ? "git-local" : p.gitState === "none" ? "no-git" : ""
  // check-ok, check-findings and check-failed too.
  if (p.check) state += " check-" + p.check
  // And pinned, installed and away.
  if (p.pinned) state += " pinned"
  if (p.parts && p.parts.length > 0) state += " installed"
  if (p.away) state += " away"
  var hay = (p.path + " " + p.branch + " " + p.kind + " " + state).toLowerCase()
  for (var i = 0; i < words.length; i++) if (hay.indexOf(words[i]) === -1) return false
  return true
}

// A branch worth showing: not the usual main one.
function sideBranch(p) {
  return !!p.git && p.branch !== "" && p.branch !== "main" && p.branch !== "master"
}

// The `root` setting: an absolute path or one under ~/, without its
// trailing slashes. Empty when unfit.
function rootPath(value, home) {
  var r = String(value || "").trim()
  if (r.indexOf("~/") === 0 && home) r = home + r.slice(1)
  r = r.replace(/\/+$/, "")
  return r.charAt(0) === "/" && r.length <= 1024 && !/[\x00-\x1f\x7f]/.test(r) ? r : ""
}

// The `remoteRoot` setting: ~, a path under ~/ or an absolute one. Empty
// when unfit.
function remoteRootPath(value) {
  var r = String(value || "").trim().replace(/\/+$/, "")
  return (r === "~" || r.indexOf("~/") === 0 || r.charAt(0) === "/") && r.length <= 1024 && !/[\x00-\x1f\x7f]/.test(r) ? r : ""
}

// Which settings hold something the panel cannot use and so ignores, by
// key, for saying so: a setting left empty is not a problem. `raw` is the
// settings as they were given.
function settingProblems(raw, home) {
  raw = raw || {}
  var out = []
  function given(key) {
    var v = raw[key]
    return v !== undefined && v !== null && String(v).trim() !== ""
  }
  if (given("root") && rootPath(raw.root, home) === "") out.push("root")
  if (given("remoteRoot") && remoteRootPath(raw.remoteRoot) === "") out.push("remoteRoot")
  if (given("sort") && SORTS.indexOf(String(raw.sort).trim().toLowerCase()) === -1) out.push("sort")
  if (given("zoom") && !(Number(raw.zoom) >= 0.8 && Number(raw.zoom) <= 2)) out.push("zoom")
  if (given("machines")) {
    var listed = typeof raw.machines === "string" ? raw.machines.split(/[\s,]+/).filter(function(w) { return w !== "" })
      : Array.isArray(raw.machines) ? raw.machines : [null]
    if (machines(raw.machines).length !== listed.length) out.push("machines")
  }
  if (given("moveCommand") && moveProgram(raw.moveCommand, home) === "") out.push("moveCommand")
  if (given("checkCommand") && checkCommand(raw.checkCommand, home).length === 0) out.push("checkCommand")
  if (given("createCommand") && checkCommand(raw.createCommand, home).length === 0) out.push("createCommand")
  if (given("archiveRoot") && archiveRoot(raw.archiveRoot, home) === "") out.push("archiveRoot")
  if (given("commands")) {
    var c = String(raw.commands).trim()
    if (c.indexOf("~/") !== 0 && c.charAt(0) !== "/") out.push("commands")
  }
  return out
}

// Whether the scanner said the check program is not installed (an E line).
function checkMissing(output) {
  return /(^|\n)E\tcheck-missing(\n|$)/.test(String(output || "").slice(0, MAX_INPUT))
}

// The `sort` setting: the order the panel opens in. By name when unfit.
function sortSetting(value) {
  var v = String(value || "").trim().toLowerCase()
  return SORTS.indexOf(v) !== -1 ? v : "name"
}

// Pinned projects first, whatever the order of the rest.
function sorter(sort) {
  var order = sort === "name" ? byName
    : sort === "size" ? function(a, b) { return b.sizeKb - a.sizeKb || byName(a, b) }
    : function(a, b) { return b.activity - a.activity || byName(a, b) }
  return function(a, b) { return (b.pinned ? 1 : 0) - (a.pinned ? 1 : 0) || order(a, b) }
}

// What the panel draws: the groups with their projects filtered and sorted,
// each project carrying `flat`, its place in keyboard order, and `pinned`
// (from opts.pinned, what pins() made of the pins file). A group left
// with nothing is dropped while a filter or flag is on.
function view(groups, opts) {
  opts = opts || {}
  var words = String(opts.filter || "").toLowerCase().split(/\s+/).filter(function(w) { return w.length > 0 })
  var flag = FLAGS.indexOf(opts.flag) !== -1 ? opts.flag : "all"
  var sort = SORTS.indexOf(opts.sort) !== -1 ? opts.sort : "name"
  var now = Number(opts.now) || 0
  var pinned = opts.pinned || {}
  var parts = opts.parts || {}
  var narrowed = words.length > 0 || flag !== "all"
  // cols: which optional details any shown project has, so the panel keeps
  // a column for each of those and every row lines up.
  var out = { groups: [], flat: [], cols: { readme: false, page: false, check: false, parts: false, branch: false, dirty: false, ahead: false, behind: false } }

  for (var i = 0; i < groups.length; i++) {
    var kept = []
    var sizeKb = 0, latest = 0
    for (var j = 0; j < groups[i].projects.length; j++) {
      var p = groups[i].projects[j]
      var copy = {}
      for (var k in p) copy[k] = p[k]
      copy.pinned = pinned["p:" + p.path] === true
      copy.parts = parts["p:" + p.path] || []
      if (!matchesFlag(copy, flag, now) || !matchesFilter(copy, words)) continue
      kept.push(copy)
      if (p.readme) out.cols.readme = true
      if (p.page) out.cols.page = true
      if (p.check) out.cols.check = true
      if (copy.parts.length > 0) out.cols.parts = true
      if (sideBranch(p)) out.cols.branch = true
      if (p.dirty !== 0) out.cols.dirty = true
      if (p.toPush > 0) out.cols.ahead = true
      if (p.behind > 0) out.cols.behind = true
      if (p.sizeKb > 0) sizeKb += p.sizeKb
      if (p.activity > latest) latest = p.activity
    }
    var moved = []
    var notes = groups[i].moved || []
    for (var q = 0; q < notes.length; q++) {
      var note = awayNote(groups[i].name, notes[q], opts.away)
      if (flag === "all" && matchesFilter({ path: note.path, branch: note.on, kind: "", away: true }, words)) moved.push(note)
    }
    if (kept.length === 0 && moved.length === 0 && narrowed) continue
    kept.sort(sorter(sort))
    for (var n = 0; n < kept.length; n++) {
      kept[n].flat = out.flat.length
      out.flat.push(kept[n])
    }
    out.groups.push({ name: groups[i].name, projects: kept, moved: moved, sizeKb: sizeKb, latest: latest, first: kept.length ? kept[0].flat : -1 })
  }
  return out
}

// ---- what is installed, and what is on another machine

var PARTS = ["job", "plugin", "command", "app"]
var PART_STATES = ["failed", "running", "on", "off"]

function part(type, state, name, hand) {
  if (PARTS.indexOf(type) === -1 || typeof name !== "string" || name === "") return null
  return { type: type, state: PART_STATES.indexOf(state) !== -1 ? state : "",
    name: name.replace(/[\x00-\x1f\x7f]/g, "").slice(0, MAX_NAME), hand: !!hand }
}

// What `project-parts list` printed: `byPath` is each project's parts,
// { "p:<group>/<project>": [{ type, state, name, hand }] }, and `left` the
// parts whose project is not on this machine, each with its `path`.
function parts(output) {
  var out = { byPath: {}, left: [] }
  var lines = String(output || "").slice(0, MAX_INPUT).split("\n")
  for (var i = 0; i < lines.length; i++) {
    var f = lines[i].split("\t")
    if (!(f[0] === "I" && f.length === 6) && !(f[0] === "O" && f.length === 5)) continue
    var found = part(f[2], f[3], f[4], f[5] === "1")
    if (!found || !movable(f[1])) continue
    if (f[0] === "O") {
      found.path = f[1]
      if (out.left.length < 100) out.left.push(found)
    } else {
      var list = out.byPath["p:" + f[1]] || (out.byPath["p:" + f[1]] = [])
      if (list.length < 50) list.push(found)
    }
  }
  return out
}

// The one state to show for a project's parts: the one most worth knowing.
function partsState(list) {
  for (var s = 0; s < PART_STATES.length; s++)
    for (var i = 0; i < (list || []).length; i++) if (list[i].state === PART_STATES[s]) return PART_STATES[s]
  return ""
}

// What `projects-scan away` printed: `hosts` says which machines answered,
// { host: "up" | "down" }, and `where` the machine each moved project is on,
// { "p:<path>": { on, state } } with state "here", "gone" or "unknown".
function away(output) {
  var out = { hosts: {}, where: {} }
  var lines = String(output || "").slice(0, MAX_INPUT).split("\n")
  for (var i = 0; i < lines.length; i++) {
    var f = lines[i].split("\t")
    if (f[0] === "H" && f.length === 3 && validHost(f[1])) out.hosts[f[1]] = f[2] === "up" ? "up" : "down"
    else if (f[0] === "W" && f.length === 4 && validHost(f[2]))
      out.where["p:" + f[1]] = { on: f[2], state: f[3] === "here" || f[3] === "gone" ? f[3] : "unknown" }
  }
  return out
}

// A moved note with where the project is now, as far as is known.
function awayNote(group, note, known) {
  var path = group + "/" + note.name
  var w = known && known.where ? known.where["p:" + path] : null
  return { name: note.name, path: path, to: note.to, at: note.at || 0, on: w ? w.on : note.to, state: w ? w.state : "unknown" }
}

// Whether a project that is away can be brought back: it is on a machine
// this one lists, which has not failed to answer and has not lost it.
function canBring(note, hosts, known) {
  return !!note && movable(note.path) && note.state !== "gone" && (hosts || []).indexOf(note.on) !== -1
    && !(known && known.hosts && known.hosts[note.on] === "down")
}

// How long ago, as a count and a unit the panel has a string for.
function age(now, then) {
  if (!(then > 0)) return { unit: "never", n: 0 }
  var s = Math.max(0, now - then)
  if (s < 60) return { unit: "now", n: 0 }
  if (s < 3600) return { unit: "m", n: Math.floor(s / 60) }
  if (s < DAY) return { unit: "h", n: Math.floor(s / 3600) }
  if (s < 14 * DAY) return { unit: "d", n: Math.floor(s / DAY) }
  if (s < 9 * 7 * DAY) return { unit: "w", n: Math.floor(s / (7 * DAY)) }
  if (s < 730 * DAY) return { unit: "mo", n: Math.floor(s / (30.44 * DAY)) }
  return { unit: "y", n: Math.floor(s / (365.25 * DAY)) }
}

// How fresh: worked on today, this week, this month, or longer ago.
function heat(now, then) {
  if (!(then > 0)) return "cold"
  var s = now - then
  return s < DAY ? "hot" : s < 7 * DAY ? "warm" : s < 30 * DAY ? "mild" : "cold"
}

function size(kb) {
  if (!(kb >= 0)) return null
  var units = ["KB", "MB", "GB", "TB"]
  var v = kb, u = 0
  while (v >= 1024 && u < units.length - 1) { v /= 1024; u++ }
  return { value: v, decimals: u > 0 && v < 10 ? 1 : 0, unit: units[u] }
}

function parseThemeColors(text) {
  var out = {}
  var lines = String(text || "").slice(0, 65536).split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = /^\s*([a-z_]+)\s*=\s*"(#[0-9A-Fa-f]{6})"\s*$/.exec(lines[i])
    if (m && THEME_COLORS.indexOf(m[1]) !== -1) out[m[1]] = m[2]
  }
  return out
}

// ---- the keyboard

// What a key does on the projects tab, as the name of an action. `mode` is
// "list", or what is in front of it: "check" (a check's output), "confirm"
// (the question before an archive), "move" (the choices for a move) or "help"
// (the list of keys, or of what a project has installed);
// those take every key, and answer "none" for the ones that do nothing.
// `key` is a name such as "Down", "Return" or "K"; `mods` is { ctrl, shift,
// alt }; `filterEmpty` lets "?" ask for the keys instead of being typed.
// "" means the key is not ours and goes on to the filter box.
function keyAction(mode, key, mods, filterEmpty) {
  var m = mods || {}
  var ctrl = !!m.ctrl, shift = !!m.shift, alt = !!m.alt
  var enter = key === "Return" || key === "Enter"
  if (mode === "check") {
    if (key === "Escape" || enter || (key === "K" && ctrl)) return "close"
    if (key === "E" && ctrl) return "open"
    if (key === "Down") return "scroll-down"
    if (key === "Up") return "scroll-up"
    if (key === "PageDown") return "page-down"
    if (key === "PageUp") return "page-up"
    return "none"
  }
  if (mode === "move") {
    if (enter) return "yes"
    if (key === "Escape") return "no"
    if (key === "Tab") return "next-target"
    if (key === "Backtab") return "previous-target"
    if (key === "1" || key === "2" || key === "3") return "parts-" + key
    return key === "B" ? "build" : "none"
  }
  if (mode === "confirm") return enter ? "yes" : key === "Escape" ? "no" : "none"
  if (mode === "help") return key === "Escape" || enter || key === "?" || (key === "H" && ctrl) ? "close" : "none"
  if (key === "Down") return "down"
  if (key === "Up") return "up"
  if (key === "Left" && alt) return "left"
  if (key === "Right" && alt) return "right"
  if (key === "F1") return "commands"
  if (key === "Tab") return ctrl ? "next-machine" : "next-group"
  if (key === "Backtab") return ctrl ? "previous-machine" : "previous-group"
  if (enter) return ctrl ? "editor" : shift ? "files" : "terminal"
  if (key === "Escape") return "back"
  if (key === "?" && filterEmpty && !ctrl && !alt) return "help"
  if (ctrl && key === "H") return "help"
  if (ctrl && key === "R") return "rescan"
  if (ctrl && key === "O") return "readme"
  if (ctrl && key === "I") return "page"
  if (ctrl && key === "K") return "check"
  if (ctrl && key === "N") return "new"
  if (ctrl && key === "P") return "pin"
  if (ctrl && key === "M") return "move"
  if (ctrl && key === "Delete") return "archive"
  return ""
}

// The keyboard's row after a step to the column beside it: the same row
// there, or that column's last. `groups` are a view's; -1 when it has no
// projects. Without a row yet, the first column's top (or the last's).
function columnStep(groups, cursor, direction) {
  var cols = []
  for (var i = 0; i < (groups || []).length; i++) if (groups[i].projects.length > 0) cols.push(groups[i])
  if (cols.length === 0) return -1
  var at = -1, row = 0
  for (var j = 0; j < cols.length; j++) {
    if (cursor >= cols[j].first && cursor < cols[j].first + cols[j].projects.length) { at = j; row = cursor - cols[j].first }
  }
  if (at === -1) return cols[direction > 0 ? 0 : cols.length - 1].first
  var next = at + (direction > 0 ? 1 : -1)
  if (next < 0 || next >= cols.length) return cursor
  return cols[next].first + Math.min(row, cols[next].projects.length - 1)
}

// The row a project is on in a view's `flat`, -1 when it is not there.
function rowOf(flat, path) {
  if (!path) return -1
  for (var i = 0; i < (flat || []).length; i++) if (flat[i].path === path) return i
  return -1
}

// As many of a line's hints, separated by " \u00b7 ", as fit whole in `width`.
// `measure` gives a text's width.
function fitHints(text, width, measure) {
  var hints = String(text || "").split(" \u00b7 ")
  while (hints.length > 0 && measure(hints.join(" \u00b7 ")) > width) hints.pop()
  return hints.join(" \u00b7 ")
}

// ---- moving a project to another machine

// A path a move command is given: two plain segments, nothing a shell or an
// option parser could read another way.
function movable(path) {
  return typeof path === "string" && /^[A-Za-z0-9_][A-Za-z0-9._-]*\/[A-Za-z0-9_][A-Za-z0-9._-]*$/.test(path) && path.length <= 2 * MAX_NAME
}

// Machines are "" for this one or a host name. A move has this machine at
// one end: it sends a project out or brings one back.
function canMove(from, to) {
  if (typeof from !== "string" || typeof to !== "string" || from === to) return false
  if (from !== "" && to !== "") return false
  return validHost(from === "" ? to : from)
}

// The `checkCommand` setting: a program, by name or path, and plain
// arguments after it, as a list; empty when any word is unfit. It is run
// without a shell, with the project's folder as the last argument.
function checkCommand(value, home) {
  var words = String(value || "").trim().split(/\s+/).filter(function(w) { return w !== "" })
  if (words.length === 0 || words.length > 8) return []
  var program = moveProgram(words[0], home)
  if (program === "") return []
  var out = [program]
  for (var i = 1; i < words.length; i++) {
    if (!/^[A-Za-z0-9._=:\/-]{1,64}$/.test(words[i])) return []
    out.push(words[i])
  }
  return out
}

// What a check program printed, made fit to show as plain text: no control
// characters, no blank lines at either end, and bounded.
function checkText(output) {
  var lines = String(output || "").slice(0, 65536).replace(/\r/g, "").split("\n").slice(0, 400)
  for (var i = 0; i < lines.length; i++)
    lines[i] = lines[i].replace(/\t/g, "    ").replace(/[\x00-\x1f\x7f]/g, "").slice(0, 400).replace(/\s+$/, "")
  while (lines.length > 0 && lines[0] === "") lines.shift()
  while (lines.length > 0 && lines[lines.length - 1] === "") lines.pop()
  return lines.join("\n")
}

// The `moveCommand` setting: one program, by name or path, no arguments.
function moveProgram(value, home) {
  var v = String(value || "").trim()
  if (v.indexOf("~/") === 0 && home) v = home + v.slice(1)
  return /^[A-Za-z0-9_\/][A-Za-z0-9._\/-]{0,255}$/.test(v) ? v : ""
}

// The `archiveRoot` setting: the folder archived projects are zipped into;
// an absolute path, or one under ~/. Empty when unfit.
function archiveRoot(value, home) {
  var v = String(value || "").trim()
  if (v.indexOf("~/") === 0 && home) v = home + v.slice(1)
  return /^\/[A-Za-z0-9._\/ -]{1,255}$/.test(v) && !/(^|\/)\.\.?(\/|$)/.test(v) ? v.replace(/\/+$/, "") : ""
}

// What to run in a terminal to archive a project, as an argument list, or
// null when any part is unfit. `program` is bin/project-archive.
function archiveArgs(program, root, path, archive, messages) {
  if (!program || !root || !archive || !movable(path)) return null
  var m = messages || {}
  return ["bash", "-c", MOVE_SCRIPT, "archive", String(m.ok || "Archived."), String(m.failed || "The archive did not finish"),
    String(m.key || "Press any key to close"), program, root, path, archive]
}

// Runs "$@" after three messages, says how it went, and waits for a key.
var MOVE_SCRIPT = 'ok=$1; failed=$2; key=$3; shift 3; "$@"; s=$?; echo; '
  + 'if [ "$s" -eq 0 ]; then printf "%s\\n" "$ok"; else printf "%s (%s)\\n" "$failed" "$s"; fi; '
  + 'omarchy-shell -q herremig.projects refresh >/dev/null 2>&1; '
  + 'read -n 1 -s -r -p "$key"; echo'

// What to run in a terminal for a move, as an argument list, or null when
// any part is unfit. `local` is this machine's name.
function moveArgs(program, path, from, to, local, messages) {
  if (!program || !movable(path) || !canMove(from, to) || !validHost(local)) return null
  var m = messages || {}
  return ["bash", "-c", MOVE_SCRIPT, "move", String(m.ok || "Moved."), String(m.failed || "The move did not finish"),
    String(m.key || "Press any key to close"), program, path, from === "" ? local : from, to === "" ? local : to]
}

// What `project-move plan` printed about a project, or null when it is not
// that: { parts, busy, sizeKb, skipKb, blind }, blind when the machine it is
// on could not say what is installed.
function movePlan(text) {
  var raw
  try { raw = JSON.parse(String(text || "").slice(0, MAX_INPUT)) } catch (e) { return null }
  if (!raw || typeof raw !== "object" || !Array.isArray(raw.parts)) return null
  var list = []
  for (var i = 0; i < raw.parts.length && i < 50; i++) {
    var p = raw.parts[i] ? part(raw.parts[i].type, raw.parts[i].state, raw.parts[i].name, raw.parts[i].hand) : null
    if (p) list.push(p)
  }
  return { parts: list, blind: raw.blind === true,
    busy: (Array.isArray(raw.busy) ? raw.busy : []).slice(0, 8).map(function(b) { return String(b).replace(/[\x00-\x1f\x7f]/g, "").slice(0, 40) }),
    sizeKb: count(raw.sizeKb, -1), skipKb: count(raw.skipKb, 0) }
}

// What to do with what a project has installed: nothing, take it off the
// machine it leaves, or that and set it up on the other.
var PART_CHOICES = ["setup", "off", "leave"]

// Whether there is a choice to make: parts a move can do something about.
function asksParts(plan) {
  return !!plan && plan.parts.some(function(p) { return !p.hand })
}

// What to run in a terminal for a move by bin/project-move, as an argument
// list, or null when any part is unfit. `m` is { path, from, to, parts,
// nobuild, busy }.
function projectMoveArgs(program, root, remoteRoot, m, local, messages) {
  if (!program || !root || !remoteRoot || !m || !movable(m.path) || !canMove(m.from, m.to) || !validHost(local)) return null
  if (PART_CHOICES.indexOf(m.parts) === -1) return null
  var t = messages || {}
  return ["bash", "-c", MOVE_SCRIPT, "move", String(t.ok || "Moved."), String(t.failed || "The move did not finish"),
    String(t.key || "Press any key to close"), program, "run", root, remoteRoot, m.path, m.from, m.to, local,
    m.parts, m.nobuild ? "nobuild" : "all"].concat(m.busy ? ["busy-ok"] : [])
}

// The plugin's version, from its manifest.
function version(text) {
  try { var v = JSON.parse(String(text || "")).version } catch (e) { return "" }
  return /^[0-9A-Za-z.+-]{1,32}$/.test(String(v || "")) ? String(v) : ""
}

// ---- adding a project

// What the new-project box holds, as a place under the root: `name` goes
// into `group`, `group/name` names its own group. Both parts are plain, as
// for a move. null when unfit.
function newProject(text, group) {
  var parts = String(text || "").trim().split("/")
  if (parts.length === 1) parts = [String(group || ""), parts[0]]
  if (parts.length !== 2) return null
  var path = parts[0] + "/" + parts[1]
  return movable(path) ? { group: parts[0], name: parts[1], path: path } : null
}

function hasProject(groups, path) {
  for (var i = 0; i < (groups || []).length; i++) {
    var list = groups[i].projects || []
    for (var j = 0; j < list.length; j++) if (list[j].path === path) return true
  }
  return false
}

// What to run in a terminal for the `createCommand` setting, whose words
// checkCommand has read: the program alone, to ask its own questions.
function createArgs(words, messages) {
  if (!words || words.length === 0) return null
  var m = messages || {}
  return ["bash", "-c", MOVE_SCRIPT, "create", String(m.ok || "Done."), String(m.failed || "The command failed"),
    String(m.key || "Press any key to close")].concat(words)
}

// ---- the commands tab

var MAX_DOC_LINES = 400
var MAX_DOC_CHARS = 400

// The `commands` setting: the markdown file the Commands tab shows.
// <root>/COMMANDS.md when empty; an absolute path or one under ~/ otherwise.
function docPath(value, home, root) {
  var v = String(value || "").trim()
  if (v.indexOf("~/") === 0 && home) v = home + v.slice(1)
  if (v === "" || v.charAt(0) !== "/" || v.length > 1024 || /[\x00-\x1f\x7f]/.test(v)) return root + "/COMMANDS.md"
  return v
}

// A small, safe reading of a markdown file, for showing as plain text:
// [{ kind, text, term }] where kind is "title" (#), "heading" (## and
// deeper), "item" (a bullet; `term` is what comes before " — ", " – " or
// " - ", usually a command), "code" (a line of a fenced block), "text" or
// "gap" (blank lines, never two in a row). Nothing in it is ever markup:
// backticks, emphasis marks and link targets are dropped.
function doc(text) {
  var out = []
  var lines = String(text || "").split("\n")
  var fenced = false
  function plain(s) {
    return s.replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/`([^`]*)`/g, "$1")
      .replace(/\*\*([^*]+)\*\*/g, "$1").replace(/(^|\s)[*_]([^*_]+)[*_](?=\s|[.,;:!?]|$)/g, "$1$2").trim()
  }
  for (var i = 0; i < lines.length && out.length < MAX_DOC_LINES; i++) {
    var line = lines[i].replace(/\t/g, "  ").replace(/[\x00-\x1f\x7f]/g, "").slice(0, MAX_DOC_CHARS).replace(/\s+$/, "")
    if (/^\s*(```|~~~)/.test(line)) { fenced = !fenced; continue }
    if (fenced) { out.push({ kind: "code", text: line, term: "" }); continue }
    var m
    if (line.trim() === "") {
      if (out.length > 0 && out[out.length - 1].kind !== "gap") out.push({ kind: "gap", text: "", term: "" })
    } else if ((m = /^(#{1,6})\s+(.*)$/.exec(line))) {
      out.push({ kind: m[1].length === 1 ? "title" : "heading", text: plain(m[2]), term: "" })
    } else if ((m = /^\s*(?:[-*+]|\d+[.)])\s+(.*)$/.exec(line))) {
      var parts = /^(.*?)\s+[—–-]\s+(.*)$/.exec(m[1])
      out.push(parts ? { kind: "item", text: plain(parts[2]), term: plain(parts[1]) }
        : { kind: "item", text: plain(m[1]), term: "" })
    } else if (/^ {4,}\S/.test(line) && (out.length === 0 || out[out.length - 1].kind !== "text")) {
      out.push({ kind: "code", text: line.replace(/^ {4}/, ""), term: "" })
    } else {
      // A line carrying on a paragraph or a bullet joins it.
      var last = out.length > 0 ? out[out.length - 1] : null
      if (last && (last.kind === "text" || (last.kind === "item" && /^\s/.test(line))))
        last.text = (last.text + " " + plain(line)).slice(0, MAX_DOC_CHARS * 4)
      else out.push({ kind: "text", text: plain(line), term: "" })
    }
  }
  while (out.length > 0 && out[out.length - 1].kind === "gap") out.pop()
  return out
}
