#!/usr/bin/env bash
# The tilde in a root is for the programs to expand, not this shell.
# shellcheck disable=SC2088
#
# Moves between this machine and a made-up second one: a folder with its own
# home, reached through an ssh that only changes HOME. Run by tests/run.sh.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
t=$(mktemp -d); trap 'chmod -R u+w "$t"; rm -rf "$t"' EXIT
fail() { echo "move test failed: $*"; [[ -f $t/out ]] && cat "$t/out"; exit 1; }
mkdir -p "$t/one/Projects/work" "$t/two/Projects" "$t/shim" "$t/run"
cat >"$t/shim/ssh" <<'S'
#!/usr/bin/env bash
while [[ $1 == -* ]]; do if [[ $1 == -o ]]; then shift 2; else shift; fi; done
host=$1; shift
[[ $host == two ]] || { echo "ssh: no route to $host" >&2; exit 255; }
[[ -z ${BREAK:-} || "$*" != *"$BREAK"* ]] || exit 255
HOME=$T/two exec bash -c "$*"
S
# Jobs: what was asked of systemd, per machine, and a state to report.
cat >"$t/shim/systemctl" <<'S'
#!/usr/bin/env bash
echo "${HOME##*/} $*" >>"$T/systemctl.log"
[[ " $* " != *" show "* ]] || for u in "$@"; do case $u in *.service) printf 'Id=%s\nActiveState=inactive\nUnitFileState=static\n\n' "$u" ;;
  *.timer) printf 'Id=%s\nActiveState=active\nUnitFileState=enabled\n\n' "$u" ;; esac; done
S
cat >"$t/shim/omarchy" <<'S'
#!/usr/bin/env bash
echo "${HOME##*/} $*" >>"$T/omarchy.log"
S
cp "$t/shim/omarchy" "$t/shim/omarchy-shell"
chmod +x "$t/shim/"*
export T="$t" PATH="$t/shim:$PATH" XDG_RUNTIME_DIR="$t/run" HOME="$t/one"
unset XDG_STATE_HOME XDG_CACHE_HOME
move() { "$here/bin/project-move" run '~/Projects' '~/Projects' "$@" >"$t/out" 2>&1 </dev/null; }
list() { (cd "$1" && find . -printf '%p %y %m %l\n' | sort; find . -type f -print0 | sort -z | xargs -0 sha256sum); }
one="$t/one/Projects/work/app" two="$t/two/Projects/work/app"
make() {
  mkdir -p "$one/.git/objects" "$one/src" "$one/empty dir" "$one/locked" "$one/target/debug" "$one/src/target" "$one/node_modules/x"
  echo code >"$one/src/main file.rs"; echo obj >"$one/.git/objects/x"; chmod 444 "$one/.git/objects/x"
  ln -sfn "src/main file.rs" "$one/link"; ln -sfn /nowhere "$one/dangling"; echo '#!/bin/sh' >"$one/run"; chmod 755 "$one/run"
  echo k >"$one/locked/k"; chmod 555 "$one/locked"
  touch "$one/Cargo.toml" "$one/target/CACHEDIR.TAG" "$one/target/debug/big" "$one/src/target/notes"
  echo mine >"$one/node_modules/x/kept"   # no package.json beside it: not build output
  ln "$one/run" "$one/run2"
}

# There and back: every file, mode, link and empty folder the same.
make; want=$(cd "$one" && list .)
move work/app "" two one leave all || fail "out"
[[ ! -e $one && $(cd "$two" && list .) == "$want" ]] || fail "not the same after moving"
[[ $(cat "$one.moved-to-two") == "Moved to two on "* ]] || fail "no note"
move work/app two "" one leave all || fail "back"
[[ ! -e $two && $(cd "$one" && list .) == "$want" && ! -e $one.moved-to-two && -f $two.moved-to-one ]] || fail "not the same after coming back"
[[ -z $(find "$t/one" "$t/two" -name '.*.moving') ]] || fail "a partial copy is left"

