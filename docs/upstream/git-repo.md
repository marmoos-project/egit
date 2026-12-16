# PR for saleyn/egit: a process per repository, and the Mix build

Fork-only (28.12, [docs/upstream.md](../upstream.md) §4, "28.12"). The text
between the rules is the pull request to open on saleyn/egit, from
`marmoos-project/egit:up/mix-elixir` into `main`, title first. The branch is
three commits on `upstream/main` (`1cf619a`). It follows saleyn's answer on
[saleyn/egit#12](https://github.com/saleyn/egit/issues/12); the issue's own
text is [elixir-api.md](elixir-api.md).

---

**Title:** Add git_repo, a process per repository, a Mix build and the Git module for Elixir

This is the proposal of #12, changed after your comments: the process layer is
now in Erlang, and Elixir only gets a thin module on top, named `Git`.

```erlang
{ok, Repo} = git_repo:clone("https://github.com/saleyn/egit.git", "/tmp/egit"),
receive {egit, Repo, {clone, ok}} -> ok end,
ok = git_repo:fetch(Repo),               % returns at once
{ok, Status} = git_repo:status(Repo),    % does not wait for the fetch
receive {egit, Repo, {fetch, Result}} -> Result end.
```

There is one commit for each part.

### 1. `git_repo`, in Erlang

Each repository is a `gen_server` that owns its handle. A path has one process.

- **Local operations** (`status`, `add`, `commit`, and any other function of
  `git` with `run/2,3,4`) run in that process, one at a time.
- **Network operations** (`clone`, `fetch`, `pull`, `push`) return at once, and
  the caller receives the result.
- **Errors** are sorted into `{network, Msg}`, `{certificate, Msg}` and
  `{git, Reason}`.

### 2. The Mix build

`mix.exs` reads its version and application from `src/egit.app.src`, and runs
`c_src/Makefile` as rebar3 does, into `priv/`. `config :egit, host_nif:` can
change that. An Elixir project that uses egit from git gets this build without
`manager: :mix`: Mix prefers `mix.exs` when a git dependency has both.

### 3. `Git`, in Elixir

Default arguments and Elixir paths over `git_repo`, with ExUnit tests and a CI
job on Elixir 1.17 and the latest.

### Your three points

1. **A long network operation blocking the owner.** You were right, my version
   did that. Each network operation now runs in a process of its own, with its
   own handle on the repository, so libgit2 never sees one handle in two
   threads. A repository's network operations run one at a time, in order.
   `network_does_not_block` tests it against a server that never answers.
2. **The unclear network hook.** It is now a plain callback that the worker
   calls. `git_network` is a behaviour with two functions: `available/0`, and
   `await/0`, which blocks until the network is back. There is no subscription
   and no message to specify. Without a module, nothing is ever put on hold.
3. **`host_nif: :test` and `priv/`.** This mode never writes to `priv/`: it
   builds into `_build/test/lib/egit/native/`, and `on_load` looks there when
   `priv/` has no library. The default does write to `priv/`, which every
   environment shares, and the task's documentation says so.

### What changes for current users

- **egit's application now has a supervisor**, with a small registry and no
  repository to start with. The functions of `git` don't use it, and work
  without the application started.
- **`on_load` also looks in `native/`**, after `priv/`.
- The NIF, the rebar3 build and the Hex package's `files` don't change. The
  package gets `git_repo` with the rest of `src/`, and not the Elixir module.

### Worth knowing

- `git:pull` fetches and does not merge, so `git_repo:pull` does the same, and
  its documentation says so.
- Closing a repository is immediate, but libgit2 can't be interrupted: a
  transfer under way ends in the background.
- The `git_cli` package also defines a module named `Git`. A project can't use
  both.
- #20 is independent. Once both are merged, a refused push should come out of
  `git_repo` as `{error, {rejected, Refs, Messages}}`: I'll add that to
  whichever is merged second.

### Tests

- 16 new eunit tests: 15 for `git_repo` in `test/git_repo_tests.erl`, and one
  for `native/`. None of them reaches an outside host.
- `make check` and `make test` pass with OTP 29, and with OTP 27 in the
  `erlang:27` image. The Mix job's steps pass in the `elixir:1.17` image.
- I also built egit as a dependency of a Mix project, with each `host_nif`
  setting and in a release, and of a rebar3 project.

---

Opened as [saleyn/egit#21](https://github.com/saleyn/egit/pull/21), merged on
2026-12-15.
