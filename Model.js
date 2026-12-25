.pragma library

// Pure rules for the Projects widget, tested in tests/. Everything that comes
// from bin/projects-scan is folder names and git output: untrusted, so it is
// validated and bounded here before the panel draws or opens it.

var MAX_GROUPS = 40
var MAX_PROJECTS = 400
var MAX_NAME = 120
var MAX_INPUT = 1 << 20

var KINDS = ["dotnet", "rust", "go", "terraform", "azure", "python", "typescript", "node", "ruby",
  "docker", "notebook", "web", "shell", "docs", "folder"]
var SORTS = ["recent", "name", "size"]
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
// ahead, behind, kind, sizeKb }] }] with groups in name order. sizeKb is -1
// until an S line gives it; a later S line for the same project wins.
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
      byGroup[key] = { name: name, projects: [] }
      groups.push(byGroup[key])
    }
    return byGroup[key]
  }

  var sizes = []
  for (var i = 0; i < lines.length; i++) {
    var f = lines[i].split("\t")
    if (f[0] === "G" && f.length === 2) {
      if (validName(f[1])) group(f[1])
    } else if (f[0] === "P" && f.length === 10) {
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
        dirty: count(f[6], 0),
        ahead: count(f[7], -1),
        behind: count(f[8], -1),
        kind: KINDS.indexOf(f[9]) !== -1 ? f[9] : "folder",
        sizeKb: -1
      }
      byPath["p:" + path] = p
      g.projects.push(p)
      total++
    } else if (f[0] === "S" && f.length === 3) {
      sizes.push(f)
    }
  }
  for (var s = 0; s < sizes.length; s++) {
    var target = byPath["p:" + sizes[s][1]]
    if (target) target.sizeKb = count(sizes[s][2], -1)
  }

  groups.sort(byName)
  return groups
}

// Totals over every project, whatever is filtered.
function stats(groups, now) {
  var out = { projects: 0, week: 0, dirty: 0, unpushed: 0, sizeKb: 0, sized: 0 }
  for (var i = 0; i < groups.length; i++) {
    for (var j = 0; j < groups[i].projects.length; j++) {
      var p = groups[i].projects[j]
      out.projects++
      if (matchesFlag(p, "week", now)) out.week++
      if (matchesFlag(p, "dirty", now)) out.dirty++
      if (matchesFlag(p, "unpushed", now)) out.unpushed++
      if (p.sizeKb >= 0) { out.sizeKb += p.sizeKb; out.sized++ }
    }
  }
  return out
}

function matchesFlag(p, flag, now) {
  if (flag === "week") return p.activity > 0 && now - p.activity < 7 * DAY
  if (flag === "dirty") return p.dirty > 0
  if (flag === "unpushed") return p.ahead > 0
  return true
}

// Every word of the filter must appear somewhere in the project's group,
// name, branch or kind, without regard to case.
function matchesFilter(p, words) {
  var hay = (p.path + " " + p.branch + " " + p.kind).toLowerCase()
  for (var i = 0; i < words.length; i++) if (hay.indexOf(words[i]) === -1) return false
  return true
}

function sorter(sort) {
  if (sort === "name") return byName
  if (sort === "size") return function(a, b) { return b.sizeKb - a.sizeKb || byName(a, b) }
  return function(a, b) { return b.activity - a.activity || byName(a, b) }
}

// What the panel draws: the groups with their projects filtered and sorted,
// each project carrying `flat`, its place in keyboard order. A group left
// with nothing is dropped while a filter or flag is on.
function view(groups, opts) {
  opts = opts || {}
  var words = String(opts.filter || "").toLowerCase().split(/\s+/).filter(function(w) { return w.length > 0 })
  var flag = FLAGS.indexOf(opts.flag) !== -1 ? opts.flag : "all"
  var sort = SORTS.indexOf(opts.sort) !== -1 ? opts.sort : "recent"
  var now = Number(opts.now) || 0
  var narrowed = words.length > 0 || flag !== "all"
  var out = { groups: [], flat: [], maxKb: 0 }

  for (var i = 0; i < groups.length; i++) {
    var kept = []
    var sizeKb = 0, latest = 0
    for (var j = 0; j < groups[i].projects.length; j++) {
      var p = groups[i].projects[j]
      if (p.sizeKb > out.maxKb) out.maxKb = p.sizeKb
      if (!matchesFlag(p, flag, now) || !matchesFilter(p, words)) continue
      var copy = {}
      for (var k in p) copy[k] = p[k]
      kept.push(copy)
      if (p.sizeKb > 0) sizeKb += p.sizeKb
      if (p.activity > latest) latest = p.activity
    }
    if (kept.length === 0 && narrowed) continue
    kept.sort(sorter(sort))
    for (var n = 0; n < kept.length; n++) {
      kept[n].flat = out.flat.length
      out.flat.push(kept[n])
    }
    out.groups.push({ name: groups[i].name, projects: kept, sizeKb: sizeKb, latest: latest, first: kept.length ? kept[0].flat : -1 })
  }
  return out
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

// A size as a share of the biggest, on a log scale so a 2 MB project still
// shows beside a 100 GB one.
function sizeFraction(kb, maxKb) {
  if (!(kb > 0) || !(maxKb > 0)) return 0
  return Math.min(1, Math.log(1 + kb) / Math.log(1 + maxKb))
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
