# mgitstatus

Reports unfinished work across many Git repositories in one run.

## Language

**Scan**:
One run over one or more **scan roots**, looking for repositories to report on.

**Scan root**:
A directory where a **scan** starts, either named on the command line or configured as a **scan setting**.
_Avoid_: Base directory, target

**Scan setting**:
A user-wide default for a **scan**. It never belongs to a single repository.
_Avoid_: Config option, preference

**Exclude**:
A path, directory name or glob that a **scan** skips, along with everything under it.
_Avoid_: Ignore

**Ignored repository**:
A repository whose own config asks to be left out of every **scan**. Unlike an **exclude**, the choice is stored in the repository.
_Avoid_: Excluded repository
