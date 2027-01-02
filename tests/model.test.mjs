import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import test from "node:test";

const src = readFileSync(new URL("../Model.js", import.meta.url), "utf8").replace(".pragma library", "");
const M = new Function(src + "; return { parse, info, movable, canMove, moveProgram, moveArgs, MOVE_SCRIPT, machines, validHost, stats, view, age, heat, size, validName, parseThemeColors, doc, docPath, checkCommand, checkText, archiveRoot, archiveArgs, newProject, hasProject, createArgs, MAX_PROJECTS, SORTS, sortSetting, rootPath, remoteRootPath, settingProblems, checkMissing, tilde, keyAction, columnStep, rowOf, fitHints, pins, parts, partsState, away, canBring, movePlan, asksParts, projectMoveArgs, version };")();

const NOW = 1_800_000_000;
const DAY = 86400;
const P = (group, name, ago = 0, o = {}) => ["P", group, name, ago < 0 ? 0 : NOW - ago, o.git ?? 1, o.branch ?? "main",
  o.dirty ?? 0, o.ahead ?? 0, o.behind ?? 0, o.kind ?? "node"].join("\t");
const names = v => v.groups.map(g => g.name + ":" + g.projects.map(p => p.name).concat(g.moved.map(m => m.name + ">" + m.to)).join(","));

const sample = [
  "G\twork", "G\tpersonal", "G\tempty",
  P("work", "api", 2 * DAY, { dirty: 3 }),
  P("work", "Web", 3600, { ahead: 2, branch: "feature/login" }),
  P("work", "zeta", 90 * DAY, { git: 0, branch: "", ahead: -1, behind: -1, kind: "docs" }),
  P("personal", "notes", 40 * DAY),
  "S\twork/api\t2048", "S\twork/Web\t500", "S\tpersonal/notes\t10485760", "S\twork/api\t4096", "S\tnope/x\t5",
].join("\n");

test("parses groups, projects and sizes; a later size wins", () => {
  const g = M.parse(sample);
  assert.deepEqual(g.map(x => x.name), ["empty", "personal", "work"]);
  const api = g[2].projects.find(p => p.name === "api");
  assert.deepEqual(api, { group: "work", name: "api", path: "work/api", activity: NOW - 2 * DAY, git: true,
    branch: "main", dirty: 3, ahead: 0, behind: 0, kind: "node", readme: "", page: "", gitState: "remote", toPush: 0, sizeKb: 4096, check: "", findings: 0 });
  assert.equal(g[2].projects.find(p => p.name === "zeta").sizeKb, -1);
});

test("most recently worked on comes first in each group", () => {
  const v = M.view(M.parse(sample), { sort: "recent", now: NOW });
  assert.deepEqual(names(v), ["empty:", "personal:notes", "work:Web,api,zeta"]);
  assert.deepEqual(v.flat.map(p => p.path), ["personal/notes", "work/Web", "work/api", "work/zeta"]);
  assert.equal(v.groups[2].first, 1);
  assert.equal(v.groups[2].sizeKb, 4596);
  assert.equal(v.groups[2].latest, NOW - 3600);
});

test("sorts by name and by size, and by name when not told", () => {
  const g = M.parse(sample);
  assert.deepEqual(names(M.view(g))[2], "work:api,Web,zeta");
  assert.deepEqual(names(M.view(g, { sort: "nope" }))[2], "work:api,Web,zeta");
  assert.deepEqual(names(M.view(g, { sort: "name" }))[2], "work:api,Web,zeta");
  assert.deepEqual(names(M.view(g, { sort: "size" }))[2], "work:api,Web,zeta");
});

test("unpushed: ahead of the upstream, or commits no remote has; never for a repository without a remote", () => {
  const line = (name, ahead, remote, unpushed) => ["P", "g", name, NOW, 1, "topic", 0, ahead, -1, "node", "", remote, ""].join("\t")
    + (unpushed === "" ? "" : "\nU\tg/" + name + "\t" + unpushed);
  const g = M.parse([line("ahead", 2, 1, 2), line("never-pushed", -1, 1, 5), line("other-branch", 0, 1, 3), line("pushed", 0, 1, 0),
    line("local", -1, 0, 7), line("odd", -1, 1, "x"), P("g", "old-scan", 0, { ahead: 4 }), "U\tg/nope\t3"].join("\n"));
  const by = Object.fromEntries(g[0].projects.map(p => [p.name, p.toPush]));
  assert.deepEqual(by, { ahead: 2, "never-pushed": 5, "other-branch": 3, pushed: 0, local: 0, odd: 0, "old-scan": 4 });
  assert.deepEqual(names(M.view(g, { flag: "unpushed", now: NOW })), ["g:ahead,never-pushed,old-scan,other-branch"]);
  assert.equal(M.stats(g, NOW).unpushed, 4);
});

