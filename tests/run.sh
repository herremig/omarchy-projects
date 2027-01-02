#!/usr/bin/env bash
# Regression checks for Projects. Run: tests/run.sh
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"

node --test "$here/tests/model.test.mjs"
python3 -I -c 'import json, sys; [json.load(open(p)) for p in sys.argv[1:]]' "$here"/i18n/*.json "$here/manifest.json"
bash -n "$here/bin/projects-scan"
bash -n "$here/bin/open-markdown"
bash -n "$here/bin/open-terminal"
bash -n "$here/bin/project-archive"
bash -n "$here/bin/project-pin"
bash -n "$here/bin/project-move"
python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$here/bin/project-parts"
# Lint the scripts where shellcheck is installed; CI always has it.
if command -v shellcheck >/dev/null 2>&1; then grep -lE '^#!.*bash' "$here"/bin/* "$here"/tests/*.sh | xargs shellcheck -S warning; fi
# A README opens with the handler for markdown, whatever its contents look like.
shim=$(mktemp -d)
printf '#!/bin/sh\necho viewer.desktop\n' > "$shim/xdg-mime"; printf '#!/bin/sh\n' > "$shim/gtk-launch"; chmod +x "$shim"/*
[[ $(PATH="$shim:$PATH" "$here/bin/open-markdown" --print "$here/README.md") == "gtk-launch viewer.desktop $here/README.md" ]]
printf '#!/bin/sh\necho "evil;rm.desktop x"\n' > "$shim/xdg-mime"
[[ $(PATH="$shim:$PATH" "$here/bin/open-markdown" --print "$here/README.md") != gtk-launch* ]]
! "$here/bin/open-markdown" --print "$here/nope.md" 2>/dev/null

# A running Ghostty is asked for a window itself, or it loses the folder.
term() { printf '#!/bin/sh\necho %s\n' "$1" >"$shim/xdg-terminal-exec"; printf '#!/bin/sh\necho b %s\n' "$2" >"$shim/busctl"
  chmod +x "$shim"/*; PATH="$shim:$PATH" "$here/bin/open-terminal" --print "$here"; }
[[ $(term com.mitchellh.ghostty.desktop true) == "ghostty +new-window --working-directory=$here" ]]
[[ $(term com.mitchellh.ghostty.desktop false) == "omarchy-launch-terminal --dir=$here" ]]
[[ $(term foot.desktop true) == "omarchy-launch-terminal --dir=$here" ]]
if "$here/bin/open-terminal" --print "$here/nope" 2>/dev/null; then echo "open-terminal took a missing folder" >&2; exit 1; fi
rm -rf "$shim"

# Folder and branch names are untrusted: the only Text in the panel is
# panel/PanelText.qml, which fixes textFormat; every file draws text through it.
texts=$(cat "$here"/BarWidget.qml "$here"/panel/*.qml | grep -cE '(^|[^A-Za-z])Text \{')
[[ $texts -eq 1 ]] || { echo "the panel must draw text with PanelText, found $texts bare Text items"; exit 1; }
grep -A1 '^Text {' "$here/panel/PanelText.qml" | grep -q 'textFormat: Text.PlainText'
# Each file reaches the widget through its own ctl, never an id from another file.
# (An `if`, since `set -e` lets a failing `! command` pass.)
ids=$(grep -oE '\bid: [A-Za-z]+' "$here/BarWidget.qml" | cut -d' ' -f2 | paste -sd'|')
if grep -nE "(^|[^.A-Za-z_])($ids)\." "$here"/panel/*.qml | grep -vE '^[^:]*:[0-9]+: *//'; then
  echo "a panel file uses an id that only BarWidget.qml has"; exit 1
fi

