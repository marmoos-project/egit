# Comment for saleyn/egit#12: a Hex release, with the Mix build

Fork-only. The text between the rules is a comment for
[saleyn/egit#12](https://github.com/saleyn/egit/issues/12), still open, whose
offer left the Hex package for later. ecto_git and mob_egit need this release:
Hex refuses git dependencies.

State on 2026-12-16: `main` (`2a152fc`) is at 0.3.1, untagged. Upstream's
release workflow runs by itself on `main` and waits for an approval there
([run](https://github.com/saleyn/egit/actions/runs/49562661799)). #20 sets
0.4.0.

How the package was checked: built with `rebar3 hex build` (rebar3_hex 7.3.0)
from #20's head (`7f28ef2`), then served by a local Hex registry to Mix projects
(Elixir 1.20.2, OTP 29).

| Package | Elixir project, plain dependency | With `manager: :mix` |
|---|---|---|
| as it is today | rebar3 build, no `Git` | fails, no `mix.exs` |
| `files` only | rebar3 build, no `Git`, `host_nif` ignored | Mix build |
| `files` and `build_tools` | Mix build, `Git`, `host_nif` followed | the same |

A plain dependency gave the same result through a package that depends on egit.
`mix hex.build` refuses to build a package whose dependency sets `manager:`
("Can't build package when :manager is set for dependency egit"), so a library
can't ask for the Mix build itself. The last package also compiles and loads in
a rebar3 project.

---

Thanks for merging #21! Two questions about the next Hex release.

**1. Could it wait for #20?** The release workflow for 0.3.1 is waiting for your
approval. #20 sets the version to 0.4.0, and includes the `git_repo` clause you
asked for in your review. If you are happy with it, releasing 0.4.0 instead of
0.3.1 would give everything at once. I'd like to publish
[ecto_git](https://github.com/marmoos-project/ecto_git) (the new name of
git_store) on Hex. It needs both #20 and #21, and Hex doesn't accept git
dependencies.

**2. Could the package include the Mix build and the `Git` module?** Today it
wouldn't. It takes two entries in `src/egit.app.src`:

```erlang
{files,       ["src", "c_src", "priv", "lib", "mix.exs", "rebar.config",
               "rebar.lock", "README.md", "CREDENTIALS.md", "LICENSE",
               "Makefile"]},
{build_tools, ["rebar3", "mix"]},
```

- **`files`**: rebar3_hex reads this list from `egit.app.src`, not from the `hex`
  section of `rebar.config`. The list there has no effect, which is also why
  `CREDENTIALS.md` is missing from the package. This is your list, with `lib`
  and `mix.exs` added.
- **`build_tools`**: without it, Mix builds egit with rebar3 even when `mix.exs`
  is in the package. An application can add `manager: :mix`, as for glazer, but a
  library can't: `mix hex.build` refuses a dependency with that option.

I built the package this way from #20 and used it from a local Hex registry. An
Elixir project gets `Git` and the `host_nif` setting with a plain
`{:egit, "~> 0.4"}`, and a rebar3 project builds it as before.

For Elixir projects that already use egit from Hex, Mix would then do the build
instead of rebar3. The NIF is built by the same Makefile, into `priv/`, but
Elixir 1.17 or later becomes necessary.

If that suits you, I can send it as a small PR, to merge before the release.

---