test("settings that cannot be used are named; empty ones are not a problem", () => {
  assert.deepEqual(M.settingProblems({}, "/home/u"), []);
  assert.deepEqual(M.settingProblems({ root: "", machines: [], sort: "", zoom: "", archiveRoot: null }, "/home/u"), []);
  assert.deepEqual(M.settingProblems({ root: "~/code", remoteRoot: "~/Projects", sort: "size", zoom: 1.3, machines: ["a", "b"],
    moveCommand: "move-project", checkCommand: "check-project --summary", createCommand: "~/bin/new", archiveRoot: "/mnt/x y",
    commands: "~/notes.md" }, "/home/u"), []);
  assert.deepEqual(M.settingProblems({ root: "code", remoteRoot: "Projects", sort: "newest", zoom: 9, machines: ["a", "-oX"],
    moveCommand: "move-project --now", checkCommand: "check; rm", createCommand: "$(x)", archiveRoot: "/mnt/(old)",
    commands: "notes.md" }, "/home/u"),
    ["root", "remoteRoot", "sort", "zoom", "machines", "moveCommand", "checkCommand", "createCommand", "archiveRoot", "commands"]);
  assert.deepEqual(M.settingProblems({ machines: "a, b" }), []);
  assert.deepEqual(M.settingProblems({ machines: "a b!" }), ["machines"]);
  assert.deepEqual(M.settingProblems({ machines: 5 }), ["machines"]);
  assert.equal(M.rootPath("~/code/", "/home/u"), "/home/u/code");
  assert.equal(M.rootPath("code", "/home/u"), "");
  assert.equal(M.remoteRootPath("~/Projects/"), "~/Projects");
  assert.equal(M.remoteRootPath("Projects"), "");
  assert.equal(M.checkMissing("C\ta/b\tok\t0\nE\tcheck-missing\n"), true);
  assert.equal(M.checkMissing("C\ta/b\tok\t0\n"), false);
});

test("uncommitted: an unknown count is kept apart from clean, and filed with the uncommitted", () => {
  const g = M.parse([P("g", "clean"), P("g", "dirty", 0, { dirty: 2 }), P("g", "unknown", 0, { dirty: -1 }), P("g", "odd", 0, { dirty: "x" })].join("\n"));
  assert.deepEqual(g[0].projects.map(p => p.dirty), [0, 2, -1, -1]);
  assert.deepEqual(names(M.view(g, { flag: "dirty", now: NOW })), ["g:dirty,odd,unknown"]);
  assert.equal(M.view(M.parse(P("g", "unknown", 0, { dirty: -1 })), {}).cols.dirty, true);
});

test("paths are shown with ~ for the home folder", () => {
  assert.equal(M.tilde("/home/u/Projects", "/home/u"), "~/Projects");
  assert.equal(M.tilde("/home/u", "/home/u/"), "~");
  assert.equal(M.tilde("/home/user2/x", "/home/u"), "/home/user2/x");
  assert.equal(M.tilde("/mnt/x", ""), "/mnt/x");
});

test("keys: what each does on the list, and what a card in front of it lets through", () => {
  const k = (key, mods = {}, mode = "list", empty = true) => M.keyAction(mode, key, mods, empty);
  assert.equal(k("Down"), "down");
  assert.equal(k("Up"), "up");
  assert.equal(k("Left"), "");
  assert.equal(k("Left", { alt: true }), "left");
  assert.equal(k("Right", { alt: true }), "right");
  assert.equal(k("Tab"), "next-group");
  assert.equal(k("Backtab"), "previous-group");
  assert.equal(k("Tab", { ctrl: true }), "next-machine");
  assert.equal(k("Backtab", { ctrl: true }), "previous-machine");
  assert.equal(k("Return"), "terminal");
  assert.equal(k("Enter", { shift: true }), "files");
  assert.equal(k("Return", { ctrl: true }), "editor");
  assert.equal(k("Escape"), "back");
  assert.equal(k("F1"), "commands");
  for (const [key, action] of [["R", "rescan"], ["O", "readme"], ["I", "page"], ["K", "check"], ["N", "new"], ["Delete", "archive"], ["H", "help"]]) {
    assert.equal(k(key, { ctrl: true }), action);
    assert.equal(k(key), "", key + " alone is typed");
  }
  assert.equal(k("?"), "help");
  assert.equal(k("?", {}, "list", false), "", "a ? in a filter is typed");
  assert.equal(k("X"), "");
  assert.equal(k(""), "");
  // A card takes every key: nothing reaches the list or the filter behind it.
  assert.equal(k("Return", {}, "confirm"), "yes");
  assert.equal(k("Escape", {}, "confirm"), "no");
  assert.equal(k("Delete", { ctrl: true }, "confirm"), "none");
  assert.equal(k("X", {}, "confirm"), "none");
  assert.equal(k("Escape", {}, "check"), "close");
  assert.equal(k("K", { ctrl: true }, "check"), "close");
  assert.equal(k("E", { ctrl: true }, "check"), "open");
  assert.equal(k("Down", {}, "check"), "scroll-down");
  assert.equal(k("PageUp", {}, "check"), "page-up");
  assert.equal(k("Return", { ctrl: true }, "check"), "close");
  assert.equal(k("N", { ctrl: true }, "check"), "none");
  assert.equal(k("?", {}, "help"), "close");
  assert.equal(k("Escape", {}, "help"), "close");
  assert.equal(k("Down", {}, "help"), "none");
});