# The scanner against a made-up tree, hostile names included.
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/root/work/api" "$tmp/root/work/.hidden" "$tmp/root/.secret/x" "$tmp/root/play/<b>bold" "$tmp/root/empty" "$tmp/root/work/tab	name"
touch "$tmp/root/work/api/package.json" "$tmp/root/work/api/README.md" "$tmp/root/loose.txt"
out=$(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root" | sort)
grep -q $'^G\tempty$' <<<"$out"
grep -q $'^P\twork\tapi\t[0-9]*\t0\t\t0\t-1\t-1\tnode\tREADME.md\t0\t$' <<<"$out"
grep -q $'^P\tplay\t<b>bold\t[0-9]*\t0\t\t0\t-1\t-1\tfolder\t\t0\t$' <<<"$out"
grep -q $'^P\tplay\t<b>bold\t' <<<"$out"
! grep -q 'hidden\|secret\|loose\|name' <<<"$out"
# What kind a project is: the top folder, then where a larger one keeps its code.
kinds="$tmp/kinds"; mkdir -p "$kinds/k/plugin" "$kinds/k/mono/apps/site" "$kinds/k/mono/docs" "$kinds/k/notes" "$kinds/k/tools/scripts"
touch "$kinds/k/plugin/Main.qml" "$kinds/k/plugin/README.md" "$kinds/k/mono/README.md" "$kinds/k/mono/apps/site/package.json" \
  "$kinds/k/notes/plan.md" "$kinds/k/tools/README.md" "$kinds/k/tools/scripts/run.sh"
kout=$(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$kinds" | awk -F'\t' '$1 == "P" { print $3 "=" $10 }' | sort | tr '\n' ' ')
[[ $kout == "mono=node notes=docs plugin=qml tools=shell " ]] || { echo "kinds: $kout"; exit 1; }
sizes=$(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" sizes "$tmp/root" 0)
grep -q $'^S\twork/api\t[0-9]*$' <<<"$sizes"
[[ -z $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" sizes "$tmp/root" 600) ]]
[[ $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" cached "$tmp/root" | grep -c '^[GPS]') -ge 5 ]]
[[ -z $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" cached "$tmp/other") ]]
touch "$tmp/root/work/old.moved-to-laptop"
grep -q $'^M\twork\told\tlaptop\t[0-9]*$' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
# The remote side of a scan, as SSH would run it: this file on bash's stdin.
remote=$(cd "$tmp" && HOME="$tmp/root/.." bash -s -- remote-meta "$tmp/root" < "$here/bin/projects-scan")
grep -q $'^P\twork\tapi\t' <<<"$remote"
[[ $(tail -n 1 <<<"$remote") == T$'\t'* ]]
# A host that reads as an ssh option is refused.
! "$here/bin/projects-scan" meta "$tmp/root" '-oProxyCommand=true' 2>/dev/null
# The move runner: runs the command with its arguments, reports, never evals.
script=$(node -e 'const fs=require("fs");const src=fs.readFileSync(process.argv[1],"utf8").replace(".pragma library","");process.stdout.write(new Function(src+";return MOVE_SCRIPT")())' "$here/Model.js")
ran=$(PATH="$tmp:$PATH" bash -c "$script" move 'OK $(touch '"$tmp"'/pwned)' FAIL KEY printf '%s|' 'a b' '$(id)' </dev/null)
grep -q 'a b|$(id)|' <<<"$ran" && grep -q 'OK $(touch' <<<"$ran" && [[ ! -e $tmp/pwned ]]
ran=$(bash -c "$script" move OK FAIL KEY false </dev/null)
grep -q 'FAIL (1)' <<<"$ran"
# git state: a repository without a remote, then with one.
git -C "$tmp/root/work/api" init -q 2>/dev/null
touch "$tmp/root/work/api/index.html"
grep -q $'^P\twork\tapi\t.*\tREADME.md\t0\tindex.html$' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
git -C "$tmp/root/work/api" remote add origin https://example.invalid/x.git
grep -q $'^P\twork\tapi\t[0-9]*\t1\t.*\tREADME.md\t1\tindex.html$' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
# A commit on a branch that was never pushed has no upstream to be ahead of, and still counts as unpushed.
git -C "$tmp/root/work/api" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m one
out=$(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
grep -q $'^P\twork\tapi\t[0-9]*\t1\t[^\t]*\t[0-9]*\t-1\t-1\t.*\tindex.html$' <<<"$out"
grep -q $'^U\twork/api\t1$' <<<"$out"
[[ $(grep -c '^U' <<<"$out") -eq 1 ]]
# git status that does not answer in time is unknown (-1), not clean.
mkdir "$tmp/slow"; real_timeout=$(command -v timeout)
printf '#!/bin/sh\ncase "$*" in *status*) exit 124 ;; esac\nexec %s "$@"\n' "$real_timeout" >"$tmp/slow/timeout"; chmod +x "$tmp/slow/timeout"
grep -q $'^P\twork\tapi\t[0-9]*\t1\t[^\t]*\t-1\t' < <(PATH="$tmp/slow:$PATH" XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
# checks: run once per project, again only when something in it changed.
cat >"$tmp/checker" <<'CHECK'
#!/usr/bin/env bash
echo run >>"$COUNT"
echo "checked: 1"
[[ -f ${@: -1}/README.md ]] || echo "   1  Missing README.md"
[[ ${@: -1} == */empty/* ]] && exit 3
exit 0
CHECK
chmod +x "$tmp/checker"
mkdir -p "$tmp/root/empty/broken"
export COUNT="$tmp/count"
cscan() { XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" checks "$tmp/root" "$@" | sort; }
out=$(cscan "$tmp/checker" --summary)
grep -q $'^C\twork/api\tok\t0$' <<<"$out"
grep -q $'^C\tplay/<b>bold\tfindings\t1$' <<<"$out"
grep -q $'^C\tempty/broken\tfailed\t' <<<"$out"
[[ $(wc -l <"$COUNT") -eq 3 ]]
[[ $(cscan "$tmp/checker" --summary) == "$out" ]]
[[ $(wc -l <"$COUNT") -eq 3 ]]
grep -q $'^C\twork/api\tok\t0$' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" cached "$tmp/root")
[[ $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" show-check "$tmp/root" play '<b>bold') == $'checked: 1\n   1  Missing README.md' ]]
! XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" show-check "$tmp/root" .. api 2>/dev/null
[[ -z $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" show-check "$tmp/root" work nope) ]]
sleep 1.1
rm "$tmp/root/work/api/README.md"
grep -q $'^C\twork/api\tfindings\t1$' <<<"$(cscan "$tmp/checker" --summary)"
[[ $(wc -l <"$COUNT") -eq 4 ]]
mkdir "$tmp/root/work/api/sub"; sleep 1.1; touch "$tmp/root/work/api/sub/deep.txt"
cscan "$tmp/checker" --summary >/dev/null
[[ $(wc -l <"$COUNT") -eq 5 ]]
# In a git repository, what git ignores is not work: it neither runs the check again nor counts as activity.
printf 'build/\n' >"$tmp/root/work/api/.gitignore"
cscan "$tmp/checker" --summary >/dev/null
[[ $(wc -l <"$COUNT") -eq 6 ]]
mkdir "$tmp/root/work/api/build"; touch -d '+2 days' "$tmp/root/work/api/build/out.bin"
cscan "$tmp/checker" --summary >/dev/null
[[ $(wc -l <"$COUNT") -eq 6 ]]
active=$(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root" | awk -F'\t' '$1 == "P" && $3 == "api" { print $4 }')
(( active <= $(date +%s) + 60 ))
rm "$tmp/root/work/api/index.html"
cscan "$tmp/checker" --summary >/dev/null
[[ $(wc -l <"$COUNT") -eq 7 ]]
# Another command checks everything again; none clears the results.
cscan "$tmp/checker" >/dev/null
[[ $(wc -l <"$COUNT") -eq 10 ]]
[[ -z $(cscan) ]]
[[ $(cscan "$tmp/no-such-checker") == $'E\tcheck-missing' ]]
! grep -q $'^C\t' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" cached "$tmp/root")
# pins: one line per pinned project and machine; pinning again unpins; odd names are refused.
pin() { XDG_STATE_HOME="$tmp/state" "$here/bin/project-pin" "$@" 2>/dev/null; }
pin "" work/api && pin laptop work/api && pin "" 'play/<b>bold'
[[ $(cat "$tmp/state/herremig.projects/pinned") == $'\twork/api\nlaptop\twork/api\n\tplay/<b>bold' ]]
pin "" work/api
[[ $(cat "$tmp/state/herremig.projects/pinned") == $'laptop\twork/api\n\tplay/<b>bold' ]]
! pin "" ../etc; ! pin "" work/a/b; ! pin "" 'work/.hidden'; ! pin '-oX' work/api; ! pin "" $'work/a\tb'; ! pin ""
[[ $(wc -l <"$tmp/state/herremig.projects/pinned") -eq 2 ]]
! compgen -G "$tmp/state/herremig.projects/pinned.*" >/dev/null
# archive: zipped, checked, then removed; anything doubtful leaves the project.
arch() { "$here/bin/project-archive" "$tmp/root" "$@" 2>&1; }
p="$tmp/root/work/old"
mkdir -p "$p/.git/objects" "$p/empty dir" "$p/sub" "$tmp/archive"
echo one >"$p/a file.txt"; echo two >"$p/sub/.hidden"; echo obj >"$p/.git/objects/x"; ln -s "a file.txt" "$p/link"
want=$(cd "$tmp/root/work" && find old | sort)
! arch work/old "$tmp/nope" >/dev/null; [[ -d $p ]]
! arch work/../old "$tmp/archive" >/dev/null
! arch work/missing "$tmp/archive" >/dev/null
! arch work/old "$tmp/root/work" >/dev/null; [[ -d $p ]]
arch work/old "$tmp/archive" | grep -q '^Archived 9 entries'
[[ ! -e $p && -f $tmp/archive/work/old.zip ]]
mkdir "$tmp/back" && (cd "$tmp/back" && unzip -q "$tmp/archive/work/old.zip")
[[ $(cd "$tmp/back" && find old | sort) == "$want" ]]
[[ $(cat "$tmp/back/old/sub/.hidden") == two && -L $tmp/back/old/link && -d "$tmp/back/old/empty dir" ]]
# Never over an archive that is already there.
mkdir -p "$p"; echo new >"$p/n"
! arch work/old "$tmp/archive" >/dev/null; [[ -f $p/n ]]
! compgen -G "$tmp/archive/work/.*partial*" >/dev/null
rm -rf "$p"
"$here/tests/move.sh"
echo "all tests passed"
