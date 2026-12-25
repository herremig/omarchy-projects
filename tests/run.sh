#!/usr/bin/env bash
# Regression checks for Projects. Run: tests/run.sh
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"

node --test "$here/tests/model.test.mjs"
python3 -I -c 'import json, sys; [json.load(open(p)) for p in sys.argv[1:]]' "$here"/i18n/*.json "$here/manifest.json"
bash -n "$here/bin/projects-scan"
bash -n "$here/bin/open-markdown"
# A README opens with the handler for markdown, whatever its contents look like.
shim=$(mktemp -d)
printf '#!/bin/sh\necho viewer.desktop\n' > "$shim/xdg-mime"; printf '#!/bin/sh\n' > "$shim/gtk-launch"; chmod +x "$shim"/*
[[ $(PATH="$shim:$PATH" "$here/bin/open-markdown" --print "$here/README.md") == "gtk-launch viewer.desktop $here/README.md" ]]
printf '#!/bin/sh\necho "evil;rm.desktop x"\n' > "$shim/xdg-mime"
[[ $(PATH="$shim:$PATH" "$here/bin/open-markdown" --print "$here/README.md") != gtk-launch* ]]
! "$here/bin/open-markdown" --print "$here/nope.md" 2>/dev/null
rm -rf "$shim"

# Folder and branch names are untrusted: the only Text in the panel is the
# PlainText component, which fixes textFormat.
texts=$(grep -cE '(^|[^A-Za-z])Text \{' "$here/BarWidget.qml")
[[ $texts -eq 1 ]] || { echo "BarWidget.qml must use PlainText, found $texts bare Text items"; exit 1; }
grep -q 'component PlainText: Text {' "$here/BarWidget.qml"
grep -A1 'component PlainText: Text {' "$here/BarWidget.qml" | grep -q 'textFormat: Text.PlainText'

# The scanner against a made-up tree, hostile names included.
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/root/work/api" "$tmp/root/work/.hidden" "$tmp/root/.secret/x" "$tmp/root/play/<b>bold" "$tmp/root/empty" "$tmp/root/work/tab	name"
touch "$tmp/root/work/api/package.json" "$tmp/root/work/api/README.md" "$tmp/root/loose.txt"
out=$(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root" | sort)
grep -q $'^G\tempty$' <<<"$out"
grep -q $'^P\twork\tapi\t[0-9]*\t0\t\t0\t-1\t-1\tnode\tREADME.md\t0$' <<<"$out"
grep -q $'^P\tplay\t<b>bold\t[0-9]*\t0\t\t0\t-1\t-1\tfolder\t\t0$' <<<"$out"
grep -q $'^P\tplay\t<b>bold\t' <<<"$out"
! grep -q 'hidden\|secret\|loose\|name' <<<"$out"
sizes=$(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" sizes "$tmp/root" 0)
grep -q $'^S\twork/api\t[0-9]*$' <<<"$sizes"
[[ -z $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" sizes "$tmp/root" 600) ]]
[[ $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" cached "$tmp/root" | grep -c '^[GPS]') -ge 5 ]]
[[ -z $(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" cached "$tmp/other") ]]
touch "$tmp/root/work/old.moved-to-laptop"
grep -q $'^M\twork\told\tlaptop$' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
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
grep -q $'^P\twork\tapi\t.*\tREADME.md\t0$' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
git -C "$tmp/root/work/api" remote add origin https://example.invalid/x.git
grep -q $'^P\twork\tapi\t[0-9]*\t1\t.*\tREADME.md\t1$' < <(XDG_CACHE_HOME="$tmp/cache" "$here/bin/projects-scan" meta "$tmp/root")
echo "all tests passed"