test("columns: the same row of the next column, or its last", () => {
  const v = M.view(M.parse([P("a", "a1"), P("a", "a2"), P("a", "a3"), "G\tb", P("c", "c1"), P("c", "c2")].join("\n")), {});
  const at = i => i < 0 ? i : v.flat[i].name;
  const step = (name, d) => at(M.columnStep(v.groups, name === null ? -1 : v.flat.findIndex(p => p.name === name), d));
  assert.equal(step(null, 1), "a1");
  assert.equal(step(null, -1), "c1");
  assert.equal(step("a2", 1), "c2");
  assert.equal(step("a3", 1), "c2", "a shorter column gives its last row");
  assert.equal(step("c1", -1), "a1", "the empty group between is passed over");
  assert.equal(step("c2", 1), "c2");
  assert.equal(step("a1", -1), "a1");
  assert.equal(M.columnStep([], 0, 1), -1);
});

test("pinned projects come first in their group, in any order, and can be filtered for", () => {
  const file = "\twork/zeta\n\tpersonal/notes\nlaptop\twork/api\n\t../etc\n\twork/a/b\nbad line\n\twork/.hidden\n";
  assert.deepEqual(Object.keys(M.pins(file, "")), ["p:work/zeta", "p:personal/notes"]);
  assert.deepEqual(Object.keys(M.pins(file, "laptop")), ["p:work/api"]);
  assert.deepEqual(M.pins("", ""), {});
  assert.deepEqual(M.pins("\t__proto__/x\n", "")["p:__proto__/x"], true);
  const g = M.parse(sample), pinned = M.pins(file, "");
  assert.equal(names(M.view(g, { pinned }))[2], "work:zeta,api,Web");
  assert.equal(names(M.view(g, { pinned, sort: "recent", now: NOW }))[2], "work:zeta,Web,api");
  assert.equal(names(M.view(g, { pinned, sort: "size" }))[2], "work:zeta,api,Web");
  assert.deepEqual(names(M.view(g, { pinned, filter: "pinned" })), ["personal:notes", "work:zeta"]);
  assert.equal(M.view(g, { pinned }).flat[1].pinned, true);
  assert.equal(M.keyAction("list", "P", { ctrl: true }, true), "pin");
});

test("sort setting: a known order, or name", () => {
  assert.equal(M.sortSetting("recent"), "recent");
  assert.equal(M.sortSetting(" Size "), "size");
  assert.equal(M.sortSetting("nope"), "name");
  assert.equal(M.sortSetting(undefined), "name");
  assert.equal(M.SORTS[0], "name");
});

test("filter matches every word against group, name, branch and kind", () => {
  const g = M.parse(sample);
  assert.deepEqual(names(M.view(g, { filter: "WEB" })), ["work:Web"]);
  assert.deepEqual(names(M.view(g, { filter: "work  ap" })), ["work:api"]);
  assert.deepEqual(names(M.view(g, { filter: "login" })), ["work:Web"]);
  assert.deepEqual(names(M.view(g, { filter: "docs" })), ["work:zeta"]);
  assert.deepEqual(names(M.view(g, { filter: "nothing-here" })), []);
});

test("flags narrow to this week, uncommitted and unpushed", () => {
  const g = M.parse(sample);
  assert.deepEqual(names(M.view(g, { flag: "week", now: NOW })), ["work:api,Web"]);
  assert.deepEqual(names(M.view(g, { flag: "dirty", now: NOW })), ["work:api"]);
  assert.deepEqual(names(M.view(g, { flag: "unpushed", now: NOW })), ["work:Web"]);
  assert.deepEqual(M.stats(g, NOW), { projects: 4, week: 2, dirty: 1, unpushed: 1, sizeKb: 10490356, sized: 3, gitRemote: 3, gitLocal: 0, gitNone: 1 });
});

