# Issue and PR for saleyn/egit: a repository released twice

Fork-only (28.5, [docs/upstream.md](../upstream.md) §3, "28.5 The repository
handle is released twice"). Two texts to open on saleyn/egit, each title
first: the issue, then the pull request from `up/repo-release` (one commit
on `upstream/main`), which refers to the issue by its number. Checked
against `upstream/main` (`384977b`), system libgit2 1.9.1, OTP 29.

Once both are open, link the PR from a comment on saleyn/egit#12, which
mentions this bug as "a separate issue".

---

## The issue

**Title:** A repository handle used after its owner exits reads freed memory

When the process that opened a repository exits, any other process still
holding the handle reads freed memory on its next call.

### Cause

- `to_monitored_resource` creates the resource and monitors the calling
  process.
- `GitRepoPtr::to_enif_resource` makes the term and calls
  `enif_release_resource`, so the term holds the only reference.
- When the monitored process exits, `resource_down` calls
  `enif_release_resource` a second time. The resource is destroyed (and
  the `git_repository` freed) while other processes can still hold the
  term.

### Reproduction

From an egit checkout, after `rebar3 compile`, in `erl -pa _build/default/lib/egit/ebin`:

```erlang
Self = self(),
Owner = spawn(fun() -> Self ! {repo, git:init("/tmp/egit_owner")},
                       receive stop -> ok end end),
R = receive {repo, R0} -> R0 end,
git:status(R).   % #{}: fine while the owner lives
Owner ! stop.
git:status(R).   % reads freed memory
```

What the last call does varies, as freed memory does. I've seen:
- a wrong error (`path cannot exist in repository`);
- `badarg`, once the term's memory is reused (the handle then prints as
  `#Ref<0.0.0.0>`);
- in an eunit test, a segfault of the VM.

With `NIF_PRINT=1`, the trace shows the resource destroyed as soon as the
owner exits:

```
=egit=> Moved repo ownership 0x560b9c3ac350 [54]
=egit=> Decremented resource ref 0x560b9c3ac350 [937]
=egit=> Releasing resource 0x560b9c3ac350 [929]
=egit=> Releasing repository pointer 0x779b98008370 (0x560b9c3ac350) [40]
```

A related leak sits in the same function: when `enif_monitor_process`
fails, the `git_repository` is freed but the resource is never released.

I have a fix with tests, in a pull request that follows.

---

## The pull request

**Title:** Close a repository when its owner exits, without releasing it twice

Fixes #14.

This keeps the intent of the monitor, closing the repository when the
process that opened it exits, without the second release.

### The change

- `resource_down` now closes the repository rather than releasing the
  resource. The resource lives on until its last term is gone, as any
  resource does.
- Calls on a closed repository return `{error, closed}`.
- Every NIF gets its repository through `RepoRef`, a small guard in
  `git_utils.hpp` that holds the repository open while the call runs.
  This replaces the 35 `enif_get_resource(..., GIT_REPO_RESOURCE, ...)`
  lookups, plus the optional one in `git_config.hpp`.

  Freeing the `git_repository` directly in `resource_down` would not be
  enough: a call from another process may be running on a dirty scheduler
  at that moment.
- `GitRepoPtr` counts the running calls and a closed flag in one atomic
  word:
  - closing frees the repository if no call is running;
  - otherwise the last call to finish frees it;
  - a call that starts after closing gets `{error, closed}` without touching
    the repository.
  - The pointer is exchanged out before it is freed, so whichever of
    `close()`, `leave()` and the destructor runs first frees it, once.
- When `enif_monitor_process` fails, the resource is released (its
  destructor frees the repository) instead of being leaked.
- The `repository()` type is documented: the handle belongs to the process
  that opened it, other processes may use it while that process lives, and
  it is closed when it exits. `init`, `clone` and `open` point to it.

### Tests

Two eunit tests, in `src/git.erl`:

- `owner_exit_test`: a repository opened in a spawned process is used from
  the test process, then the owner exits. `status`, `list_branches` and
  `config_get` then return `{error, closed}`.
- `owner_exit_under_load_test`: four processes call `status` in a loop
  while the owner exits. Each must end on `{error, closed}`, never on
  another result or a crash.

On `upstream/main`, the first test crashes the VM (segfault), and the second
times out on garbage results. With the change:
- `make test` passes, 119 tests: the existing 117 and the two new ones;
- `make check` is clean;
- the build passes with and without `HAVE_FORMAT=1 HAVE_SRCLOC=1`.

### The alternative

Not monitoring at all: drop `enif_monitor_process` and `resource_down`, and
let the repository be freed with the resource, when its last term is gone.
That is a smaller change, and no call ever sees a closed repository.

The cost is losing what the monitor was there for. A handle that another
process still holds, or that sits in an ETS table, keeps the repository
open after its owner has exited. If you prefer that, I can rework the PR
that way.

---

Opened as [saleyn/egit#14](https://github.com/saleyn/egit/issues/14) (the
issue) and [saleyn/egit#15](https://github.com/saleyn/egit/pull/15) (the PR).