# Never over a project that is there, never from nothing, never a strange name.
mkdir -p "$two"; echo theirs >"$two/f"
! move work/app "" two one leave all || fail "overwrote"
[[ $(cat "$two/f") == theirs && $(cd "$one" && list .) == "$want" ]] || fail "touched a folder it refused"
rm -rf "$two"
for bad in work/nope ../etc work/../app 'work/a b' work/.hidden 'work/$(id)' work/a/b; do ! move "$bad" "" two one leave all || fail "took $bad"; done
! move work/app "" three one leave all || fail "moved to a machine that is not there"
! move work/app "" -oProxyCommand=x one leave all || fail "took an option as a machine"
! move work/app two three one leave all || fail "moved between two other machines"
[[ $(cd "$one" && list .) == "$want" ]] || fail "a refused move changed the project"

# Build output is left out only when it looks like it and git keeps none of it.
git -C "$one" init -q; mkdir -p "$one/sub/target"; touch "$one/sub/Cargo.toml" "$one/sub/target/CACHEDIR.TAG" "$one/sub/target/tracked"
mkdir -p "$one/lib/target"; touch "$one/lib/Cargo.toml" "$one/lib/target/practice"
git -C "$one" add -f sub/target/tracked
move work/app "" two one leave nobuild || fail "nobuild"
[[ ! -e $two/target && -f $two/src/target/notes && -f $two/node_modules/x/kept && -f $two/sub/target/tracked && -f $two/lib/target/practice && ! -e $one ]] || fail "left out the wrong things"
move work/app two "" one leave all || fail "nobuild back"

# A copy cut off: the original stays, its jobs run again, and the next try works.
units="$t/one/.config/systemd/user"; mkdir -p "$units/app.service.d" "$t/one/.local/bin" "$t/one/.local/share/applications" "$t/one/.config/omarchy/plugins"
printf '[Service]\nWorkingDirectory=%%h/Projects/work/app\nExecStart=%%h/.local/bin/app-run\n' >"$units/app.service"
printf '[Service]\nEnvironment=A=1\n' >"$units/app.service.d/o.conf"
printf '[Timer]\nOnCalendar=daily\n' >"$units/app.timer"
printf '[Service]\nExecStart=%%h/.local/bin/app-run now\n' >"$units/by-command.service"
printf '[Service]\n# %%h/Projects/work/app\nExecStart=/bin/true %%h/Projects/work/apple\n' >"$units/other.service"
ln -s "$one/run" "$t/one/.local/bin/app-run"; printf '#!/bin/sh\ncd "$HOME/Projects/work/app"\n' >"$t/one/.local/bin/own-script"
printf '[Desktop Entry]\nExec="%s/run"\n' "$one" >"$t/one/.local/share/applications/app.desktop"
ln -s "$one" "$t/one/.config/omarchy/plugins/me.app"
echo '{"bar":{"layout":{"right":[{"id":"me.app","size":3}]}}}' >"$t/one/.config/omarchy/shell.json"
want=$(cd "$one" && list .)
: >"$t/systemctl.log"
! BREAK="--server" move work/app "" two one setup all || fail "said a broken copy worked"
[[ $(cd "$one" && list .) == "$want" && ! -e $two && -L $t/one/.local/bin/app-run ]] || fail "a broken copy changed something"
grep -q '^one --user stop app.timer' "$t/systemctl.log" && grep -q '^one --user start app.timer$' "$t/systemctl.log" || fail "jobs not started again"

# A copy that came out wrong: seen when compared, and the original stays.
cat >"$t/shim/rsync" <<'S'
#!/usr/bin/env bash
/usr/bin/rsync "$@"; s=$?
[[ " $* " == *" --info=progress2 "* ]] && echo rot >>"$T/two/Projects/work/.app.moving/Cargo.toml"
exit $s
S
chmod +x "$t/shim/rsync"
! move work/app "" two one leave all || fail "did not see a wrong copy"
[[ $(cd "$one" && list .) == "$want" && ! -e $two ]] || fail "a wrong copy changed something"
grep -q 'Cargo.toml' "$t/out" || fail "did not name the wrong file"
rm "$t/shim/rsync"

