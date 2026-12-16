# PR for saleyn/egit: the Mix build in the Hex package

Fork-only (28.12, [docs/upstream.md](../upstream.md) §4, "28.12"). The text
between the rules is the pull request to open on saleyn/egit from
`up/hex-package`, title first, once the comment of
[hex-release.md](hex-release.md) has an answer. The branch is one commit on
`upstream/main` (`2a152fc`), and doesn't change the version.

---

**Title:** Hex package: include the Mix build and the `Git` module

As proposed in #12, the Hex package now holds `mix.exs` and `lib/`, and tells Mix
to use them. An Elixir project gets the `Git` module and the `host_nif` setting
from Hex, as it does from git.

### What changes

- **`files` moves from `rebar.config` to `src/egit.app.src`**, with `lib` and
  `mix.exs` added. rebar3_hex only reads it there. The list in `rebar.config`
  had no effect: the package used rebar3_hex's default files, without
  `CREDENTIALS.md` and the `Makefile`.
- **`build_tools` is `["rebar3", "mix"]`.** Without it, Mix builds the package
  with rebar3 even when it holds a `mix.exs`. An application can set
  `manager: :mix`, but a library published on Hex can't: `mix hex.build` refuses
  a dependency with that option.
- **The README** no longer says that the Mix build is for git dependencies only.

### What changes for current users

- **Erlang projects:** nothing.
- **Elixir projects that use egit from Hex:** Mix does the build instead of
  rebar3. The same Makefile builds the NIF, into `priv/`, but Elixir 1.17 or
  later becomes necessary.

The version doesn't change here.

### Tests

There is no new test in the suite, since only the package changes. `rebar3 eunit`,
`rebar3 dialyzer` and `mix test` pass on OTP 29. I built the package with
`rebar3 hex build` and used it:

- from a local Hex registry, in an Elixir 1.20 project, with each `host_nif`
  setting, and through another package that depends on egit;
- in a rebar3 project, which compiles it and loads the NIF.

---
