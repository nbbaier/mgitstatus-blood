#!/bin/sh
# Builds one repository per situation, runs ./mgitstatus on them and compares the output.
# Usage: tests/run.sh [path to mgitstatus]
set -eu
cd "$(dirname "$0")/.."
bin=$(cd "$(dirname "${1:-./mgitstatus}")" && pwd)/$(basename "${1:-./mgitstatus}")
expected=$PWD/tests/expected.txt
R=$(mktemp -d)
trap 'rm -rf "$R"' EXIT
export HOME="$R/home" GIT_CONFIG_NOSYSTEM=1
unset XDG_CONFIG_HOME || true
mkdir -p "$HOME"
printf "[core]\n\texcludesFile = ~/.gitignore_global\n" > "$HOME/.gitconfig"
printf ".DS_Store\n.idea/\n" > "$HOME/.gitignore_global"

mkdir -p "$R/w" "$R/remotes"; cd "$R/w"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
g(){ git -c init.defaultBranch=main -c protocol.file.allow=always "$@"; }
mk(){ g init -q "$1"; (cd "$1"; echo a>a.txt; mkdir -p src; echo b>src/b.txt; g add .; g commit -qm one); }
up(){ g init -q --bare "$R/remotes/$1.git"; (cd "$1"; g remote add origin "$R/remotes/$1.git"; g push -qu origin main); }
c(){ (cd "$1"; echo "change $2" >> $2; g add $2; g commit -qm "c $2"); }
for n in clean ahead behind diverged gone multi packed stash dirty staged deleted untracked nested-unt ignored globalign reinclude mode touched conflict detached intent slash crlf submod wt weird\ name shallowsrc; do mk "$n"; up "$n"; done
c ahead x
c behind x; (cd behind; g push -q; g reset -q --hard HEAD~1)
c diverged x; (cd diverged; g push -q; g reset -q --hard HEAD~1); c diverged y
(cd gone; g checkout -qb feat; g push -qu origin feat; g update-ref -d refs/remotes/origin/feat)
(cd multi; g branch b-none; g checkout -qb feature/foo; echo one>f; g add f; g commit -qm f; g push -qu origin feature/foo; echo two>>f; g commit -qam f2; g checkout -q main; g branch loc; g branch -q --set-upstream-to=main loc)
c packed z; (cd packed; g branch old; g pack-refs --all; g gc -q)
(cd stash; echo x>>a.txt; g stash -q; echo y>>a.txt; g stash -q)
echo x >> dirty/a.txt
(cd staged; echo x>>a.txt; g add a.txt)
rm deleted/src/b.txt
echo n > untracked/new.txt; mkdir untracked/emptydir
mk nested-unt/inner
(cd ignored; echo '*.log
build/' > .gitignore; g add .; g commit -qm ig; g push -q; echo l>x.log; mkdir build; echo o>build/o)
echo ds > globalign/.DS_Store; echo ds > globalign/src/.DS_Store; mkdir globalign/.idea; echo q>globalign/.idea/w.xml
(cd reinclude; echo '!.DS_Store'>.gitignore; g add .; g commit -qm ig; g push -q; echo ds>.DS_Store)
chmod +x mode/a.txt
sleep 1.1; touch touched/a.txt; echo a > touched/a.txt
(cd conflict; g checkout -qb o; echo o>a.txt; g commit -qam o; g checkout -q main; echo m>a.txt; g commit -qam m; g merge o >/dev/null 2>&1 || true)
(cd detached; g checkout -q --detach)
(cd intent; echo i>i; g add -N i)
c slash q; (cd slash; g branch a-b; g branch a/c; g branch a0)
(cd crlf; echo '* text=auto'>.gitattributes; g add .; g commit -qm at; g push -q; sleep 1.1; printf 'a\r\n'>a.txt)
(cd submod; g submodule --quiet add $R/remotes/clean.git sub; g commit -qm sub; g push -q); cp -a submod submod-dirty; echo x>>submod-dirty/sub/a.txt; cp -a submod submod-unt; echo x>submod-unt/sub/new
(cd wt; g worktree add -q ../wt-linked -b wtb); echo dirty >> wt-linked/a.txt
g init -q empty; mkdir -p brokengit/.git plain/deep/er; mk plain/r3; mk plain/deep/r4; mk plain/deep/er/r5; echo f > file.txt
mk locked; touch locked/.git/index.lock
mk ignme; git -C ignme config mgitstatus.ignore true

for i in 1 2 3; do c shallowsrc s$i; done; (cd shallowsrc; g push -q); g clone -q --depth 1 file://$R/remotes/shallowsrc.git shallow; c shallow k
g clone -q $R/remotes/clean.git unrelated; (cd unrelated; g checkout -q --orphan o2; g commit -qm orphan; g branch -qf main o2; g checkout -q main; g branch -D o2 >/dev/null; g branch -q -u origin/main)
g init -q --object-format=sha256 sha256; (cd sha256; echo a>a; g add .; g commit -qm one)
g init -q --ref-format=reftable reftable; (cd reftable; echo a>a.txt; g add .; g commit -qm one; echo x>>a.txt; g stash -q)
mk after-link; ln -s ../clean after-link/a-link; mk after-link/z

if "$bin" --no-depth -d 3 . >/dev/null 2>&1; then echo "fail: --no-depth was accepted together with -d"; exit 1; fi
excluded=$("$bin" -d 0 -b --exclude nested-unt --exclude plain . 2>/dev/null || true)
if printf '%s\n' "$excluded" | grep -q '^nested-unt'; then echo "fail: --exclude nested-unt still reported that tree"; exit 1; fi
if printf '%s\n' "$excluded" | grep -q '^plain'; then echo "fail: --exclude plain still reported that tree"; exit 1; fi
if ! printf '%s\n' "$excluded" | grep -q '^clean '; then echo "fail: --exclude dropped a repository that should remain"; exit 1; fi
named=$("$bin" -d 0 -b --exclude '**/sub' . 2>/dev/null || true)
if printf '%s\n' "$named" | grep -q '^submod/sub '; then echo "fail: --exclude '**/sub' still reported a matching directory"; exit 1; fi
if ! printf '%s\n' "$named" | grep -q '^submod '; then echo "fail: --exclude '**/sub' dropped the parent repository"; exit 1; fi
"$bin" --no-depth clean >/dev/null 2>&1 || { echo "fail: a clean repository should exit 0"; exit 1; }
if "$bin" --no-depth dirty >/dev/null 2>&1; then echo "fail: uncommitted changes should exit 1"; exit 1; fi
if "$bin" --no-depth locked >/dev/null 2>&1; then echo "fail: a locked repository should exit 1"; exit 1; fi
"$bin" --no-depth ignme >/dev/null 2>&1 || { echo "fail: mgitstatus.ignore should not fail the exit status"; exit 1; }
if "$bin" --no-depth missing-dir >/dev/null 2>&1; then echo "fail: a missing scan directory should exit 1"; exit 1; fi
# The depth message is a warning, so only -w asks for it.
note="mgitstatus: stopped at depth 1; 3 directories not entered"
for cmd in "" remotes; do
  warn=$("$bin" $cmd -d 1 -w plain 2>&1 >/dev/null || true)
  if ! printf '%s\n' "$warn" | grep -qxF "$note"; then echo "fail: '$cmd -w' should say what the depth limit left out, not '$warn'"; exit 1; fi
  for args in "" --no-warn "--json -w"; do
    warn=$("$bin" $cmd -d 1 $args plain 2>&1 >/dev/null || true)
    if printf '%s\n' "$warn" | grep -q 'not entered'; then echo "fail: '$cmd $args' should not print the depth message"; exit 1; fi
  done
done
start=$(date +%s); "$bin" -d 0 -f --throttle 1 plain >/dev/null 2>&1 || true; took=$(( $(date +%s) - start ))
if [ "$took" -lt 3 ]; then echo "fail: --throttle 1 took ${took}s for three repositories, so fetches overlapped"; exit 1; fi
"$bin" -d 0 -b . 2>/dev/null | diff "$expected" -
echo "ok: every repository reports what it should"

# Without -b, only a branch worth noticing is shown. label WANT STATUS ARGS...
label(){
  want=$1; status=$2; shift 2; code=0; got=$("$bin" --no-depth "$@" 2>/dev/null) || code=$?
  if [ "$got" != "$want" ] || [ "$code" != "$status" ]; then echo "fail: '$*' printed '$got' and exited $code, not '$want' and $status"; exit 1; fi
}
mkdir "$R/labels"; cd "$R/labels"
cp -R ../w/detached det; cp -R det det-dirty; echo x >> det-dirty/a.txt; echo n > det-dirty/new
# An include makes the program ask `git` instead of reading the repository itself.
cp -R det det-git; git -C det-git config include.path /dev/null; cp -R ../w/clean on-main
label "det (HEAD): ok" 0 det
label "det (HEAD): ok" 0 --no-branch det
label "det-git (HEAD): ok" 0 det-git
label "" 0 -e det
label "on-main: ok" 0 on-main
label "det-dirty (HEAD): Uncommitted changes
det-dirty (HEAD): Untracked files" 1 --flatten det-dirty
# origin/HEAD says which branch is the default. Without it, there is nothing to compare with.
g clone -q "$R/remotes/clean.git" on-default; (cd on-default; g checkout -qb feature; g push -qu origin feature; g checkout -q main)
cp -R on-default on-feature; g -C on-feature checkout -q feature
cp -R on-feature feature-git; git -C feature-git config include.path /dev/null; cp -R on-default default-git; git -C default-git config include.path /dev/null
cp -R on-feature no-default; git -C no-default remote set-head origin -d
cp -R on-feature stale; git -C stale symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/pruned; cp -R stale stale-git; git -C stale-git config include.path /dev/null
cp -R on-feature packed-refs; git -C packed-refs pack-refs --all
cp -R on-default slashed; (cd slashed; g checkout -qb team/main; g push -qu origin team/main; git remote set-head origin team/main); cp -R slashed slashed-off; g -C slashed-off checkout -q main
g clone -q --ref-format=reftable "$R/remotes/clean.git" table; g -C table checkout -q --track origin/feature
cp -R on-default tree; g -C tree worktree add -q ../tree-linked feature
label "on-default: ok" 0 on-default
label "on-feature (feature): ok" 0 on-feature
label "on-feature (feature): ok" 0 -b on-feature
label "" 0 -e on-feature
label "default-git: ok" 0 default-git
label "feature-git (feature): ok" 0 feature-git
label "no-default: ok" 0 no-default
label "stale: ok" 0 stale
label "stale-git: ok" 0 stale-git
label "packed-refs (feature): ok" 0 packed-refs
label "slashed: ok" 0 slashed
label "slashed-off (main): ok" 0 slashed-off
label "table (feature): ok" 0 table
label "tree: ok" 0 tree
label "tree-linked (feature): ok" 0 tree-linked
label '{"branch":"feature","conflicts":false,"needs_pull":[],"needs_push":[],"needs_upstream":[],"ok":true,"operation":null,"path":"on-feature","stashes":0,"uncommitted":false,"untracked":false}' 0 --json on-feature
echo "ok: notable branches are shown without -b"

# An unfinished merge, rebase or cherry-pick is leftover work. op WANT STATUS ARGS...
op(){ want=$1; status=$2; shift 2; label "$want" "$status" --no-upstream "$@"; }
mkdir "$R/ops"; cd "$R/ops"
mk base; (cd base; g branch side; g checkout -qb o; echo o>a.txt; g commit -qam o; echo o2>o.txt; g add o.txt; g commit -qm o2
  g checkout -q side; echo s>side.txt; g add side.txt; g commit -qm side; g checkout -q main; echo m>a.txt; g commit -qam m)
quiet(){ "$@" >/dev/null 2>&1 || true; }
for n in merging merge-clean rebasing rebase-apply rebase-clean picking am tree; do cp -R base "$n"; done
quiet g -C merging merge o
quiet g -C merge-clean merge --no-commit --no-ff side
quiet g -C rebasing rebase o
quiet g -C rebase-apply rebase --apply o
quiet g -C rebase-clean rebase -x false HEAD~1
quiet g -C picking cherry-pick o~1
(cd am; g format-patch -q -1 --stdout o~1 > "$R/o.patch"; quiet g am "$R/o.patch")
g -C tree worktree add -q ../tree-linked side; quiet g -C tree-linked merge --no-commit --no-ff o
cp -R rebase-clean rebase-pick; git -C rebase-pick update-ref --no-deref CHERRY_PICK_HEAD HEAD
for n in merging rebase-clean picking; do cp -R "$n" "$n-git"; git -C "$n-git" config include.path /dev/null; done
g init -q --ref-format=reftable table-pick; (cd table-pick; echo a>a.txt; g add .; g commit -qm one; g checkout -qb o; echo o>a.txt; g commit -qam o
  g checkout -q main; echo m>a.txt; g commit -qam m; quiet g cherry-pick o)
[ -d am/.git/rebase-apply ] || { echo "fail: the am repository has no session to test with"; exit 1; }
op "base: ok" 0 base
op "merging: Uncommitted changes Merge in progress Conflicts" 1 merging
op "merging-git: Uncommitted changes Merge in progress Conflicts" 1 merging-git
op "merging: Uncommitted changes
merging: Merge in progress
merging: Conflicts" 1 --flatten merging
op "merge-clean: Uncommitted changes Merge in progress" 1 merge-clean
op "rebasing (HEAD): Uncommitted changes Rebase in progress Conflicts" 1 rebasing
op "rebase-apply (HEAD): Uncommitted changes Rebase in progress Conflicts" 1 rebase-apply
op "rebase-clean (HEAD): Rebase in progress" 1 rebase-clean
op "rebase-clean (HEAD): Rebase in progress" 1 -e rebase-clean
op "rebase-clean-git (HEAD): Rebase in progress" 1 rebase-clean-git
op "rebase-clean (HEAD): ok" 0 --no-uncommitted rebase-clean
op "merging: ok" 0 --no-uncommitted merging
op "merging-git: ok" 0 --no-uncommitted merging-git
op "rebase-pick (HEAD): Rebase in progress" 1 rebase-pick
op "picking: Uncommitted changes Cherry-pick in progress Conflicts" 1 picking
op "picking-git: Uncommitted changes Cherry-pick in progress Conflicts" 1 picking-git
op "table-pick: Uncommitted changes Cherry-pick in progress Conflicts" 1 table-pick
op "am: ok" 0 am
op "tree: ok" 0 tree
op "tree-linked: Uncommitted changes Merge in progress" 1 tree-linked
op '{"branch":"main","conflicts":true,"needs_pull":[],"needs_push":[],"needs_upstream":[],"ok":false,"operation":"merge","path":"merging","stashes":0,"uncommitted":true,"untracked":false}' 1 --json merging
op '{"branch":"HEAD","conflicts":false,"needs_pull":[],"needs_push":[],"needs_upstream":[],"ok":false,"operation":"rebase","path":"rebase-clean","stashes":0,"uncommitted":false,"untracked":false}' 1 --json rebase-clean
echo "ok: unfinished operations and conflicts are labelled"

# One line on stderr counts the repositories by state. sum WANT ARGS...
sum(){
  want=$1; shift; got=$("$bin" "$@" 2>&1 >/dev/null || true)
  if [ "$got" != "$want" ]; then echo "fail: '$*' put '$got' on stderr, not '$want'"; exit 1; fi
}
mkdir -p "$R/sum/plain-dir" "$R/sum/none/dir"; cd "$R/sum"
cp -R ../w/clean ../w/locked ../w/ignme ../w/stash .; cp -R ../w/ahead both; echo x >> both/a.txt
line="mgitstatus: 4 repositories: 1 ok, 1 need push, 1 uncommitted, 1 stashes, 1 locked"
sum "$line" .
sum "$line" -e .
sum "$line" --no-stream -w .
sum "mgitstatus: 4 repositories: 1 ok, 1 uncommitted, 1 stashes, 1 locked" --no-push .
sum "mgitstatus: 3 repositories: 1 ok, 1 need push, 1 uncommitted, 1 stashes" --exclude locked .
sum "mgitstatus: 1 repository: 1 ok" --no-depth clean
sum "" --json .
sum "" remotes .
sum "" none
sum "" --no-depth ignme
for flag in --stream --no-stream; do
  last=$("$bin" $flag . 2>&1 | tail -1)
  if [ "$last" != "$line" ]; then echo "fail: with $flag the summary is not the last line, which is '$last'"; exit 1; fi
done
echo "ok: the summary counts repositories by state"

# --counts puts numbers in the phrases. They are the ones `git` itself gives.
mkdir "$R/counts"; cd "$R/counts"
g init -q --bare "$R/remotes/counts.git"
mk both; (cd both; g remote add origin "$R/remotes/counts.git"; g push -qu origin main; g checkout -qb feat; g push -qu origin feat; c . f1; g checkout -q main
  c . r1; c . r2; g push -q; g reset -q --hard HEAD~2; c . m1; c . m2; c . m3)
g init -q --bare "$R/remotes/files.git"
mk files; (cd files; for f in edit del both old; do echo "$f" > "$f"; done; g add .; g commit -qm files; g remote add origin "$R/remotes/files.git"; g push -qu origin main
  echo x >> edit; rm del; echo x >> both; g add both; echo y >> both; g mv old renamed; echo n > added; g add added
  mkdir newdir; echo 1 > newdir/1; echo 2 > newdir/2; echo 3 > newdir/3; echo n > loose)
cp -R both both-git; git -C both-git config include.path /dev/null; cp -R files files-git; git -C files-git config include.path /dev/null
# A setting of the user's can't change what is counted.
cp -R files no-renames; git -C no-renames config status.renames false
cp -R ../w/unrelated ../w/conflict ../w/clean ../w/empty .
push="Needs push (feat 1,main 3) Needs pull (main 2)"
label "both: $push" 1 --counts both
label "both-git: $push" 1 --counts both-git
label "both: Needs pull (main 2)" 1 --counts --no-push both
label "both: Needs push (feat 1,main 3)" 1 --counts --no-pull both
label "both: Needs push (feat,main) Needs pull (main)" 1 both
changed="Uncommitted changes (5) Untracked files (2)"
label "files: $changed" 1 --counts files
label "files-git: $changed" 1 --counts files-git
label "no-renames: $changed" 1 --counts no-renames
label "files: Uncommitted changes (5)" 1 --counts --no-untracked files
label "files: Untracked files (2)" 1 --counts --no-uncommitted files
label "files: Uncommitted changes Untracked files" 1 files
label "files: Uncommitted changes (5)
files: Untracked files (2)" 1 --counts --flatten files
label "unrelated: Needs push (main 1) Needs pull (main 1)" 1 --counts unrelated
label "conflict: Needs push (main 1) Needs upstream (o) Uncommitted changes (1) Merge in progress Conflicts" 1 --counts conflict
label "clean: ok" 0 --counts clean
label "" 0 --counts -e clean
# A repository without a commit is uncommitted with nothing to count.
label "empty: Uncommitted changes" 1 --counts empty
json='{"ahead_behind":[{"branch":"feat","ahead":1,"behind":0},{"branch":"main","ahead":3,"behind":2}],"branch":"main","changed_files":0,"conflicts":false,"needs_pull":["main"],"needs_push":["feat","main"],"needs_upstream":[],"ok":false,"operation":null,"path":"both","stashes":0,"uncommitted":false,"untracked":false,"untracked_files":0}'
label "$json" 1 --counts --json both
label '{"ahead_behind":[],"branch":"main","changed_files":5,"conflicts":false,"needs_pull":[],"needs_push":[],"needs_upstream":[],"ok":false,"operation":null,"path":"files","stashes":0,"uncommitted":true,"untracked":true,"untracked_files":2}' 1 --counts --json files
label '{"branch":"main","conflicts":false,"needs_pull":["main"],"needs_push":["feat","main"],"needs_upstream":[],"ok":false,"operation":null,"path":"both","stashes":0,"uncommitted":false,"untracked":false}' 1 --json both
echo "ok: --counts gives the numbers git does"

# A repository that several scan roots reach is reported once, as the first of them found it.
once(){
  want=$1; shift; code=0; got=$("$bin" --no-upstream "$@" 2>/dev/null) || code=$?
  if [ "$got" != "$want" ] || [ "$code" != 0 ]; then echo "fail: '$*' printed '$got' and exited $code, not '$want' and 0"; exit 1; fi
}
mkdir "$R/roots"; cd "$R/roots"
mk code/b; mk code/work/a; mk code/work/x/far; ln -s code link; ln -s code/work into
a="code/work/a: ok"; b="code/b: ok"; far="code/work/x/far: ok"
once "$b
$a" code
# Nested roots, in either order. The inner one also reaches a repository the outer one's depth doesn't.
once "$b
$a
$far" code code/work
once "$a
$far
$b" code/work code
once "$b
$a" code ./code "$PWD/code" code
once "link/b: ok
link/work/a: ok" link code
once "$b
$a
into/x/far: ok" code into
# A filesystem that ignores case has one more way to spell a root.
if [ -d CODE ]; then once "$b
$a" code CODE; fi
warned=$("$bin" --no-upstream -w -d 0 code code/work .//code 2>/dev/null)
if [ -n "$(printf '%s\n' "$warned" | sort | uniq -d)" ] || ! printf '%s\n' "$warned" | grep -qx 'code/work: not a git repo'; then
  echo "fail: -w over nested roots should list each directory once, not '$warned'"; exit 1
fi
git -C code/b worktree add -q -b other ../b-linked
once "code/b: ok
code/b-linked: ok
$a" code code/work/a
git -C code/b worktree remove ../b-linked
# Under one root, a link to a repository still lists it twice.
mk one/r; ln -s r one/r-link
once "one/r: ok
one/r-link: ok" one one
got=$("$bin" remotes code code/work/a)
if [ "$got" != "code/b: no remotes
code/work/a: no remotes" ]; then echo "fail: remotes over nested roots printed '$got'"; exit 1; fi
got=$("$bin" --no-upstream --json code code/work/a 2>/dev/null | wc -l | tr -d ' ')
if [ "$got" != 2 ]; then echo "fail: --json over nested roots printed $got rows, not 2"; exit 1; fi
sum "mgitstatus: 2 repositories: 2 ok" --no-upstream code code/work/a
echo "ok: overlapping roots report a repository once"

cd "$R/w"
# `remotes` prints what `git remote -v` lists for fetching, with rewrites and includes applied.
printf '[url "ssh://git@example.net/"]\n\tinsteadOf = short:\n' >> "$HOME/.gitconfig"
(cd clean; g remote add backup short:me/clean.git; g remote add zed https://example.com/deep/z.git; git config url.https://local.example/.insteadOf https://example.com/deep/)
printf '[remote "extra"]\n\turl = https://example.com/extra.git\n' > "$R/extra.cfg"; git -C multi config include.path "$R/extra.cfg"
for n in clean multi empty wt-linked reftable "weird name" submod/sub; do
  want=$(git -C "$n" remote -v | awk -F'\t' -v n="$n" '/ \(fetch\)$/ { sub(/ \(fetch\)$/, "", $2); print n ": " $1 " " $2 }')
  [ -n "$want" ] || want="$n: no remotes"
  got=$("$bin" remotes --no-depth "$n")
  if [ "$got" != "$want" ]; then echo "fail: remotes for $n printed '$got', but git lists '$want'"; exit 1; fi
done
"$bin" remotes --no-depth dirty >/dev/null || { echo "fail: remotes should exit 0 for a repository with leftover work"; exit 1; }
if "$bin" remotes --no-depth ignme | grep -q .; then echo "fail: remotes should leave out a repository with mgitstatus.ignore"; exit 1; fi
rows=$("$bin" remotes --json --no-depth clean empty)
want='{"path":"clean","remotes":[{"name":"backup","url":"ssh://git@example.net/me/clean.git"},{"name":"origin","url":"'$R'/remotes/clean.git"},{"name":"zed","url":"https://local.example/z.git"}]}
{"path":"empty","remotes":[]}'
if [ "$rows" != "$want" ]; then echo "fail: remotes --json printed '$rows'"; exit 1; fi
for bad in "--remotes ." "remotes --no-push ." "remotes --fetch ."; do
  code=0; "$bin" $bad >/dev/null 2>&1 || code=$?
  if [ "$code" != 2 ]; then echo "fail: '$bad' should be a usage error, but exited $code"; exit 1; fi
done
mkdir "$R/named"; cd "$R/named"; mk remotes/inner
# Only a bare first `remotes` is the subcommand, so these get a status, not "no remotes".
for dir in "./remotes" "-- remotes"; do
  if "$bin" $dir 2>/dev/null | grep -v ': no remotes$' | grep -q 'remotes/inner: '; then :; else echo "fail: '$dir' should scan that directory"; exit 1; fi
done
echo "ok: remotes matches git remote -v"
