defmodule Egit.MixProject do
  use Mix.Project

  # Mix build of egit, with its Elixir layer (lib/). rebar.config and the
  # Makefiles stay the upstream host build. In a Mob app the NIF is static,
  # built by mob_egit (marmoos-project/mob_egit) from c_src/git.cpp.
  #
  # A host NIF is built from c_src/Makefile, against the system libgit2, by
  # `mix compile.egit_nif` (lib/mix/tasks/compile.egit_nif.ex): in the test
  # build only, see there.
  def project do
    [
      app: :egit,
      version: "0.3.0",
      elixir: "~> 1.18",
      language: :erlang,
      compilers: Mix.compilers() ++ [:egit_nif],
      # Test helpers, loaded by test/test_helper.exs: not tests.
      test_ignore_filters: [&String.starts_with?(&1, "test/support/")],
      deps: []
    ]
  end

  # Mirrors src/egit.app.src, which Mix does not read.
  def application do
    [
      description: ~c"Native git Erlang interface library",
      mod: {Egit.Application, []},
      extra_applications: [:logger]
    ]
  end
end