test("ages and heat", () => {
  const a = s => { const r = M.age(NOW, NOW - s); return r.n + r.unit; };
  assert.deepEqual([30, 90, 7200, 3 * DAY, 20 * DAY, 100 * DAY, 800 * DAY].map(a), ["0now", "1m", "2h", "3d", "2w", "3mo", "2y"]);
  assert.equal(M.age(NOW, 0).unit, "never");
  assert.equal(M.age(NOW, NOW + 500).unit, "now");
  assert.deepEqual([3600, 2 * DAY, 20 * DAY, 60 * DAY].map(s => M.heat(NOW, NOW - s)), ["hot", "warm", "mild", "cold"]);
  assert.equal(M.heat(NOW, 0), "cold");
});

test("sizes", () => {
  assert.deepEqual(M.size(512), { value: 512, decimals: 0, unit: "KB" });
  assert.deepEqual(M.size(1536), { value: 1.5, decimals: 1, unit: "MB" });
  assert.equal(M.size(164326676).unit, "GB");
  assert.equal(M.size(-1), null);
});

test("drops hidden, malformed and control-character lines", () => {
  const g = M.parse(["G\t.git", P("work", ".cache"), "P\twork\tshort", P("work", "a/b"), P("work", "ok"),
    "P\twork\tbad\x07name\t1\t1\tmain\t0\t0\t0\tnode", "garbage"].join("\n"));
  assert.deepEqual(names(M.view(g, {})), ["work:ok"]);
});

test("untrusted fields are bounded and stay plain data", () => {
  const markup = '<img src=x onerror=1>';
  const line = ["P", "work", markup, "notanumber", "1", "b\x1b[31m" + "x".repeat(200), "-5", "abc", "99999999999999999999", "evil"].join("\t");
  const p = M.parse(line)[0].projects[0];
  assert.equal(p.name, markup);
  assert.equal(p.activity, 0);
  assert.equal(p.branch.length, 80);
  assert.ok(!/[\x00-\x1f]/.test(p.branch));
  assert.equal(p.dirty, -1);
  assert.equal(p.ahead, -1);
  assert.equal(p.behind, -1);
  assert.equal(p.kind, "folder");
});

test("names like __proto__ are ordinary groups; duplicates and floods are bounded", () => {
  assert.deepEqual(M.parse([P("__proto__", "x"), P("constructor", "y"), P("constructor", "y")].join("\n")).map(g => g.name + g.projects.length),
    ["__proto__1", "constructor1"]);
  const many = Array.from({ length: M.MAX_PROJECTS + 50 }, (_, i) => P("g", "p" + i)).join("\n");
  assert.equal(M.stats(M.parse(many), NOW).projects, M.MAX_PROJECTS);
  assert.equal(M.validName("x".repeat(121)), false);
});

test("theme colours: only known names with hex values", () => {
  assert.deepEqual(M.parseThemeColors('green = "#a6e3a1"\nevil = "#000000"\nred = "url(x)"\n'), { green: "#a6e3a1" });
});

test("moved notes are listed with their group and follow the filter", () => {
  const text = sample + "\nM\twork\told-api\tmacbook\nM\tarchive\tgone\tmhomarchy01\nM\twork\tbad\t-oProxy\nM\twork\t.x\tmac";
  const g = M.parse(text);
  assert.deepEqual(g.find(x => x.name === "work").moved, [{ name: "old-api", to: "macbook", at: 0 }]);
  assert.deepEqual(names(M.view(g, { now: NOW }))[0], "archive:gone>mhomarchy01");
  assert.deepEqual(names(M.view(g, { filter: "old" })), ["work:old-api>macbook"]);
  assert.deepEqual(names(M.view(g, { filter: "macbook" })), ["work:old-api>macbook"]);
  assert.deepEqual(names(M.view(g, { flag: "dirty", now: NOW })), ["work:api"]);
  assert.equal(M.view(g, {}).flat.length, 4);
});

test("scan time and offline marker", () => {
  assert.deepEqual(M.info(sample), { scannedAt: 0, offline: false, reason: "" });
  assert.deepEqual(M.info(sample + "\nT\t1700000000\nX\n"), { scannedAt: 1700000000, offline: true, reason: "" });
  assert.deepEqual(M.info("T\tsoon\nX-ray"), { scannedAt: 0, offline: false, reason: "" });
  const why = M.info("X\tssh: connect to host 10.0.0.1 port 22: Connection timed out\x1b[0m" + "!".repeat(300));
  assert.ok(why.offline && why.reason.startsWith("ssh: connect to host") && why.reason.length === 160 && !/[\x00-\x1f]/.test(why.reason));
});

