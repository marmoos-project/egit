defmodule Egit.Application do
  @moduledoc false
  # Started by the first Egit call (`Application.ensure_all_started/1`), or
  # by whatever starts egit's application at boot.
  use Application

  @impl Application
  def start(_type, _args) do
    children = [
      {Registry, keys: :unique, name: Egit.Registry},
      {DynamicSupervisor, name: Egit.RepoSupervisor, strategy: :one_for_one}
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: Egit.Supervisor)
  end
end
