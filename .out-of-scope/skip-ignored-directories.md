# Skipping ignored directories during the scan

`mgitstatus` looks for repositories inside directories that the surrounding repository ignores. It
does not prune them the way `git status` does.

## Why this is out of scope

Ignored directories often hold real repositories. Linked worktrees are commonly kept in one, such
as `.worktrees/`, precisely so that the parent repository doesn't list them. Skipping ignored
trees would hide those checkouts, along with any uncommitted or unpushed work in them, and finding
that work is what this tool is for.

The cost of entering large ignored trees such as `node_modules` is already avoidable, by choice
and by name:

```sh
mgitstatus -d 0 --exclude node_modules --exclude target ~/Code
```

## Prior requests

- #6: "Show branch and detached HEAD without requiring -b" (third item)
