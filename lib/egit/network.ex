defmodule Egit.Network do
  @moduledoc """
  Whether the network can be used now, and a way to hear when it can again.

  `Egit.Repo` asks `available?/0` when a network operation fails to resolve
  or reach its host. If the network is not available, the operation is put
  on hold (`{:egit, repo, {op, :deferred}}`), and the repository subscribes;
  `{:egit_network, :available}` then runs it again. A platform that cuts
  applications off the network, such as a phone's background state,
  implements this behaviour and names the module in the application
  environment:

      config :egit, network: MyApp.Network

  Without one, the network is always available: a failed operation is
  reported at once.
  """

  @doc "Whether network operations can be expected to work now."
  @callback available?() :: boolean()

  @doc """
  Makes the calling process receive `{:egit_network, :available}` each time
  the network becomes available, until `unsubscribe/0`, or until the
  process exits.
  """
  @callback subscribe() :: :ok | {:error, term()}

  @doc "Stops what `subscribe/0` started, for the calling process."
  @callback unsubscribe() :: :ok

  @doc false
  @spec available?() :: boolean()
  def available? do
    case impl() do
      nil -> true
      module -> module.available?()
    end
  end

  @doc false
  @spec subscribe() :: :ok | {:error, term()}
  def subscribe do
    case impl() do
      nil -> {:error, :no_network_module}
      module -> module.subscribe()
    end
  end

  @doc false
  @spec unsubscribe() :: :ok
  def unsubscribe do
    case impl() do
      nil -> :ok
      module -> module.unsubscribe()
    end
  end

  defp impl, do: Application.get_env(:egit, :network)
end
