# Upstreaming the fork

This fork's plan for workstream 28, which takes the generic work to
[saleyn/egit](https://github.com/saleyn/egit), offers it the Mix build, the
Elixir API and Mob support, and retires the fork. The global plan, with the
decisions and the other repositories' part, is
[marmoos_doc/plans/egit-upstream.md](https://github.com/marmoos-project/marmoos_doc/blob/main/plans/egit-upstream.md).
The Mob plugin is [marmoos-project/mob_egit](https://github.com/marmoos-project/mob_egit)
(28.13); its design is that repository's `docs/design.md`.

This file is the fork's: it is never proposed upstream.

## 1. Where the fork stands

- `upstream/main` is `384977b` (2026-09-18, "Implement custom configurable
  authentication"). It is also our merge base: upstream has not moved since.
- `mob` is 25 commits on top. Every consumer pins `79f67d8`, its
  second-to-last commit.
- There are no pull requests from us upstream. Upstream accepts outside
  ones (#10, OTP 29, merged 2026-06-17).
- Upstream's tests are eunit, at the end of `src/git.erl`, run by
  `make test`. Its CI (`.github/workflows/erlang.yml`) runs on the
  `erlang:27`, `erlang:28` and `erlang:29` images, with Debian's
  `libgit2-dev`, the latest g++, and `make check` (Dialyzer).
- Our 33 tests are ExUnit, in `test/egit_test.exs`. They need the host NIF
  that `mix test` builds.

## 2. What each commit carries

The PR column refers to the tasks of §6. "Mob" is the Mob part, which
goes to mob_egit in 28.13. "Fork" stays here.

| Commit | Subject | Goes to |
|---|---|---|
| `487a561`, `1f50622` | libgit2, mbedTLS submodules | Mob |
| `888bece` | Mob plugin first cut | Mob |
| `8ee1be1` | HTTPS on Android | `set_ssl_cert_locations/2` (`git.cpp`, `git.erl`): 28.9; manifest, mbedTLS config: Mob |
| `87c0d7e` | PLAN.md | Fork |
| `a0fc287`, `eab7fd6` | `mix egit.gen_sources` | Mob |
| `0d7e6ea` | Elixir wrapper | `lib/`, `mix.exs`, tests: 28.12; tolerant `on_load`: 28.6 |
| `df5ca3f` | Sign plugin | `OBJ_DIR` in `c_src/Makefile`: 28.6; headers moved into `c_src/`, signature, `mix.lock`: Mob |
| `a4b2894` | `index_add_gitlink/3` | 28.7 |
| `7e98278` | `Egit.status/2` | 28.12 |
| `3e226c1` | Host NIF in test builds | `compile.egit_nif`, the `native/` lookup in `on_load`: 28.12 |
| `dfa8f00`, `2a79410`, `fe25f82` | Re-sign | Mob |
| `9fce751` | Custom headers | headers (`git_network.hpp`, `git.cpp`, `git.erl`, README, CREDENTIALS.md): 28.9; `PushReport` (refused refs): 28.10; `Egit` docs: 28.12; `GitHttpServer`: ported in 28.9 |
| `e470396`, `d0c375e` | `.gitignore`, `.vscode/` removed | Fork |
| `da11eae` | iOS SecureTransport | Mob |
| `4c1e9cf` | No `basename(3)` | 28.6 |
| `9b39a72` | Packs, refs, author | `pack_*`, `ref_*`: 28.8; `commit/3` author and committer: 28.7; cherry-pick conflicts and cleanup, `reset/3` export: 28.6 |
| `89e5c64` | Empty commits, config delete | 28.7 |
| `66bb747` | Index read again | 28.6 |
| `6dc4b67` | `worktree_add/4` | 28.8 |
| `79f67d8` | Transfer progress | `progress` option: 28.9; `PushReport` progress hook: 28.10; `Egit` docs: 28.12 |
| `e6c1119` | `.claude/` | Fork |

`git_commit.hpp` is touched by 28.6 (cherry-pick cleanup, index read) and
28.7 (author, `allow_empty`). Of those two PRs, whichever merges second is
rebased on the other. `git.cpp`'s NIF table and `git_atoms.hpp` conflict
between every pair of PRs, trivially: the second one rebases.

## 3. The upstream pull requests

Each PR is branched from `upstream/main` in this fork, as `up/<topic>`, and
pushed here. The user opens it on saleyn/egit.

| Branch | Task | Commits | Based on |
|---|---|---|---|
| `up/fixes` | 28.6 | 6 | `upstream/main` |
| `up/commits-index` | 28.7 | 3 | `upstream/main` |
| `up/packs-refs` | 28.8 | 3 | `upstream/main` |
| `up/network-options` | 28.9 | 6 | `upstream/main` |
| `up/push-rejection` | 28.10 | 2 | `upstream/main` |
| `up/mix-elixir` | 28.12 | 3 | `upstream/main` |
| `up/hex-package` | 28.12 | 1 | `upstream/main` |

`mob` merges them in that order, then adds the Mix build and Elixir API,
the Mob plugin and the fork's own files. Its tree is the one consumers pin
(`79f67d8`, kept reachable by the `pin/79f67d8` branch), plus `docs/` and
`.claude/`. After a PR merges upstream, `mob` is rebuilt on the new
`upstream/main`, without that branch.

Found while cutting the branches, for the tests of 28.9 and 28.10:

- libgit2's local transport (a path or `file://` remote) sends no fetch
  progress on clone, reports garbage `bytes` in push progress (the
  packbuilder never counts them), and runs no server hook, so a refused
  push cannot be produced. Those tests need a real server: `git daemon
  --enable=receive-pack` on a `git://` URL runs `git-receive-pack` and its
  hooks (28.2's reproduction), with no HTTP server to write.
- upstream's own suite clones from GitHub (`clone_test_` and the tests after
  it), so it fails when github.com cannot be reached.

Each one:

- builds with the host Makefile, both with `HAVE_FORMAT=1 HAVE_SRCLOC=1` and
  without, as CI does (its default uses the `c_src/fmt` submodule);
- adds eunit tests in `src/git.erl`'s `-ifdef(TEST)` section, ported from
  the ExUnit tests that cover it, and passes `make test` and `make check`;
- documents its functions with `-doc`, as upstream does, and updates
  README.md or CREDENTIALS.md where they list options;
- bumps no version, and carries nothing Marmoos- or Mob-specific in its
  code, comments or commit messages. The Android CA store example in
  `set_ssl_cert_locations/2`'s doc stays: it is a use case, not a dependency.

### 28.5 The repository handle is released twice

`GitRepoPtr::to_enif_resource` releases the creator's reference, so the term
holds the only one. `resource_down`, called when the opening process exits,
calls `enif_release_resource` again. The resource is freed while another
process may still hold the term, and its next call reads freed memory.

The fix, on branch `up/repo-release` (one commit on `upstream/main`), merged
into `mob`:

- `resource_down` closes the repository and leaves the resource alive, and
  calls on a closed repository return `{error, closed}`.
- Freeing the `git_repository` in `resource_down`, as first planned, is not
  safe: a call from another process may be running on it on a dirty
  scheduler. So every NIF gets its repository through `RepoRef`
  (`git_utils.hpp`), which holds it open for the call. `GitRepoPtr` keeps
  the running calls and a closed flag in one atomic word, and the last one
  out frees the repository. The fork's own NIFs use `RepoRef` too.
- When `enif_monitor_process` fails, the resource is released rather than
  leaked.

The tests are `owner_exit_test` and `owner_exit_under_load_test`. On
`upstream/main` the first segfaults the VM and the second times out. With
the fix, both return `{error, closed}`.

The issue and PR texts are in
[upstream/repo-release.md](upstream/repo-release.md). The issue is
[saleyn/egit#14](https://github.com/saleyn/egit/issues/14), the PR
[saleyn/egit#15](https://github.com/saleyn/egit/pull/15). The issue goes first, so the maintainer can pick a different fix (not
monitoring at all is the alternative the PR offers).

saleyn/egit#12 (the Elixir layer) refers to this bug as "a separate issue":
once the PR is open, link it there in a comment.

### 28.6 Fixes

- The index is read again before `add`, `remove`, `move` and `commit`
  (`git_index_read(index, 0)`). The index is cached with the
  `git_repository`, so a change made by another process (git itself) was
  overwritten or committed stale.
- `cherry_pick/2` returns `{conflict, Paths}`, as its spec says.
  `git_cherrypick` returns 0 and leaves the conflicts in the index, so
  upstream's `GIT_EMERGECONFLICT` branch never runs and a conflicting pick
  returns `ok`. One path is reported per conflict, not one per stage.
- `commit/2` ends a cherry-pick (`git_repository_state_cleanup`), also when
  there was nothing to commit. Otherwise libgit2 refuses the next pick.
- `reset/3` is exported. It is defined and documented upstream, but missing
  from `-export`.
- `src_file_name/1` replaces `basename(3)` in error locations. glibc and
  bionic declare a GNU `basename` in `<string.h>`; Darwin declares only the
  POSIX one, in `<libgen.h>`, which takes a non-const `char*`.
- `OBJ_DIR` (default `_build/c_src`) keeps objects out of `c_src/`. It is
  presented as keeping build output out of the source tree; the Mob
  signature is not mentioned.
- `on_load` returns `ok` on `{error, {load_failed, _}}`, so the module loads
  without the library and calls raise `not_loaded`. Every other load error
  still fails. This one changes what a caller sees: a missing `.so` used to
  make `git` unloadable (`undef`). The PR says so; if the maintainer
  objects, it moves to 28.12, behind the Mix build.

The branch ends with a commit of four eunit tests (index, cherry-pick,
`reset/3`, loading without the library). All four fail on `upstream/main`
and pass on the branch, which `mob` merges. The PR text is
[upstream/fixes.md](upstream/fixes.md), opened as
[saleyn/egit#16](https://github.com/saleyn/egit/pull/16), merged on
2026-12-15.

Found while writing them: `add/2` skips a conflicted file
(`visit_matched_cb` adds only `GIT_STATUS_WT_MODIFIED` or `WT_NEW`), so a
conflict cannot be resolved through egit. The test resolves it with
`git add`. Not fixed in this PR.

### 28.7 Commits and the index

- `commit/3`, with `{author, Sig}`, `{committer, Sig}` and
  `{allow_empty, true}`. The `signature()` type is
  `{Name, Email[, Time[, OffsetSeconds]]}`.
- `config_delete/2`, which returns `{error, not_found}` for a key that is
  not set.
- `index_add_gitlink/3`.

The branch ends with a commit of four eunit tests, ported from the ExUnit
ones; `mob` merges it. The PR text is
[upstream/commits-index.md](upstream/commits-index.md), opened as
[saleyn/egit#17](https://github.com/saleyn/egit/pull/17), rebased on #16
and #19, merged on 2026-12-15. The review and the rebase changed
`index_add_gitlink/3`, and `mob` has none of it yet:

- a path that collides with index entries is refused;
- the index is read again before it is changed, as #16 does for the other
  writers.

#16 and #19 both defined the tests' `local_repo/1`, `commit_file/5` and
`sh/2`. They merged without a conflict, and `make test` no longer compiled
on `upstream/main`. The commit that removes the second set (`47da3de`) is
the first of both #17 and #18. So a clean merge of two PRs proves nothing:
run `make test` on the merged tree.

### 28.8 Packs, refs and worktrees

`pack_build/4`, `pack_index/2`, `ref_set/4`, `ref_delete/2` and
`worktree_add/4`. They use only APIs present since libgit2 1.0
(`git_packbuilder_*`, `git_indexer_new` with five arguments,
`git_worktree_add`), so they build against Debian's `libgit2-dev`. The
CI job's steps, run locally in the `erlang:27` image (libgit2 1.5.1, g++ 12
and the fmt fallback), confirm it: every test passes but the two that reach
github.com.

The branch ends with a commit of five eunit tests, ported from the ExUnit
ones; `mob` merges it. The PR text is
[upstream/packs-refs.md](upstream/packs-refs.md), opened as
[saleyn/egit#18](https://github.com/saleyn/egit/pull/18), rebased on #16
and #19, merged on 2026-12-15. The review's changes (refs only under
`refs/`, full 40-character ids, `badarg` on a single id in place of a list)
are not on `mob` yet. With #17 and #18 both in (`1cf619a`), `make check` and
`make test` pass on `upstream/main`, and its CI is green.

Offered in the review, for a later PR: a `pack_build` that streams the pack
to its file (`git_packbuilder_foreach`) instead of holding it in memory.

To run upstream's CI job locally: clone the branch (not `git archive`: with
g++ 12 the Makefile runs `git submodule update` for fmt), fill `c_src/fmt`
from the local clone's submodule, then in `docker run erlang:<otp>` install
the newest `g++-N` and `libgit2-dev` and run `make check` and `make test`.
Plain `make` only prints the help, in CI too.

### 28.9 Network options

- The `headers` option of clone, fetch, pull and push.
- The `progress` option (`{Pid, Ref}`, `{egit_progress, Ref, fetch | push,
  #{done, total, bytes}}`).
- `set_ssl_cert_locations/2`.

The tests need an HTTP git server: an Erlang port of
`test/support/git_http_server.ex`, on `gen_tcp`, running
`git http-backend`. git is present in the `erlang:*` images. A clone from a
local bare repository covers `progress` for fetch, and a push to it covers
push.

`PushReport` leaves this PR: here push installs only the progress
callback.

Done on `up/network-options`, merged into `mob`; the PR text is
[upstream/network-options.md](upstream/network-options.md), opened as
[saleyn/egit#19](https://github.com/saleyn/egit/pull/19), merged on
2026-12-15.

- The server is `test/git_http_server.erl`, a module of its own rather than
  test code in `src/git.erl`: rebar3 compiles `test/` for eunit only. It
  reports `{git_http, Method, Path, Headers}` to the process that started
  it.
- The tests: `http_headers_test_`, `http_header_refused_test_`,
  `http_progress_test_`, `network_options_badarg_test_` (a remote pid made
  with `binary_to_term` of a `NEW_PID_EXT`), `set_ssl_cert_locations_test`.
  They pass on OTP 29 / libgit2 1.9.1 and in the `erlang:27` image (libgit2
  1.5.1, g++ 12), where `git http-backend` is
  `/usr/lib/git-core/git-http-backend`.
- `rebar3 eunit --test=git:foo_test_` calls a generator without running
  the tests it returns (5 "tests" in 0.04 s). Run generators with
  `erl -pa _build/test/lib/egit/ebin -pa _build/test/lib/egit/test -eval
  'eunit:test([{generator, git, foo_test_}], [verbose])'` after
  `rebar3 eunit --module=git_http_server` has built them.
- On `mob`, `rebar3 eunit` and `mix test` share `_build/test/lib/egit`:
  after a rebar3 run, ExUnit failed 28 of 33 with `Egit.RepoSupervisor`
  not started. `rm -rf _build/test/lib/egit` and `mix test` again: 33/33.
- `set_ssl_cert_locations/2` adds to the default store with libgit2 on
  OpenSSL (`SSL_CTX_load_verify_locations`), and replaces it on mbedTLS,
  the device builds' backend, where a failed call leaves an empty chain
  (`vendor/libgit2/src/libgit2/streams/mbedtls.c`). The doc said
  "replaces" for both; corrected on the branch.

### 28.10 A refused push

This PR waits on the issue of 28.2, whose text is
[upstream/push-refusal.md](upstream/push-refusal.md), opened as
[saleyn/egit#11](https://github.com/saleyn/egit/issues/11). It was closed as
completed on 2026-12-15, right after #18 merged, with no comment. The form
(default or opt-in) is therefore not settled, and `upstream/main` (`1cf619a`)
does not install `push_update_reference`: a refused push still returns `ok`
there.

Today a refused ref is `ok`: libgit2 reports it through
`push_update_reference`, which egit does not install.
The fork returns `{error, {rejected, [{Ref, Reason}], Messages}}`, with the
server's `remote:` lines as `Messages`.

The PR is prepared in the default form; the text is
[upstream/push-rejection.md](upstream/push-rejection.md), opened as
[saleyn/egit#20](https://github.com/saleyn/egit/pull/20) on 2026-12-15. #11
being closed without an answer, the PR itself asks which form to take. If
upstream prefers opt-in, the result goes behind an option of `push/4`, for
instance `report_rejections => true`, and git_store's push then passes it (its
own task, in the global plan).

`up/push-rejection` is rebased on `upstream/main` (`1cf619a`), with three eunit
tests over #19's HTTP server. They fail on `upstream/main` and pass on the
branch, on OTP 29 and in the `erlang:27` image. Found while writing them:

- libgit2 itself refuses a non-fast-forward without force, as
  `{error, Binary}`. The server only refuses one that is forced
  (`receive.denyNonFastForwards`), as `rejected`.
- The `erlang:*` image has no git identity. Set `user.name` and `user.email`
  globally, as the CI workflow does, or 25 tests fail.

## 4. The Elixir API and the Mix build

### 28.11 Mob hooks out of the Elixir layer, in the fork

This step happens before anything is offered upstream, and changes no
consumer's code.

- **The network hook.** A behaviour, `Egit.Network` (named in 28.3), with
  `available?/0` and `subscribe/0`. `subscribe/0` makes the calling process
  receive `{:egit_network, :available}`. The module comes from
  `config :egit, :network`; without one, the network is always available.
  - `Egit.Repo` defers as it does today, through the hook in place of
    `Mob.Device`.
  - `{:egit, repo, {op, :deferred}}` and the retry one second after the app
    becomes active do not change.
  - The Mob part implements the hook with `Mob.Device.foreground?/0` and
    `Mob.Device.subscribe(:app)`, and sets `:network` when its application
    starts.
- **`Egit.path/1`** becomes the Mob part's `EgitMob.path/1`. `Egit.path/1`
  is kept as a deprecated delegate until marmoos_app's one call switches.
- **The APEX CA store** call moves from `Egit.Application` to the Mob
  part's application.
- `apply(Mob…, …)` calls are left only in the Mob part.

While the Mob part still lives in this fork, it is `lib/egit_mob/`, so that
28.13 moves a directory. The plugin is re-signed after this step.

Done on `mob`:

- `Egit.Network` (`lib/egit/network.ex`): the callbacks `available?/0`,
  `subscribe/0` (`:ok | {:error, term}`) and `unsubscribe/0`. `Egit.Repo`
  calls them in place of `Egit.foreground?/0` (removed) and `Mob.Device`.
  A failed `subscribe/0` leaves the operations on hold, as a missing
  `Mob.Device` did.
- `EgitMob.Network` starts **a relay process per subscriber**: `Mob.Device`
  sends `{:mob_device, :did_become_active}` to the subscribing process
  itself, and the hook's contract is `{:egit_network, :available}`. The
  relay subscribes in the caller's place, monitors it, and is killed by
  `unsubscribe/0`; `Mob.Device` monitors its subscribers and drops the
  relay's subscription when it dies. On a host the relay's subscribe fails
  and it exits `{:shutdown, _}`, which logs nothing.
- **`EgitMob.Application` is egit's `mod:`** in `mix.exs`, rather than a
  call from `Egit.Application`: a Mix project is one OTP application, so the
  Mob part can't have its own while it lives here, and this way
  `Egit.Application` names nothing of Mob. It sets `:network` only when the
  app has not, sets the APEX CA store, then returns
  `Egit.Application.start/2`. In mob_egit (28.13) it becomes that package's
  application callback, and egit's `mod:` goes back to `Egit.Application`.
- The only Mob name left outside `lib/egit_mob/` is `Egit.path/1`'s
  deprecated delegate. No consumer calls `Egit.path/1` or
  `Egit.foreground?/0` (marmoos_app, marmoos_model, marmoos_backend,
  git_store); git_store's `GitStore.Adapter` doc shows `Egit.path/1` in an
  example.
- Tests: `test/egit_network_test.exs` (`async: false`, the hook being
  application environment), with a test hook. 39 ExUnit tests pass.
- Checked on the Pixel 7 at `7a43aef`: with the app in the background
  (`effective=APP_BACKGROUND`), a fetch was `:deferred`, then `:ok` once the
  phone was woken. git_store (285 tests) and marmoos_app passed against it.

**The signature of `3016574` (28.5) was wrong.** It was made in a checkout
without the submodules: `Sign.sha256!/1` hashes a missing file as empty, so
all 178 `vendor/` files were signed empty and `c_src/fmt/` was left out (215
files instead of 794). It verified there, and fails in any checkout with the
submodules, which is what a Mob build fetches (`submodules: true`). No
consumer pinned a commit carrying it. Re-signed in `dcfc5ab`. To sign or
verify:

- Use a checkout with `c_src/fmt`, `vendor/libgit2` and `vendor/mbedtls` at
  their recorded commits, with nothing untracked or ignored in them
  (`git submodule status`, `git -C <sub> status --short --ignored`).
- `MIX_ENV=dev mix mob.plugin.sign`, then check the coverage: 794 files,
  197 under `c_src/fmt/`, 560 under `vendor/`, and only
  `priv/mob_plugin.coverage-2` hashed as empty.
- Verify in a fresh clone with its submodules (`git clone --no-local`, the
  submodule URLs set to `.git/modules/<path>`), with
  `MobDev.Plugin.Verify.verify_plugin("<clone>")`.

### 28.12 The process layer in Erlang, the Mix build and `Git`, upstream

[saleyn/egit#12](https://github.com/saleyn/egit/issues/12) (text:
[upstream/elixir-api.md](upstream/elixir-api.md)) was answered on 2026-12-14:
welcome, with the process layer in Erlang if possible, and the Elixir module
named `Git`. Both were decided on 2026-12-15. The branch is `up/mix-elixir`,
three commits on `upstream/main` (`1cf619a`); the PR text is
[upstream/git-repo.md](upstream/git-repo.md), opened as
[saleyn/egit#21](https://github.com/saleyn/egit/pull/21), merged on 2026-12-15
(`2a152fc`), its CI green on OTP 27, 28 and 29, and on Elixir 1.17 and the
latest.

| Here, on `mob` | Upstream |
|---|---|
| `Egit.Repo` (GenServer) | `git_repo` (`src/git_repo.erl`, gen_server and API) |
| `Egit.Application`, `Registry`, `DynamicSupervisor` | `egit_app`, `egit_sup`, `git_repo_reg` |
| `Egit` | `Git` (`lib/git.ex`), a thin module over `git_repo` |
| `Egit.workdir/1` | `Git.path/1`, absolute |
| `Egit.Network`: `available?/0`, `subscribe/0`, `unsubscribe/0` | `git_network`: `available/0`, `await/0` |

The messages `{:egit, repo, {op, :ok | :deferred | {:error, reason}}}` and the
results of `run` do not change. What does:

- **`run` refuses `clone`, `fetch`, `pull` and `push`**, with
  `{:error, :network_operation}`: added in the review, since they would block
  the repository's process. Call the functions of the same name.
- **A network operation runs in a process of its own**, with its own handle:
  `run` no longer waits for a fetch. A repository's network operations still
  run one at a time, in order.
- **`git_network:await/0` replaces the subscription.** It blocks, in the
  operation's process, until the network is back. mob_egit's relay process goes
  away, and the one-second wait before the retry moves into its `await/0`.
- **Operations asked for while one is on hold are told `:deferred` at once.**
  git_store waits for a report without a timeout, so it must get one.
- **Cloning into a path that is open returns `{:error, :already_open}`.** On
  `mob` it returns the open repository, and no `clone` message ever comes.
- **A refused push** comes out as `{:rejected, refs, messages}` once #20 is
  merged: it adds that reason to `git_repo`. Until then it is `ok`.

The Mix build:

- Mix loads the root project's config before it compiles a dependency (checked
  with Elixir 1.20, in every environment), so `config :egit, host_nif:` works.
  `EGIT_HOST_NIF` (`1`, `test`, `0`) overrides it.
- `true`, the default, builds into `priv/`; `:test` into `native/`, in a test
  build only; `false` never builds. When `mob` takes this, the app sets
  `:test`, the backend takes the default, and marmoos_os sets `false`, each in
  its own task of the global plan.

The Hex package doesn't hold the Mix build: rebar3_hex reads `files` and
`build_tools` from `src/egit.app.src`, which sets neither. The comment
proposing it, with the release ecto_git waits for, is
[upstream/hex-release.md](upstream/hex-release.md). The branch is
`up/hex-package`, its PR text [upstream/hex-package.md](upstream/hex-package.md),
to open once the comment is answered.

Found on the way, none of it fixed here:

- `git:pull` does not merge: in the NIF it is a fetch with another reflog
  message. `Egit.pull/3`'s doc says "fetches and merges", wrongly.
- `git:merge/2` takes a commit id, not a branch name as its doc says, and its
  fast-forward moves the branch without updating the working tree.
- `git:remote_add/3` refuses a string URL that its spec accepts.

## 5. Mob support

### 28.13 mob_egit

**Decided on 2026-12-13:** Mob support goes to a companion package,
**marmoos-project/mob_egit**, without waiting for upstream's answer to the
issue of 28.4 ([upstream/mob-support.md](upstream/mob-support.md), opened as
[saleyn/egit#13](https://github.com/saleyn/egit/issues/13)), which offered
both. The name follows the Mob plugins' (`mob_camera`, `mob_location`).

What moves there:

- `priv/mob_plugin.exs` (with a new `.sig`);
- `vendor/libgit2`, `vendor/mbedtls`, their `.gitmodules` URLs switched
  from `git@github.com:` to `https://github.com/`;
- `c_src/git2_features.h`, `egit_mbedtls_config.h`, `experimental.h`,
  `libgit2_sources.exs`;
- `lib/mix/tasks/egit.gen_sources.ex`, as `mix mob_egit.gen_sources`;
- `lib/egit_mob/` as `lib/`, the modules renamed `MobEgit`,
  `MobEgit.Network`, `MobEgit.Application`;
- PLAN.md, turned into its docs.

How it is built:

- A Mix project whose app and Mob plugin are both `:mob_egit`, depending on
  egit. Until upstream has released the NIF work and the Elixir layer, that
  is this fork's `mob` by `ref:`: `{:dep, :egit, "c_src/git.cpp"}` needs the
  fork's NIFs, and `MobEgit.Application` needs `Egit.Application` and
  `Egit.Network`. Then a released saleyn/egit.
- The manifest's NIF source is `{:dep, :egit, "c_src/git.cpp"}`, and
  `git.cpp` finds its `.hpp` files beside it. The includes are mob_egit's
  own `c_src`, then `vendor/libgit2/...` and `vendor/mbedtls/include`.
  `-DSTATIC_ERLANG_NIF_LIBNAME=git` is unchanged, as is the static NIF
  `git`.
- `MobEgit.Application` is mob_egit's own application callback, started by
  Mob as the `:mob_egit` plugin. It sets `config :egit, :network` and the
  APEX CA store, and no longer starts `Egit.Application`: egit starts its
  own.
- It is signed with the key marmoos_app trusts today, or a new one, which
  the app's task then lists. Sign it with its submodules checked out (§4,
  28.11).
- Checks: `mix mob.validate_plugin`, and a native build of marmoos_app on
  the Pixel 7 (clone over HTTPS, as in mob_egit's `docs/design.md`).

**`mob` no longer carries the Mob part.** It dropped `lib/egit_mob/`, the
manifest, signature and key, `vendor/libgit2`, `vendor/mbedtls`, the build
headers, `libgit2_sources.exs`, `egit.gen_sources`, PLAN.md, and the
`mob_dev` dependency (and with it `mix.lock`); egit's `mod:` is
`Egit.Application` again, and `Egit.path/1` is gone (no caller). That is
safe for the consumers: they pin commits (`79f67d8`), not the branch, and
whichever task bumps the app's egit adds mob_egit with it. egit's own
ExUnit tests: 38, the two of `EgitMob` gone.

Built into mob_egit:

- `c_src/mob_egit_build.c`, the plugin's one compiled source of its own.
  The signature covers the directory of every compiled source, not include
  roots, and `git.cpp` now comes from `deps/egit`: without a source in
  `c_src/`, the build headers and `libgit2_sources.exs` would go unsigned.
  It also checks that `git2_features.h` gives HTTPS through each
  platform's backend.
- Mob is still reached through `apply/3`: no Mob dependency, so no Mob
  version to keep in step with the app's. The tests run against a fake
  `Mob.Device` and `Mob.Storage` (`test/support/mob_fakes.ex`), including a
  deferred fetch run again through `Egit.Repo`.

## 6. Tasks

Workstream 28. The issues and PRs on saleyn/egit are opened by the user;
each task below prepares the branch or the text, and ends when the PR is
open (merged, for the tasks that say so).

- **28.1** The fork's history rebuilt as upstream branches.
  - A `pin/79f67d8` branch is pushed first: every consumer pins that
    commit, and once `mob` is rewritten nothing else keeps it reachable.
  - The `up/<topic>` branches of §3 are cut from `upstream/main`.
  - `mob` is rebuilt as `upstream/main`, those branches, then the Mob-only
    and fork-only commits.
  - `git diff 79f67d8 mob` is empty apart from this doc, so no consumer
    moves.
  - Requires: none.
- **28.2** Issue text for saleyn/egit: a push the server refuses returns
  `ok`; proposed: `{error, {rejected, Refs, Messages}}`, or an option.
  Requires: none.
- **28.3** Issue text: a Mix build and an Elixir API (§4), stating that the
  default build is rebar3's. Requires: none.
- **28.4** Issue text: Mob support in the tree (§5), with the costs for the
  maintainer (signature, submodules, no device CI) and egit_mob as the
  alternative. Requires: none.
- **28.5** PR: the double release in `resource_down`, with its issue.
  Requires: 28.1.
- **28.6** PR: fixes (index read again, cherry-pick conflicts and cleanup,
  `reset/3`, `basename`, `OBJ_DIR`, tolerant `on_load`). Requires: 28.1.
- **28.7** PR: `commit/3`, `config_delete/2`, `index_add_gitlink/3`.
  Requires: 28.1.
- **28.8** PR: `pack_build/4`, `pack_index/2`, `ref_set/4`, `ref_delete/2`,
  `worktree_add/4`. Requires: 28.1.
- **28.9** PR: `headers`, `progress`, `set_ssl_cert_locations/2`, with the
  Erlang HTTP test server. Requires: 28.1.
- **28.10** PR: a refused push, in the form 28.2 settled. Requires: 28.2,
  28.9.
- **28.11** The Mob hooks out of the Elixir layer, in the fork (`Egit.Network`,
  `lib/egit_mob/`, re-signed); consumers unchanged. Requires: 28.1.
- **28.12** PR: `mix.exs` and the Elixir API, default build rebar3's,
  `host_nif` setting. Requires: 28.3, 28.11.
- **28.13** Mob support in marmoos-project/mob_egit (decided 2026-12-13,
  §5). Requires: 28.4, 28.11.
- **28.14** The fork retired, once consumers pin a released upstream egit
  (and mob_egit): `mob` archived, README pointing upstream. Requires: 28.13;
  needs marmoos_app's and marmoos_backend's 28 tasks.