test("machines: valid, distinct host names only", () => {
  assert.deepEqual(M.machines(["mhomarchy01", "macbook", "macbook", "-oProxyCommand=x", "a b", "", 7, "host;rm"]), ["mhomarchy01", "macbook", "7"]);
  assert.deepEqual(M.machines("one, two  three"), ["one", "two", "three"]);
  assert.deepEqual(M.machines(null), []);
  assert.equal(M.machines(Array.from({ length: 30 }, (_, i) => "h" + i)).length, 8);
  assert.equal(M.validHost("user@host"), false);
});

test("only plain paths may be moved, and only to or from this machine", () => {
  assert.ok(M.movable("work/storefront-api"));
  for (const bad of ["work", "work/a/b", "work/-rf", "--merge/x", "work/a b", "work/$(id)", "work/a;b", "../x", "work/..", ""])
    assert.equal(M.movable(bad), false, bad);
  assert.ok(M.canMove("", "macbook"));
  assert.ok(M.canMove("macbook", ""));
  assert.equal(M.canMove("", ""), false);
  assert.equal(M.canMove("laptop", "macbook"), false);
  assert.equal(M.canMove("", "-oProxyCommand=x"), false);
});

test("move command: one program, never arguments", () => {
  assert.equal(M.moveProgram("move-project"), "move-project");
  assert.equal(M.moveProgram("~/bin/mv.sh", "/home/u"), "/home/u/bin/mv.sh");
  for (const bad of ["rm -rf", "-x", "a;b", "$(x)", "", null]) assert.equal(M.moveProgram(bad), "");
});

test("move arguments name both machines and pass nothing through a shell", () => {
  assert.deepEqual(M.moveArgs("move-project", "work/api", "", "macbook", "desk").slice(7), ["move-project", "work/api", "desk", "macbook"]);
  assert.deepEqual(M.moveArgs("move-project", "work/api", "macbook", "", "desk").slice(7), ["move-project", "work/api", "macbook", "desk"]);
  assert.equal(M.moveArgs("", "work/api", "", "macbook", "desk"), null);
  assert.equal(M.moveArgs("mv", "work/$(id)", "", "macbook", "desk"), null);
  assert.equal(M.moveArgs("mv", "work/api", "a", "b", "desk"), null);
  assert.equal(M.moveArgs("mv", "work/api", "", "macbook", ""), null);
  const a = M.moveArgs("mv", "work/api", "", "macbook", "desk", { ok: "$(id)", failed: "`x`", key: "k" });
  assert.equal(a[2], M.MOVE_SCRIPT);
  assert.ok(!M.MOVE_SCRIPT.includes("work") && a[4] === "$(id)");
});

test("readme: only a README.md file name is kept", () => {
  const r = name => M.parse(P("work", "x") + "\t" + name)[0].projects[0].readme;
  assert.equal(r("README.md"), "README.md");
  assert.equal(r("readme.md"), "readme.md");
  for (const bad of ["../../etc/passwd", "README.md/../x", "run.sh", "README.md extra", ""]) assert.equal(r(bad), "", bad);
  assert.equal(M.parse(P("work", "old"))[0].projects[0].readme, "");
});

test("page: only index.html is kept, and older lines have none", () => {
  const pg = extra => M.parse(P("work", "x") + extra)[0].projects[0];
  assert.equal(pg("\tREADME.md\t1\tindex.html").page, "index.html");
  assert.equal(pg("\t\t1\tindex.html").gitState, "remote");
  for (const bad of ["../index.html", "index.html/..", "run.sh", "Index.html x", ""]) assert.equal(pg("\t\t0\t" + bad).page, "", bad);
  assert.equal(pg("\tREADME.md\t1").page, "");
  assert.equal(M.parse(P("work", "x") + "\t\t0\tindex.html\textra").length, 0);
});

test("columns are kept only for details some shown project has", () => {
  const g = M.parse(sample);
  assert.deepEqual(M.view(g, { now: NOW }).cols, { readme: false, page: false, check: false, parts: false, branch: true, dirty: true, ahead: true, behind: false });
  assert.deepEqual(M.view(g, { filter: "notes" }).cols, { readme: false, page: false, check: false, parts: false, branch: false, dirty: false, ahead: false, behind: false });
  assert.equal(M.view(M.parse(P("w", "x", 0, { behind: 2 }) + "\tREADME.md"), {}).cols.readme, true);
  assert.equal(M.view(M.parse(P("w", "x", 0, { behind: 2 })), {}).cols.behind, true);
  assert.equal(M.view(M.parse(P("w", "x") + "\t\t0\tindex.html"), {}).cols.page, true);
});

