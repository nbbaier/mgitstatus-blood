# mgitstatus in Blood

Shows uncommitted, untracked and unpushed work across many Git repositories. This is a
[Blood](https://github.com/anomalyco/blood) rewrite of the Go
[mgitstatus](https://github.com/nbbaier/mgitstatus), with the same output and the same flags,
plus `--exclude` and a `remotes` subcommand.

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

<!-- CLI flags from main.blood Args -->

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

<!-- exit status of mgitstatus.main -->

The exit status is 0 when every reported repository is ok. It is 1 when a scan directory cannot
be read, or when a repository has leftover work, a lock, or unsafe ownership. Repositories hidden
with `mgitstatus.ignore`, and paths skipped by `--exclude`, do not change the status. With
`remotes`, leftover work is not checked, so only an unreadable directory or unsafe ownership
gives 1.

When `--depth` stops the scan and some directories were not entered, a note is printed on stderr
unless `--json` is set. The default depth is still 2.

## How it works

The Go version runs `git` many times for each repository. This one reads refs, commits, the index
and ignore files itself, through Blood's `git` and `walk` packages. It runs `git`:

- once at the start, to find your global ignore file, or for `remotes` your `insteadOf` rules
- to fetch, with `-f`
- to confirm that an edited file really changed, since clean filters such as git-crypt can make an
  untouched file look edited
- when a repository has submodules, config includes, or a format Blood's `git` package can't read

It never writes to a repository, except when you ask it to fetch.

## Differences from the Go version

- Stashes are counted when you pass a relative directory or none. The Go version misses them.
- Everything after a symlinked directory is still scanned. The Go version skips the rest of that
  folder.
- A repository reached through a symlink is shown under the link's path, once per target. Links
  count toward `--depth`.
- `-w` doesn't list the folders inside `.git`.
- A directory that doesn't exist is an error, with exit status 1.
- The exit status is also 1 when a reported repository needs attention. The Go version exits 0
  unless a scan directory is missing.
- Branches are listed in name order.
- Long flags need two dashes (`--json`, not `-json`), and `-d=1` must be `-d 1` or `--depth=1`.
- Flags may come after directories.
- `--exclude PATH` skips a path, a matching directory name, or a glob, and everything under it.
- `mgitstatus remotes` lists remotes instead of statuses.
- Linked worktrees and submodule checkouts are reported. Their `.git` is a file, so the Go
  version skips them.

## Test

```sh
blood check && blood lint && blood test
tests/run.sh    # needs git and a built ./mgitstatus
```

`tests/run.sh` builds a small repository for each situation, including a linked worktree, and
compares the output with `tests/expected.txt`.
