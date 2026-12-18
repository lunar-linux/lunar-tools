# llint — Lunar Linux Module Linter

A lint checker for Lunar Linux moonbase module files.

## Usage

```
llint [flags] <module-name>
llint --path <module-dir>
```

### Flags

- `--fix` — Auto-fix fixable issues (rewrites files in-place)
- `--verbose` — Show what was fixed (use with `--fix`)
- `--max-line-length N` — Maximum line length for heredoc text in DETAILS (default: 80)
- `--path <dir>` — Lint a module directory directly (skips config and index lookup; useful in CI/GitHub Actions)
- `--version` — Print version, commit SHA, and build date

### Exit Codes

- `0` — No errors found
- `1` — Lint errors found (review findings may be present too)
- `2` — Usage error (bad arguments, missing config, module not found)
- `3` — No errors, but findings that need a careful review (see [Build scripts](#build-scripts))

## Module Resolution

`llint` resolves module names the same way other lunar tools do:

1. Check all `zlocal*` sections first (zlocal overrides take priority)
2. Fall back to `module.index` lookup

Configuration is loaded from `/etc/lunar/config`, with `/etc/lunar/local/config` overlaid on top.

## Checks

### DETAILS

| Check                    | Fixable | Description                                                                              |
|--------------------------|---------|------------------------------------------------------------------------------------------|
| `=` alignment            | Yes     | All variable assignments must have `=` at the same column                                |
| Special option placement | Yes     | `PSAFE`, `GARBAGE`, etc. must be flush-left after the main variable block                |
| Heredoc spacing          | Yes     | Exactly one blank line before `cat << EOF` and no extra blank lines after `EOF`          |
| Heredoc line length      | Yes     | Lines in `cat << EOF` block must not exceed `--max-line-length`; lines with a URL are exempt and never re-wrapped |
| Duplicate assignments    | Yes/No  | Exact duplicates are auto-removed; conflicting duplicates (different values) are errors   |
| Required fields          | No      | `MODULE`, `VERSION`, `SOURCE`, `WEB_SITE`, `ENTERED`, `UPDATED`, `SHORT` must be present |
| Date validation          | No      | `ENTERED`/`UPDATED` must be valid `yyyymmdd`, not in the future, `UPDATED` >= `ENTERED`  |
| MODULE name              | No      | `MODULE` value must match the directory name (case-sensitive)                             |
| SOURCE/URL pairing       | No      | Every `SOURCE`/`SOURCE<N>` must have a matching `_URL` or `_URL_FULL`, and vice versa    |

**Special options** (must be flush-left, after main block, before heredoc):
`PSAFE`, `GARBAGE`, `ARCHIVE`, `KEEP_SOURCE`, `USE_WRAPPERS`,
`COMPRESS_MANPAGES`, `KEEP_OBSOLETE_LIBS`, `LUNAR_RESTART_SERVICES`, `LDD_CHECK`, `FUZZY`

**Warnings** (printed but do not affect exit code):

| Check              | Description                                                                     |
|--------------------|---------------------------------------------------------------------------------|
| Missing SOURCE_VFY | `SOURCE_VFY`/`SOURCE<N>_VFY` not defined — recommended for integrity validation |

### DEPENDS

| Check                  | Fixable | Description                                                                                             |
|------------------------|---------|---------------------------------------------------------------------------------------------------------|
| Allowed functions only | No      | Only `depends`, `optional_depends`, `optional_depends_requires`, `optional_depends_one_of`              |
| No bash logic          | No      | `if`/`case`/`for`/`while`, test expressions, variable assignments, command substitutions are all errors |
| Duplicate calls        | Partial | The same dependency declared twice. Exact duplicates are removed (the first is kept); different arguments are a conflict to resolve by hand |
| Required and optional  | No      | A module given to `depends` and also to `optional_depends` or as an `optional_depends_one_of` member. Both write the same dependency record, so the optional flags are lost, the one_of choice is pointless, or the required module ends up recorded as off. Keep only one |

Duplicates are compared by their arguments after shell parsing, so a call
split over several lines with `\` matches the same call written on one line,
and quoting or spacing differences do not count. `depends` and
`optional_depends` are matched by dependency module, `optional_depends_one_of`
by its set of members, and `optional_depends_requires` only when the whole call
repeats (two calls for one leader with different followers are both honoured).
Neither check runs while the file still contains bash logic, since the same
module in two branches of an `if` is not a duplicate.

### Build scripts

`PRE_BUILD`, `BUILD`, `POST_BUILD`, `POST_INSTALL` and their `.$PLATFORM`
variants are checked for commands that need a careful review. These findings
fail the run (exit code 3), so a PR can't be merged without someone looking
at them; CI marks such PRs with a label.

| Check            | Description                                                                                                                                                                                                                    |
|------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Tree copied to / | `cp`/`rsync` of a glob, `.`, a variable or a `bin`/`sbin`/`lib*` directory onto `/`, `cpio -p … /`, or `tar -x -C /`. On merged /usr this fails on, or replaces, the `/bin`, `/lib` and `/sbin` symlinks. Use lunar's `install_destdir <dir>` after `prepare_install` instead. |

Copying a named directory such as `usr` or `etc` onto `/` is fine. Heredoc
bodies, comments and quoted strings are not checked.

## Output Format

```
module/DETAILS:3: error: '=' not aligned (expected column 16, found 10)
module/DETAILS:3: warning: SOURCE_VFY is not defined (recommended)
module/DEPENDS:14: error: disallowed bash logic: 'if'
module/BUILD:42: review: cp copies a tree onto / (...)
```

## Build

```
cd tools/llint
go build -o llint .
```
