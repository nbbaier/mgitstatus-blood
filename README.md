# mgitstatus in Blood

Shows uncommitted, untracked and unpushed work across many Git repositories. This is a
[Blood](https://github.com/anomalyco/blood) rewrite of the Go
[mgitstatus](https://github.com/nbbaier/mgitstatus), with the same output and the same flags,
plus `--exclude`, a `remotes` subcommand and [settings](#settings).

```
$ mgitstatus ~/Code
/home/me/Code/project-a: ok
/home/me/Code/project-b: Needs push (main) Uncommitted changes
/home/me/Code/project-c: Needs pull (main) Untracked files
/home/me/Code/project-d: 2 stashes
```

## Build

Blood is pre-alpha, so `package.blood` pins version 0.0.26. `blood` offers to download it if you
have another version. Building needs Clang 16+ or the Xcode Command Line Tools.

```sh
blood build -o ./mgitstatus
```

To keep the Go version available while you try this one, put it on your `PATH` under another name,
such as `mgs`. Run `mgitstatus --help` for the flags.

<!-- CLI flags from main.blood StatusArgs and RemotesArgs -->

`-b` shows the branch each repository has checked out. Two cases are shown even without it, though
neither counts as something that needs attention:

- a detached HEAD, as `(HEAD)`
- a branch other than the default one, which is the one `origin/HEAD` points to. When a repository
  has no `origin/HEAD`, or it points to a branch that is gone, nothing is shown.
  `git remote set-head origin --auto` sets it.

`--no-branch` undoes `-b` or `branch = true`, and still shows these two.

A merge, rebase or cherry-pick that was started and not finished adds `Merge in progress`,
`Rebase in progress` or `Cherry-pick in progress`, and files with conflicts add `Conflicts`:

```
/home/me/Code/project-e: Uncommitted changes Merge in progress Conflicts
```

An unfinished operation is leftover work even when nothing is uncommitted, such as a rebase
stopped at an `edit` step. `--no-uncommitted` leaves these labels out too. With `--json`, each
repository has `operation` (`"merge"`, `"rebase"`, `"cherry-pick"` or `null`) and `conflicts`
(`true` or `false`).

`--counts` adds how many commits and files are behind each phrase:

```
/home/me/Code/project-b: Needs push (main 3,feat 1) Needs pull (main 2) Uncommitted changes (4) Untracked files (2)
```

A branch's number is the commits that it, or its upstream, has and the other doesn't. File numbers
are the entries `git status --porcelain` lists, so a file with staged and unstaged edits counts
once, a rename counts once, and so does a folder with nothing tracked in it. With `--json`, each
repository also has `ahead_behind` (`branch`, `ahead` and `behind` for each branch that differs from
its upstream), `changed_files` and `untracked_files`. Counting runs `git` in the repositories that
have something to count, so it is a little slower.

When more than one directory is scanned, a repository that an earlier one already reached is not
reported again, as when one is inside another or is a symlink to it. It is shown under the path it
was first found by, and directories are taken in the order you name or configure them.

`--exclude PATH` skips matching directories and everything under them. Repeat the flag to skip
more than one pattern. A bare name such as `node_modules` matches that directory anywhere in the
scan. A glob such as `**/vendor` matches gitignore-style paths. Any other relative `PATH` matches
the path as scanned, and also the path under each scan root, so
`mgitstatus ~/Code --exclude old/tree` skips `~/Code/old/tree`.

`mgitstatus remotes` lists each repository's remotes instead of checking it, one line per remote:

```
$ mgitstatus remotes ~/Code
/home/me/Code/project-a: origin https://github.com/me/project-a.git
/home/me/Code/project-a: upstream https://github.com/them/project-a.git
/home/me/Code/project-b: no remotes
```

The URL is the one `git remote -v` shows for fetching, with `url.<base>.insteadOf` rewrites
applied. With `--json`, each repository is one object with `path` and a `remotes` array of
`name` and `url`. The scan flags (`--depth`, `--exclude`, `--no-depth`, `-w`) work as usual, and
go after `remotes`. Flags that only affect the status report, such as `--no-push`, are not
accepted. To scan a directory called `remotes`, write `mgitstatus ./remotes`.

## Settings

Scan roots, excludes and default flags can be set under `[mgitstatus]` in your global git config,
usually `~/.gitconfig`:

```ini
[mgitstatus]
    root = ~/Code
    root = ~/work
    exclude = node_modules
    depth = 3
    branch = true
    ok = false
```

With this, plain `mgitstatus` scans `~/Code` and `~/work` from any directory, and
`mgitstatus .` scans the current one.

| Setting | Value | Flags |
|---|---|---|
| `root` | A full path, or one that starts with `~/`. Repeat it for more. | `DIR` |
| `exclude` | The same as `--exclude`, and `~/` works. Repeat it for more. | `--exclude` |
| `depth` | A number, with 0 for no limit | `--depth` |
| `branch`, `color`, `counts`, `flatten`, `warn` | `true` or `false` | `--branch` / `--no-branch`, and so on |
| `ok`, `push`, `pull`, `upstream`, `uncommitted`, `untracked`, `stashes`, `stream` | `true` or `false` | `--ok` / `--no-ok`, and so on |

Flags win over settings, and settings win over the built-in defaults. When a flag and its opposite
are both given, the last one wins. Two settings combine with the command line differently:

- Naming a directory replaces every `root`.
- `--exclude` adds to the `exclude` settings.

`color = true` always colors, `color = false` never does, and without either, color is only for a
terminal. `--no-depth` works whatever `depth` is set to. `--json`, `--fetch`, `--throttle` and
`--no-depth` have no setting. Settings apply to `--json` and `mgitstatus remotes` too, so scripts
that need fixed output should pass `--no-config`, which ignores all of the above.

An invalid value stops the program with exit status 2. An unknown setting only prints a warning. A
`root` that doesn't exist is reported like any missing directory.

Settings come from the global and system git config, including files they include. The same keys in
a repository's own config have no effect. Reading settings needs git 2.26 or later. With an older
git they are ignored, with a warning. The one setting for a single repository is
`mgitstatus.ignore`, which leaves that repository out, even with `--no-config`:

```sh
git config mgitstatus.ignore true
```

## Exit status

<!-- exit status of mgitstatus.main -->

The exit status is 0 when every reported repository is ok. It is 1 when a scan root cannot
be read, or when a repository has leftover work, a lock, or unsafe ownership. Repositories hidden
with `mgitstatus.ignore`, and paths skipped by `--exclude`, do not change the status. With
`remotes`, leftover work is not checked, so only an unreadable scan root or unsafe ownership
gives 1. It is 2 when a flag or a setting is invalid, or your git config
can't be read, and nothing is scanned.

With `-w` (`--warn`, or `warn = true`), directories that are not Git repositories are listed, and
when `--depth` stops the scan short, a note on stderr says how many directories were not entered.
`--json` leaves the note out. Without `-w`, repositories below the depth limit are missed without
saying so. The default depth is 2.

After the report, one line on stderr counts the repositories by state:

```
mgitstatus: 17 repositories: 12 ok, 2 need push, 3 uncommitted, 1 untracked
```

Each number is a count of repositories, and a repository with several states counts in each, so
the numbers can add up to more than the total. States with a count of zero are left out.
Repositories hidden by `--no-ok` are counted, and ones hidden with `mgitstatus.ignore` are not. A
check that is turned off, such as with `--no-push`, adds nothing to its count. `--json` and
`remotes` print no summary.

## How it works

The Go version runs `git` many times for each repository. This one reads refs, commits, the index
and ignore files itself, through Blood's `git` and `walk` packages. It runs `git`:

- at the start, to read your settings
- once more at the start, to find your global ignore file, or for `remotes` your `insteadOf` rules
- to fetch, with `-f`
- to confirm that an edited file really changed, since clean filters such as git-crypt can make an
  untouched file look edited
- when a repository has submodules, config includes, or a format Blood's `git` package can't read
- to count commits and files, with `--counts`

It never writes to a repository, except when you ask it to fetch.

## Differences from the Go version

- Stashes are counted when you pass a relative directory or none. The Go version misses them.
- Everything after a symlinked directory is still scanned. The Go version skips the rest of that
  folder.
- A repository reached through a symlink is shown under the link's path, once per target. Links
  count toward `--depth`.
- `-w` doesn't list the folders inside `.git`.
- A repository that several scan directories reach is reported once.
- A directory that doesn't exist is an error, with exit status 1.
- The exit status is also 1 when a reported repository needs attention. The Go version exits 0
  unless a scan directory is missing.
- `--counts` shows how many commits and files are behind each status.
- Unfinished merges, rebases and cherry-picks are labelled, as are conflicts.
- A summary line is printed on stderr after the report.
- Branches are listed in name order.
- Long flags need two dashes (`--json`, not `-json`), and `-d=1` must be `-d 1` or `--depth=1`.
- Flags may come after directories.
- A detached HEAD, or a branch other than the default, is shown without `-b`.
- `--exclude PATH` skips a path, a matching directory name, or a glob, and everything under it.
- `mgitstatus remotes` lists remotes instead of statuses.
- Scan roots, excludes and default flags can be set in your git config.
- `--no-color` turns color off in a terminal too.
- Linked worktrees and submodule checkouts are reported. Their `.git` is a file, so the Go
  version skips them.

## Test

```sh
blood check && blood lint && blood test
tests/run.sh       # needs git and a built ./mgitstatus
tests/config.sh    # the same, for settings
```

`tests/run.sh` builds a small repository for each situation, including a linked worktree, and
compares the output with `tests/expected.txt`. `tests/config.sh` runs with a throwaway global git
config.