test("git state: remote, local only, or none", () => {
  const st = (o, extra = "") => M.parse(P("w", "x", 0, o) + extra)[0].projects[0].gitState;
  assert.equal(st({ git: 1 }, "\tREADME.md\t1"), "remote");
  assert.equal(st({ git: 1 }, "\t\t0"), "local");
  assert.equal(st({ git: 1, ahead: 0 }, "\t\tjunk"), "local");
  assert.equal(st({ git: 0, ahead: -1 }, "\t\t1"), "none");
  // Lines from before the remote field: go by the upstream.
  assert.equal(st({ git: 1, ahead: 0 }), "remote");
  assert.equal(st({ git: 1, ahead: -1 }), "local");
  const g = M.parse([P("w", "a", 0, { git: 1 }) + "\t\t1", P("w", "b", 0, { git: 1 }) + "\t\t0", P("w", "c", 0, { git: 0 }) + "\t\t0"].join("\n"));
  assert.deepEqual(names(M.view(g, { filter: "git-local" })), ["w:b"]);
  assert.deepEqual(names(M.view(g, { filter: "no-git" })), ["w:c"]);
  assert.deepEqual(names(M.view(g, { filter: "git-remote" })), ["w:a"]);
});

test("commands file: the setting, or COMMANDS.md under the root", () => {
  assert.equal(M.docPath("", "/home/u", "/home/u/Projects"), "/home/u/Projects/COMMANDS.md");
  assert.equal(M.docPath("~/notes/cmd.md", "/home/u", "/r"), "/home/u/notes/cmd.md");
  assert.equal(M.docPath("/etc/cmd.md", "/home/u", "/r"), "/etc/cmd.md");
  for (const bad of ["relative.md", "/a\nb", 7, "/" + "x".repeat(2000)]) assert.equal(M.docPath(bad, "/home/u", "/r"), "/r/COMMANDS.md");
});

test("commands doc: headings, bullets with a term, code, joined paragraphs", () => {
  const d = M.doc("# Title\n\n\nIntro `one`\ncarries **on**.\n\n## Sub\n- `create-project` — Makes [one](http://x)\n  and more\n* plain bullet\n1. check-project - audits\n```bash\ncreate-project --list\n```\n\n");
  assert.deepEqual(d.map(l => l.kind), ["title", "gap", "text", "gap", "heading", "item", "item", "item", "code"]);
  assert.equal(d[2].text, "Intro one carries on.");
  assert.deepEqual(d[5], { kind: "item", term: "create-project", text: "Makes one and more" });
  assert.deepEqual(d[6], { kind: "item", term: "", text: "plain bullet" });
  assert.deepEqual(d[7], { kind: "item", term: "check-project", text: "audits" });
  assert.equal(d[8].text, "create-project --list");
});

test("commands doc: bounded, and markup stays text", () => {
  assert.equal(M.doc("x\n\n".repeat(5000)).length <= 400, true);
  assert.equal(M.doc("y".repeat(5000))[0].text.length, 400);
  assert.equal(M.doc('<img src="http://x">\x07')[0].text, '<img src="http://x">');
  assert.deepEqual(M.doc(""), []);
  assert.deepEqual(M.doc(null), []);
});

test("checks: a C line sets the result, the last one wins, odd ones are dropped", () => {
  const p = t => M.parse(sample + "\n" + t)[2].projects.find(x => x.name === "api");
  assert.deepEqual([p("C\twork/api\tfindings\t4").check, p("C\twork/api\tfindings\t4").findings], ["findings", 4]);
  assert.equal(p("C\twork/api\tfindings\t4\nC\twork/api\tok\t0").check, "ok");
  assert.equal(p("C\twork/api\tfailed\t0").check, "failed");
  for (const bad of ["C\twork/api\t<b>\t1", "C\twork/nope\tok\t0", "C\twork/api\tok", "C\twork/api\tok\t0\tx"]) assert.equal(p(bad).check, "", bad);
  assert.equal(p("C\twork/api\tfindings\t99999999").findings, 9999);
  const g = M.parse(sample + "\nC\twork/api\tfindings\t2");
  assert.equal(M.view(g, {}).cols.check, true);
  assert.deepEqual(names(M.view(g, { filter: "check-findings" })), ["work:api"]);
});

test("check command: a program and plain arguments, or nothing", () => {
  assert.deepEqual(M.checkCommand("check-project --summary", "/home/u"), ["check-project", "--summary"]);
  assert.deepEqual(M.checkCommand("  ~/bin/audit   --mode=fast ", "/home/u"), ["/home/u/bin/audit", "--mode=fast"]);
  for (const bad of ["", "a; rm -rf x", "a $(b)", "a 'b c'", "-x y", "a `b`", "a b c d e f g h i", "a |b", null])
    assert.deepEqual(M.checkCommand(bad, "/home/u"), [], String(bad));
});

