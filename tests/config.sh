#!/bin/sh
# Runs ./mgitstatus with settings in a throwaway global git config, never the real one.
# Usage: tests/config.sh [path to mgitstatus]
set -eu
cd "$(dirname "$0")/.."
bin=$(cd "$(dirname "${1:-./mgitstatus}")" && pwd)/$(basename "${1:-./mgitstatus}")
R=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$R"' EXIT
export HOME="$R/home" GIT_CONFIG_NOSYSTEM=1
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_DIR || true
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
mkdir -p "$HOME/Code" "$R/else/here"
fail(){ echo "fail: $1"; exit 1; }
# Replaces the user's settings with the lines given.
settings(){ { echo "[mgitstatus]"; for line in "$@"; do printf '\t%s\n' "$line"; done; } > "$HOME/.gitconfig"; }
# expect NAME STATUS OUTPUT ARGS...: runs the program and compares stdout and the exit status.
expect(){
  name=$1; status=$2; want=$3; shift 3; code=0
  got=$("$bin" "$@" 2>"$R/err") || code=$?
  [ "$got" = "$want" ] || fail "$name: printed '$got', not '$want' ($(cat "$R/err"))"
  [ "$code" = "$status" ] || fail "$name: exited $code, not $status ($(cat "$R/err"))"
}
errs(){ grep -q -e "$1" "$R/err" || fail "$name: stderr has no '$1': $(cat "$R/err")"; }
# Nothing on stderr but the summary line.
quiet(){ if grep -qv '^mgitstatus: [0-9]* repositor' "$R/err"; then fail "$name: unexpected stderr: $(cat "$R/err")"; fi; }

# A clean repository with an upstream, one with an untracked file, and one three levels down.
up="$R/up.git"; git init -q --bare "$up"
mk(){ git -c init.defaultBranch=main init -q "$1"; (cd "$1"; echo a > a; git add a; git commit -qm one; git remote add origin "$up"; git push -qfu origin main); }
C="$HOME/Code"
mk "$C/clean"; cp -R "$C/clean" "$C/new"; echo n > "$C/new/n"; mkdir -p "$C/a/b"; cp -R "$C/clean" "$C/a/b/deep"
mkdir "$C/skip"; cp -R "$C/new" "$C/skip/one"; cp -R "$C/new" "$C/skip/two"
cp -R "$C/clean" "$R/else/here/local"
cd "$R/else/here"
clean="$C/clean: ok"; new="$C/new: Untracked files"; one="$C/skip/one: Untracked files"; two="$C/skip/two: Untracked files"; deep="$C/a/b/deep: ok"
nl='
'

# Scan roots.
settings
expect "no roots configured" 0 "local: ok"
settings "root = ~/Code"
expect "a configured root" 1 "$clean$nl$new$nl$one$nl$two"
expect "a named directory replaces configured roots" 0 "local: ok" .
settings "root = ~/Code/clean" "root = $C/new"
expect "several roots" 1 "$clean$nl$new"
settings "root = ~/Code/gone" "root = ~/Code/clean"
expect "a missing root" 1 "$clean"; errs "$C/gone: No such file"
expect "remotes uses configured roots" 1 "$C/clean: origin $up" remotes

# Excludes.
settings "root = ~/Code" "exclude = new" "exclude = ~/Code/skip/one"
expect "configured excludes" 1 "$clean$nl$two"
expect "--exclude adds to configured excludes" 0 "$clean" --exclude skip
settings "exclude = local"
expect "configured excludes apply to a named directory" 0 "" .

# Depth.
settings "root = ~/Code" "depth = 3" "exclude = skip" "exclude = new"
expect "configured depth" 0 "$deep$nl$clean"; quiet
expect "--depth beats configured depth" 0 "$clean" --depth 2
settings "root = ~/Code/clean" "root = ~/Code" "depth = 3"
expect "--no-depth beats configured depth" 0 "$clean" --no-depth; quiet
expect "--no-depth with --depth" 2 "" --no-depth --depth 3

