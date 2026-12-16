# PR for saleyn/egit: the Mix build in the Hex package

Fork-only (28.12, [docs/upstream.md](../upstream.md) §4, "28.12"). The text
between the rules is the pull request opened on saleyn/egit from
`up/hex-package`, title first. The branch is one commit on `upstream/main`
(`ac42828`).

Upstream's release workflow runs by itself on `main` when the version has no
tag, then waits for an approval. On 2026-12-16 it waits with 0.4.0. Merging this
starts another run, still for 0.4.0. If 0.4.0 is released first, the branch has
to set 0.4.1.

How the package was checked: built with `rebar3 hex build` (rebar3_hex 7.3.0),
then served by a local Hex registry to Mix projects (Elixir 1.20.2, OTP 29).

| Package | Elixir project, plain dependency | With `manager: :mix` |
|---|---|---|
| as it is on `main` | rebar3 build, no `Git` | fails, no `mix.exs` |
| `files` only | rebar3 build, no `Git`, `host_nif` ignored | Mix build |
| `files` and `build_tools` | Mix build, `Git`, `host_nif` followed | the same |

A plain dependency gave the same result through a package that depends on egit.

---

**Title:** Hex package: include the Mix build and the `Git` module

Thanks for merging #20 and #21! **Could this go in before you approve the 0.4.0
release?** Without it, the Hex package has no `mix.exs` and no `Git` module. I
left that out of #21, as a separate decision. The version stays at 0.4.0: after
the merge, the release workflow should start again with this commit.

With this change, an Elixir project gets the `Git` module and the `host_nif`
setting from Hex, as it does from git. I need it to publish
[ecto_git](https://github.com/marmoos-project/ecto_git) (the new name of
git_store), since Hex doesn't accept git dependencies.

### What changes

- **`files` moves from `rebar.config` to `src/egit.app.src`**, with `lib` and
  `mix.exs` added. rebar3_hex only reads it there. The list in `rebar.config`
  had no effect: the package used rebar3_hex's default files, without
  `CREDENTIALS.md` and the `Makefile`.
- **`build_tools` is `["rebar3", "mix"]`.** Without it, Mix builds the package
  with rebar3 even when it holds a `mix.exs`. An application can set
  `manager: :mix`, as for glazer, but a library published on Hex can't:
  `mix hex.build` refuses a dependency with that option.
- **The README** no longer says that the Mix build is for git dependencies only.

### What changes for current users

- **Erlang projects:** nothing.
- **Elixir projects that use egit from Hex:** Mix does the build instead of
  rebar3. The same Makefile builds the NIF, into `priv/`, but Elixir 1.17 or
  later becomes necessary.

### Tests

There is no new test in the suite, since only the package changes. `rebar3 eunit`,
`rebar3 dialyzer` and `mix test` pass on OTP 29. I built the package with
`rebar3 hex build` and used it:

- from a local Hex registry, in an Elixir 1.20 project, with each `host_nif`
  setting, and through another package that depends on egit;
- in a rebar3 project, which compiles it and loads the NIF.

---

Opened as [saleyn/egit#22](https://github.com/saleyn/egit/pull/22), merged on
2026-12-16 (`6966267`).