test("check output: trimmed, bounded, and without control characters", () => {
  assert.equal(M.checkText("\n\nchecked: 1\r\n   1  Missing\tX \x1b[31m<b>\n\n"), "checked: 1\n   1  Missing    X [31m<b>");
  assert.equal(M.checkText("x\n".repeat(5000)).split("\n").length, 400);
  assert.equal(M.checkText("y".repeat(9000)).length, 400);
  assert.equal(M.checkText(null), "");
});

test("archive: a plain absolute folder, and arguments that never meet a shell", () => {
  assert.equal(M.archiveRoot("/mnt/storage/Projects/", "/home/u"), "/mnt/storage/Projects");
  assert.equal(M.archiveRoot("~/Archive", "/home/u"), "/home/u/Archive");
  for (const bad of ["", "relative", "/a/../b", "/a/$(id)", "/a;b", "/a\nb", "/", null]) assert.equal(M.archiveRoot(bad, "/home/u"), "", String(bad));
  const a = M.archiveArgs("/p/bin/project-archive", "/home/u/Projects", "work/api", "/mnt/a", { ok: "$(id)" });
  assert.deepEqual(a.slice(7), ["/p/bin/project-archive", "/home/u/Projects", "work/api", "/mnt/a"]);
  assert.equal(a[2], M.MOVE_SCRIPT);
  assert.equal(a[4], "$(id)");
  assert.equal(M.archiveArgs("/p/x", "/r", "work/$(id)", "/mnt/a"), null);
  assert.equal(M.archiveArgs("/p/x", "/r", "work/api", ""), null);
});

test("a new project is a plain name in a group, or group/name", () => {
  assert.deepEqual(M.newProject(" notes ", "personal"), { group: "personal", name: "notes", path: "personal/notes" });
  assert.deepEqual(M.newProject("work/api", "personal"), { group: "work", name: "api", path: "work/api" });
  for (const bad of ["", "a b", ".hidden", "-x", "../x", "a/b/c", "a/", "/a", "$(id)", null])
    assert.equal(M.newProject(bad, "personal"), null, String(bad));
  assert.equal(M.newProject("notes", ""), null);
  assert.equal(M.newProject("notes", "../up"), null);
  const g = M.parse(sample);
  assert.equal(M.hasProject(g, "work/api"), true);
  assert.equal(M.hasProject(g, "work/new"), false);
});

test("the create command runs alone in the runner", () => {
  const a = M.createArgs(M.checkCommand("create-project --profile=work", "/home/u"), { ok: "$(id)" });
  assert.deepEqual(a.slice(0, 2), ["bash", "-c"]);
  assert.equal(a[2], M.MOVE_SCRIPT);
  assert.deepEqual(a.slice(4), ["$(id)", "The command failed", "Press any key to close", "create-project", "--profile=work"]);
  assert.equal(M.createArgs(M.checkCommand("create; rm -rf x", "/home/u")), null);
});

test("the cursor finds its project again after the rows change", () => {
  const before = M.view(M.parse(sample), { now: NOW }).flat;
  const path = before[1].path;
  const after = M.view(M.parse(sample + "\n" + P("personal", "aaa")), { now: NOW }).flat;
  assert.notEqual(after[1].path, path);
  assert.equal(after[M.rowOf(after, path)].path, path);
  assert.equal(M.rowOf(after, "work/gone"), -1);
  assert.equal(M.rowOf(after, ""), -1);
  assert.equal(M.rowOf([], path), -1);
});

test("only whole hints are shown in the room there is", () => {
  const fit = w => M.fitHints("one \u00b7 two \u00b7 three", w, s => s.length);
  assert.equal(fit(17), "one \u00b7 two \u00b7 three");
  assert.equal(fit(16), "one \u00b7 two");
  assert.equal(fit(3), "one");
  assert.equal(fit(2), "");
  assert.equal(fit(-5), "");
});

test("a note beside the project itself is out of date", () => {
  const g = M.parse(sample + "\nM\twork\tapi\tmacbook\t1700000000\nM\twork\told\tmacbook\t1700000000");
  assert.deepEqual(g.find(x => x.name === "work").moved, [{ name: "old", to: "macbook", at: 1700000000 }]);
});