# The depth message follows the warn setting.
settings "warn = true"
warned="$C/a: not a git repo$nl$C/a/b: not a git repo$nl$new"
expect "warn = true" 1 "$warned" -d 1 "$C/a" "$C/new"; errs "stopped at depth 1"
expect "--no-warn beats warn = true" 1 "$new" -d 1 --no-warn "$C/a" "$C/new"; quiet
settings
expect "no depth message by default" 1 "$new" -d 1 "$C/a" "$C/new"; quiet

# Bad settings.
settings "depth = lots" "root = Code"
expect "invalid values" 2 ""; errs "mgitstatus.depth"; errs "mgitstatus.root"
expect "invalid values with remotes" 2 "" remotes
expect "--no-config skips invalid values" 0 "local: ok" --no-config; quiet
settings "brnch = true"
expect "an unknown setting" 0 "local: ok"; errs "mgitstatus.brnch"
expect "--no-config skips unknown settings" 0 "local: ok" --no-config; quiet
echo "[mgitstatus" > "$HOME/.gitconfig"
expect "an unreadable git config" 2 ""; errs "git config"
settings "ignore = true"
expect "ignore set for the user" 0 "local: ok"; quiet

echo "ok: roots, excludes, depth and bad settings"

# Switches: each setting works in both directions, and its flag beats it in both directions.
# both KEY ARGS_ON ARGS_OFF WANT_ON WANT_OFF [EXTRA...]: `on` is the outcome of KEY = true.
S="$R/s"; mk "$S"; echo n > "$S/n"; echo x >> "$S/a"; git -C "$S" branch solo
mk "$R/w"; (cd "$R/w"; echo b > a; git commit -qam two; git push -q; git reset -q --hard HEAD~1; git update-ref refs/remotes/origin/main "$(git -C "$up" rev-parse main)")
mk "$R/p"; (cd "$R/p"; echo c > a; git commit -qam three; echo d > a; git stash -q); mkdir "$R/plain"
runs(){ "$bin" "$@" 2>"$R/err" || true; }
both(){
  key=$1; on=$2; off=$3; dir=$4; shift 4
  settings; yes=$(runs "$on" "$@" "$dir"); no=$(runs "$off" "$@" "$dir"); plain=$(runs "$@" "$dir")
  [ "$yes" != "$no" ] || fail "$on and $off print the same: '$yes'"
  [ "$plain" = "$yes" ] || [ "$plain" = "$no" ] || fail "$key: the default is neither on nor off"
  settings "$key = true"
  [ "$(runs "$@" "$dir")" = "$yes" ] || fail "$key = true is not like $on"
  [ "$(runs "$off" "$@" "$dir")" = "$no" ] || fail "$off does not beat $key = true"
  [ "$(runs --no-config "$@" "$dir")" = "$plain" ] || fail "--no-config does not ignore $key = true"
  settings "$key = false"
  [ "$(runs "$@" "$dir")" = "$no" ] || fail "$key = false is not like $off"
  [ "$(runs "$on" "$@" "$dir")" = "$yes" ] || fail "$on does not beat $key = false"
  [ "$(runs "$off" "$on" "$@" "$dir")" = "$yes" ] || fail "$on after $off should win"
}
both branch --branch --no-branch "$S"
both color --color --no-color "$S"
both ok --ok --no-ok "$C/clean"
both warn --warn --no-warn "$R/plain"
both flatten --flatten --no-flatten "$S"
both push --push --no-push "$R/p"
both pull --pull --no-pull "$R/w"
both upstream --upstream --no-upstream "$S"
both uncommitted --uncommitted --no-uncommitted "$S"
both untracked --untracked --no-untracked "$S"
both stashes --stashes --no-stashes "$R/p"
both counts --counts --no-counts "$R/p"
settings "warn = true"
expect "settings apply to remotes" 0 "$R/plain: not a git repo" remotes "$R/plain"
settings "ok = false"
expect "ok = false with --json" 0 "" --json .
# With two throttled fetches, streamed lines arrive at least 2 seconds apart, and held ones together.
# Each run has its own home and repositories, since a fetch changes them, so all can run at once.
# arrives LABEL together|apart SETTING ARGS...
arrives(){
  own="$R/arrives-$1"; how=$2; mkdir "$own"; printf '[mgitstatus]\n\t%s\n' "$3" > "$own/.gitconfig"; shift 3
  cp -R "$C/clean" "$own/one"; cp -R "$C/clean" "$own/two"
  got=$(HOME="$own" "$bin" -f --throttle 2 "$@" "$own/one" "$own/two" 2>/dev/null | {
    read -r _; t1=$(date +%s); read -r _; t2=$(date +%s)
    if [ $((t2 - t1)) -ge 2 ]; then echo apart; else echo together; fi
  })
  [ "$got" = "$how" ]
}
arrives 1 together "stream = false" & p1=$!
arrives 2 apart "stream = false" --stream & p2=$!
arrives 3 apart "stream = false" --no-config & p3=$!
arrives 4 apart "stream = true" & p4=$!
arrives 5 together "stream = true" --no-stream & p5=$!
wait $p1 || fail "stream = false still streams"
wait $p2 || fail "--stream does not beat stream = false"
wait $p3 || fail "--no-config does not ignore stream = false"
wait $p4 || fail "stream = true does not stream"
wait $p5 || fail "--no-stream does not beat stream = true"

