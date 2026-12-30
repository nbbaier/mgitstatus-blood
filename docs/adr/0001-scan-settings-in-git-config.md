# Scan settings live in the user's global git config

Default scan roots, excludes and flags are read from `[mgitstatus]` in the user-wide git config (global and system), rather than from a file such as `~/.config/mgitstatus`. `mgitstatus.ignore` already lives in git config, `git` is already run at startup to read it, and git handles includes for us, so a separate file would add a second format, location and dependency for little gain.

## Considered Options

- **A TOML file under `~/.config`**: suggested in issue #1. It needs a TOML dependency and splits this tool's settings across two places.
- **Repository-local scan settings**: one scan covers many repositories, so it is unclear whose settings would win. `mgitstatus.ignore` stays the only per-repository setting.

## Consequences

Git config keys are case-insensitive and can't contain underscores, so keys are single words: the long flag name without `no-`.