test("where a moved project is, and whether it can come back", () => {
  const g = M.parse("M\twork\ta\ttwo\t5\nM\twork\tb\ttwo\t5\nM\twork\tc\ttwo\t5\nM\twork\td\tfour\t5");
  const known = M.away("H\ttwo\tup\nH\tthree\tdown\nH\t-x\tup\nW\twork/a\ttwo\there\nW\twork/b\tthree\tunknown\nW\twork/c\ttwo\tgone");
  assert.deepEqual(known.hosts, { two: "up", three: "down" });
  const notes = M.view(g, { away: known }).groups[0].moved;
  assert.deepEqual(notes.map(n => [n.name, n.on, n.state]), [["a", "two", "here"], ["b", "three", "unknown"], ["c", "two", "gone"], ["d", "four", "unknown"]]);
  assert.deepEqual(notes.map(n => M.canBring(n, ["two", "three"], known)), [true, false, false, false]);
  // Before the machines have answered, a note is taken at its word.
  assert.equal(M.canBring(M.view(g, {}).groups[0].moved[0], ["two"], M.away("")), true);
  assert.deepEqual(names(M.view(g, { away: known, filter: "three" })), ["work:b>two"]);
  assert.equal(M.view(g, { filter: "away" }).groups[0].moved.length, 4);
  assert.equal(M.view(g, {}).flat.length, 0);
});

test("installed parts go with their project, leftovers on their own", () => {
  const p = M.parts("I\twork/api\tjob\trunning\tapi.timer\t0\nI\twork/api\tcommand\t\tapi\t1\nO\twork/old\tjob\toff\told.service\nI\twork/api\tvirus\t\tx\t0\nI\t../x\tjob\ton\ty\t0\njunk");
  assert.deepEqual(p.byPath["p:work/api"], [{ type: "job", state: "running", name: "api.timer", hand: false }, { type: "command", state: "", name: "api", hand: true }]);
  assert.deepEqual(p.left, [{ type: "job", state: "off", name: "old.service", hand: false, path: "work/old" }]);
  const v = M.view(M.parse(sample), { parts: p.byPath });
  assert.ok(v.cols.parts);
  assert.deepEqual(M.view(M.parse(sample), { parts: p.byPath, filter: "installed" }).flat.map(x => x.name), ["api"]);
  assert.equal(M.partsState([{ state: "off" }, { state: "failed" }, { state: "on" }]), "failed");
  assert.equal(M.partsState([]), "");
});

test("a move's plan is read, bounded, and asks only about what it can change", () => {
  const plan = M.movePlan('{"parts":[{"type":"job","name":"a.timer","state":"on","hand":false},{"type":"x","name":"y"},null],"busy":["ba\\u0007sh"],"sizeKb":10,"skipKb":4}');
  assert.deepEqual(plan, { parts: [{ type: "job", name: "a.timer", state: "on", hand: false }], blind: false, busy: ["bash"], sizeKb: 10, skipKb: 4 });
  assert.ok(M.asksParts(plan));
  assert.equal(M.asksParts({ parts: [{ hand: true }] }), false);
  for (const bad of ["", "null", "[]", '{"parts":3}', "ssh: no"]) assert.equal(M.movePlan(bad), null, bad);
});

test("the built-in mover gets every choice, and nothing unfit", () => {
  const m = { path: "work/api", from: "", to: "two", parts: "setup", nobuild: true, busy: true };
  assert.deepEqual(M.projectMoveArgs("/p/move", "/r", "~/R", m, "one").slice(7),
    ["/p/move", "run", "/r", "~/R", "work/api", "", "two", "one", "setup", "nobuild", "busy-ok"]);
  assert.deepEqual(M.projectMoveArgs("/p/move", "/r", "~/R", { path: "work/api", from: "two", to: "", parts: "leave" }, "one").slice(11),
    ["work/api", "two", "", "one", "leave", "all"].slice(0));
  for (const bad of [{ path: "work/$(x)" }, { to: null }, { to: "-o" }, { parts: "" }, { from: "three" }])
    assert.equal(M.projectMoveArgs("/p/move", "/r", "~/R", { ...m, ...bad }, "one"), null, JSON.stringify(bad));
});

test("keys on the move card", () => {
  const key = (k, mods) => M.keyAction("move", k, mods || {}, true);
  assert.deepEqual(["Return", "Escape", "Tab", "Backtab", "1", "3", "B", "Down"].map(k => key(k)),
    ["yes", "no", "next-target", "previous-target", "parts-1", "parts-3", "build", "none"]);
  assert.equal(M.keyAction("list", "M", { ctrl: true }, true), "move");
  assert.equal(M.keyAction("list", "M", {}, true), "");
});

test("version comes from the manifest", () => {
  assert.equal(M.version('{"version":"0.12.0"}'), "0.12.0");
  for (const bad of ["", "{}", '{"version":"<b>"}']) assert.equal(M.version(bad), "");
});
