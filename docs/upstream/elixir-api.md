# Issue for saleyn/egit: a Mix build and an Elixir API

Fork-only (28.3, [docs/upstream.md](../upstream.md) §4, "28.12 `mix.exs`
and the Elixir API, upstream"). The text between the rules is the issue to
open on saleyn/egit, title first. What it describes is the state after
28.11 (the Mob calls moved out of `lib/egit/`), which is what 28.12 will
propose; the fork's `lib/` still has them today.

Once the issue on the double release (28.5) is open, link it from a
comment on #12 (the issue says "a separate issue").

---

**Title:** Offer: a Mix build and an Elixir API, with no change for current users

I maintain a fork of egit for Elixir applications, and would like to
propose its Elixir layer here rather than keep it in a fork. Since egit is
an Erlang library built by rebar3, I'm asking before sending anything.

### What I'd offer

- **`mix.exs`**, which reads its version from `src/egit.app.src`, so there
  is still one version to bump. Its compiler, `compile.egit_nif`, runs
  `make -C c_src` as rebar3's `pre_hooks` does, against the same system
  libgit2, with the same prerequisites (`make`, `pkg-config`).
- **An Elixir API**, in `lib/`:
  - `Egit` exposes `open`, `init`, `clone`, `close`, `fetch`, `pull`,
    `push`, `status`, `add` and `commit`, plus `run`, which calls any other
    `git` function on the repository.
  - `Egit.Repo` is a `GenServer` per repository: it opens or clones the
    repository and runs every operation on it.
  - `Egit.Application` starts a `Registry` and a `DynamicSupervisor` for
    those processes.
- **How the API behaves:**
  - Local operations are synchronous and return `{:ok, result}` or
    `{:error, reason}`.
  - Network operations return at once, and the result arrives in the
    caller's mailbox as `{:egit, repo, {op, :ok | {:error, reason}}}`, so a
    caller such as a LiveView or another `GenServer` never blocks on the
    network.
  - libgit2's error messages are classified into
    `{:network, msg} | {:certificate, msg} | {:git, term}`. Together with
    `:nif_not_loaded` and `:not_ready`, that lets a caller tell "offline,
    retry later" from a real failure.
- **ExUnit tests** for that layer, and a `mix test` job in the CI workflow
  beside the existing eunit one.

### What doesn't change

- **The rebar3 build.** `rebar.config`, the Makefiles and the eunit tests
  stay as they are. `src/git.erl` changes in one place: `on_load/0` also
  looks in `native/` (see below).
- **The Hex package.** It lists its `files` explicitly, without `mix.exs`
  or `lib/`, so it is published, and built by its users, exactly as today.
  Whether to add the Elixir layer to the package is a separate decision,
  later.
- **Mix users of the git repository.** For a git or path dependency, Mix
  prefers `mix.exs` over `rebar.config`, so adding a `mix.exs` changes how
  `{:egit, github: "saleyn/egit"}` is built. Its default therefore builds
  what rebar3 builds: the host NIF from `c_src/Makefile` into `priv/`, in
  every environment. `:git` behaves the same, and the Elixir modules are
  extra.

### One setting

```elixir
config :egit, host_nif: true | :test | false
```

`EGIT_HOST_NIF` (`1`, `test`, `0`) overrides it when set.

- `true`, the default, builds into `priv/`, as rebar3 does.
- `:test` builds only in a test build (`_build/test`), into `native/`
  instead of `priv/`. `git:on_load/0` looks in `priv/` first, then in
  `native/`.

  This is for applications built for another target than the host, such
  as mobile apps with Mob: they need the host NIF for their tests, but
  cross-compile the NIF they ship. Each build's
  `_build/<env>/lib/egit/priv` is a symlink to the dependency's source
  `priv/`. A host `.so` in `priv/` is therefore shared by every build, and
  gets packaged by any tool that bundles `priv/` for the target.
- `false` never builds: cross builds, or a system that runs without the
  NIF.

### A network hook

Mobile platforms cut background apps off the network. In that state, a
network operation can be put on hold rather than failed: the caller gets
`{:egit, repo, {op, :deferred}}`, and the operation runs again when the
network is back. egit carries no platform code for this, only a behaviour:

```elixir
defmodule Egit.Network do
  @callback available?() :: boolean()
  # The caller then receives {:egit_network, :available}.
  @callback subscribe() :: :ok
end
```

The module is set with `config :egit, :network`. Without one, the network
is always available and nothing is ever deferred, so a server application
sees plain results.

### Why one process per repository

- libgit2 objects, a `git_repository` included, must not be used from two
  threads at once, and NIF calls from different processes can run at the
  same time. Running every operation in the process that owns the handle
  serialises them, whichever process asks.
- The handle is only safe in the process that opened it. The NIF frees the
  repository when that process exits, while other processes may still hold
  the term. I'll describe that in a separate issue, since it concerns
  `git` itself. With one owner per repository, an Elixir caller never holds
  the handle.

### Questions

1. Is a Mix build and an Elixir layer welcome in this repository? Or would
   you rather it lived in a companion package (say `egit_ex`) depending on
   `egit` from Hex? Then `lib/` would live there, and this repository would
   only get `mix.exs`, for the `host_nif` setting, which the rebar3 build
   cannot offer.
2. Is `Egit.Network`, with `available?/0` and `subscribe/0`, a good name
   and shape for the hook? Or do you prefer something else, such as a
   plain function in the config?

If the answer is yes, I'll send it as one pull request: `mix.exs`, `lib/`,
`test/` and the CI job.

---

Opened as [saleyn/egit#12](https://github.com/saleyn/egit/issues/12).
