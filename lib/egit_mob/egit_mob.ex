defmodule EgitMob do
  @moduledoc """
  What egit needs from Mob, kept apart from `Egit` so that the Elixir layer
  depends on no platform.

  - `EgitMob.Application` starts with egit: it sets `EgitMob.Network` as
    egit's network hook (`Egit.Network`) and, on Android, the CA store.
  - `EgitMob.Network` holds network operations while the app is in the
    background (Android cuts background apps off the network) and runs them
    again when it becomes active.
  - `path/1` says where a repository lives on the device.

  Mob is reached through `apply/3`: egit builds and runs without it, and on
  a host the network is always available.
  """

  @doc """
  Where to keep a repository named `name`: `<documents>/git/<name>`, the
  documents directory being `Mob.Storage.dir(:documents)`. Never put one
  under `MOB_BEAMS_DIR`: a deploy replaces it.
  """
  @spec path(String.t()) :: Path.t()
  def path(name) do
    documents =
      try do
        apply(Mob.Storage, :dir, [:documents])
      rescue
        UndefinedFunctionError ->
          raise ArgumentError, "EgitMob.path/1 needs Mob.Storage; give a full path instead"
      end

    Path.join([documents, "git", name])
  end
end