# A terminal gets color unless it is turned off. script(1) takes its command differently on Linux.
tty(){ if [ "$(uname)" = Darwin ]; then script -q /dev/null "$bin" "$@" </dev/null || true; else script -qec "$bin $*" /dev/null </dev/null || true; fi; }
esc=$(printf '\033')
settings
case $(tty .) in *"$esc[1;"*) ;; *) fail "a terminal should get color" ;; esac
case $(tty --no-color .) in *"$esc[1;"*) fail "--no-color still colors in a terminal" ;; esac
settings "color = false"
case $(tty .) in *"$esc[1;"*) fail "color = false still colors in a terminal" ;; esac

# A repository's own config sets nothing for the scan, but can still hide the repository.
settings
git -C local config mgitstatus.ok false; git -C local config mgitstatus.depth lots; git -C local config mgitstatus.brnch 1
cd local
expect "repository-local settings" 0 ".: ok"; quiet
GIT_DIR="$PWD/.git" "$bin" --no-depth "$C/clean" > "$R/out" 2> "$R/err" || fail "GIT_DIR lets a repository's settings in: $(cat "$R/err")"
quiet; cd ..
git -C local config mgitstatus.ignore true
expect "--no-config respects mgitstatus.ignore" 0 "" --no-config
printf '[core]\n\texcludesFile = ~/ign\n' > "$HOME/.gitconfig"; echo n > "$HOME/ign"
expect "--no-config respects the global gitignore" 0 "$C/new: ok" --no-config "$C/new"

# A git that is missing, or too old for --show-scope, means no settings rather than no scan.
settings "root = ~/Code"; mkdir "$R/oldgit" "$R/nogit"
real=$(command -v git)
printf '#!/bin/sh\ncase "$*" in *--show-scope*) echo "error: unknown option" >&2; exit 129;; esac\nexec "%s" "$@"\n' "$real" > "$R/oldgit/git"; chmod +x "$R/oldgit/git"
real_path=$PATH
PATH="$R/oldgit:$real_path"
expect "an old git" 0 "$clean" "$C/clean"; errs "2.26"
expect "an old git with --no-config" 0 "$clean" --no-config "$C/clean"; quiet
PATH=$real_path
code=0; PATH="$R/nogit" "$bin" --no-depth "$C/clean" > "$R/out" 2> "$R/err" || code=$?
name="no git"; [ "$code" = 0 ] || fail "no git: exited $code: $(/bin/cat "$R/err")"

"$bin" --help > "$R/out"; grep -q "^  remotes  List each repository's remotes" "$R/out" || fail "--help does not describe remotes"
"$bin" remotes --help > "$R/out"; grep -q -e '--exclude' "$R/out" || fail "remotes --help leaves out --exclude"
if grep -q -e '--no-push' "$R/out"; then fail "remotes --help lists a status flag"; fi
echo "ok: switches, color, --no-config, old git and help"