# What is installed: found, and told from what only looks alike.
parts=$("$here/bin/project-parts" list '~/Projects' | cut -f2- | sort)
[[ $parts == "$(printf 'work/app\tapp\t\tapp.desktop\t0\nwork/app\tcommand\t\tapp-run\t0\nwork/app\tcommand\t\town-script\t1\nwork/app\tjob\toff\tapp.service\t0\nwork/app\tjob\toff\tby-command.service\t0\nwork/app\tjob\trunning\tapp.timer\t0\nwork/app\tplugin\ton\tme.app\t0\nwork/apple\tjob\toff\tother.service' | sort)" ]] || { echo "$parts"; fail "parts"; }

# Set up there: gone here, the same there, and its state with it.
move work/app "" two one setup all || fail "setup"
[[ ! -e $units/app.service && ! -e $units/app.timer && ! -e $units/app.service.d && -e $units/other.service && ! -L $t/one/.local/bin/app-run && -e $t/one/.local/bin/own-script ]] || fail "parts not removed"
u2="$t/two/.config/systemd/user"
[[ -f $u2/app.service && -f $u2/app.timer && -f $u2/app.service.d/o.conf && $(readlink "$t/two/.local/bin/app-run") == "$two/run" ]] || fail "parts not set up"
grep -qF "Exec=\"$two/run\"" "$t/two/.local/share/applications/app.desktop" || fail "launcher names the old folder"
grep -q '^two --user enable app.timer$' "$t/systemctl.log" && grep -q '^two --user start app.timer$' "$t/systemctl.log" || fail "timer not on"
! grep -q '^two .*enable app.service' "$t/systemctl.log" || fail "turned on a job that was off"
grep -q '^two plugin enable me.app --section right$' "$t/omarchy.log" && grep -q '^two bar set me.app size 3 --json$' "$t/omarchy.log" || fail "plugin settings"
grep -q 'By hand on one: command own-script' "$t/out" || fail "own script not mentioned"

# Switched off on leaving: kept, and put back when the project is set up again.
move work/app two "" one off all || fail "off"
[[ ! -e $u2/app.service && ! -e $units/app.service && -d $one ]] || fail "off"
move work/app "" two one setup all || fail "return"
[[ -f $u2/app.service && -L $t/two/.local/bin/app-run ]] || fail "parts not put back"
# Only what was switched off: a part deleted over there in between stays deleted.
move work/app two "" one setup all && move work/app "" two one setup all || fail "round trip"
rm "$t/two/.local/share/applications/app.desktop"
move work/app two "" one setup all || fail "back again"
[[ ! -e $t/one/.local/share/applications/app.desktop && -f $units/app.service ]] || fail "brought back a deleted part"
move work/app "" two one setup all || fail "out again"
# A file that is already there and different stays.
mkdir -p "$units"; echo different >"$units/app.timer"
move work/app two "" one setup all || fail "setup over"
[[ $(cat "$units/app.timer") == different ]] || fail "overwrote a unit"
grep -q 'By hand: job app.timer' "$t/out" || fail "did not say so"

# A program working in the project: asked about first.
(cd "$one" && exec sleep 30) & sleeper=$!
sleep 0.3
! move work/app "" two one leave all || fail "moved a project in use"
grep -q 'In use on one by: sleep' "$t/out" || fail "in use"
move work/app "" two one leave all busy-ok || fail "busy-ok"
kill "$sleeper"

# Where it is now: seen there, moved on, gone, or not known.
away() { "$here/bin/projects-scan" away '~/Projects' '~/Projects' "$@" | sort; }
[[ $(away two three) == $'H\tthree\tdown\nH\ttwo\tup\nW\twork/app\ttwo\there' ]] || fail "away"
mv "$two" "$t/elsewhere"; touch "$two.moved-to-three"
[[ $(away two three | tail -n 1) == $'W\twork/app\tthree\tunknown' ]] || fail "moved on"
rm "$two.moved-to-three"
[[ $(away two | tail -n 1) == $'W\twork/app\ttwo\tgone' ]] || fail "gone"
echo "move tests passed"
