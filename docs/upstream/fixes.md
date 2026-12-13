# PR for saleyn/egit: fixes

Fork-only (28.6, [docs/upstream.md](../upstream.md) §3, "28.6 Fixes"). The
text between the rules is the pull request to open on saleyn/egit, from
`marmoos-project/egit:up/fixes` into `main`, title first. The branch is
seven commits on `upstream/main` (`384977b`): one per fix, then the tests.

---

**Title:** Fixes: the cached index, cherry-pick conflicts, reset/3, Darwin builds, out-of-tree objects, loading without the NIF

Six small fixes, one commit each, plus a commit of eunit tests. No function
changes its arguments. One changes what a caller sees: the last one, on
loading without the NIF library.

### The index is read again before changing it

`add/2`, `remove/2`, `move/3` and `commit/2` now call
`git_index_read(index, 0)` before using the index. libgit2 caches the index
with the `git_repository` and does not reload it on its own. So when another
process (git itself, for instance) changes the index on disk, egit keeps
working on its stale copy:
- `commit/2` commits the old tree, or returns `{ok, nil}` as if nothing were
  staged;
- `add/2` and `remove/2` write the stale index back, undoing the other
  process's change.

With `force = 0`, the index is only read again if it changed on disk.

### `cherry_pick/2` reports conflicts; a commit ends the cherry-pick

- **Conflicts.** The spec says `ok | {conflict, [binary()]} | {error, term()}`,
  but a conflicting pick returns `ok`. `git_cherrypick` returns 0 and leaves
  the conflicts in the index, so the `GIT_EMERGECONFLICT` branch never runs.
  `cherry_pick/2` now checks the index for conflicts after the pick. It
  lists one path per conflicted file, through a conflict iterator; the old
  loop listed one per index stage, up to three per file.
- **Ending the pick.** `commit/2` now ends a cherry-pick
  (`git_repository_state_cleanup`), including when there is nothing to
  commit. Without it, `CHERRY_PICK_HEAD` stays behind, as do its message and
  the repository state.

### `reset/3` is exported

It is defined, specified and documented, but it was missing from
`-export`.

### No `basename(3)` in error locations

So that the NIF builds on Darwin with `HAVE_SRCLOC`. glibc declares a GNU
`basename` in `<string.h>`, taking `const char*`. Darwin declares only the
POSIX one, in `<libgen.h>`, which takes a `char*` and may modify it. A small
`src_file_name()` now takes the file name off
`source_location::file_name()`.

### Objects are built out of `c_src/`

`c_src/Makefile` writes its objects to `OBJ_DIR`, by default
`$(BASEDIR)/_build/c_src`, so a build leaves the source tree unchanged.
`make clean` removes them from there. `OBJ_DIR` can be overridden like
`SO_OUTPUT`. Objects left in `c_src/` by an earlier build are no longer
used.

### `on_load` tolerates a missing library

**This one changes what a caller sees.** Today, when `priv/git.so` is
missing, `on_load` fails, the `git` module doesn't load, and every call is
`undef`.

With this change, `on_load` returns `ok` on `{error, {load_failed, _}}`. The
module loads, and each call raises the stubs' `{not_loaded, ...}` error. This
helps:
- builds that compile only the BEAM files;
- tools that load every module of an application;
- applications that check for the NIF at runtime before using it.

Every other load error still fails `on_load`. If you'd rather keep the
current behaviour, I'll drop this commit from the PR.

### Tests

The last commit adds four eunit tests, which need no network:

- `index_changed_on_disk_test`: files added with `git add` between egit
  calls end up in the commits made by `commit/2`, through `add/2` and
  `remove/2` too.
- `cherry_pick_conflict_test`: a conflicting pick returns
  `{conflict, [<<"a.txt">>]}`. Once resolved and committed, another pick is
  accepted. The conflict is resolved with `git add`, because `add/2` skips
  conflicted files (it only adds modified or new ones), which is a separate
  matter.
- `reset_to_ref_test`: `reset/3` to an older commit.
- `load_without_library_test`: in another node, with only `git.beam` on the
  path, `git:open/1` raises `not_loaded`.

On `upstream/main`, all four fail:
- `commit/2` returns `{ok, nil}`;
- the pick returns `ok`;
- `reset/3` is `undef`;
- the module doesn't load.

On the branch:
- `make test` passes, 121 tests: the existing 117 and these four;
- `make check` is clean;
- `make -C c_src` builds with and without `HAVE_FORMAT=1 HAVE_SRCLOC=1`.

---

Opened as [saleyn/egit#16](https://github.com/saleyn/egit/pull/16).
