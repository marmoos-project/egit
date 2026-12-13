defmodule EgitMob.Network do
  @moduledoc """
  `Egit.Network` on Mob: the network is available while the app is in the
  foreground (`Mob.Device.foreground?/0`), and becomes available again when
  the app does (`{:mob_device, :did_become_active}`).

  Android cuts background apps off the network: with the screen locked or
  the app not in front, every DNS lookup fails.

  `Mob.Device` sends its events to the process that subscribed, so
  `subscribe/0` starts a relay that subscribes in the caller's place and
  turns `:did_become_active` into `{:egit_network, :available}`. The relay
  stops with `unsubscribe/0` or when the caller exits; `Mob.Device` drops
  its subscription when it stops.

  Without Mob (a host), the network is always available and `subscribe/0`
  fails.
  """
  @behaviour Egit.Network

  @relay {__MODULE__, :relay}
  @subscribe_timeout 5_000

  @impl Egit.Network
  def available? do
    apply(Mob.Device, :foreground?, [])
  rescue
    _ -> true
  end

  @impl Egit.Network
  def subscribe do
    case Process.get(@relay) do
      pid when is_pid(pid) ->
        if Process.alive?(pid), do: :ok, else: start_relay()

      nil ->
        start_relay()
    end
  end

  @impl Egit.Network
  def unsubscribe do
    case Process.delete(@relay) do
      pid when is_pid(pid) -> Process.exit(pid, :kill)
      nil -> :ok
    end

    :ok
  end

  defp start_relay do
    caller = self()
    ready = make_ref()
    {pid, monitor} = spawn_monitor(fn -> relay(caller, ready) end)

    receive do
      {^ready, :ok} ->
        Process.demonitor(monitor, [:flush])
        Process.put(@relay, pid)
        :ok

      {:DOWN, ^monitor, :process, ^pid, reason} ->
        {:error, reason}
    after
      @subscribe_timeout ->
        Process.exit(pid, :kill)
        Process.demonitor(monitor, [:flush])
        {:error, :timeout}
    end
  end

  defp relay(caller, ready) do
    try do
      :ok = apply(Mob.Device, :subscribe, [:app])
    catch
      # No Mob.Device (a host): start_relay/0 sees the relay go down, and
      # nothing is logged.
      kind, reason -> exit({:shutdown, {kind, reason}})
    end

    monitor = Process.monitor(caller)
    send(caller, {ready, :ok})
    relay_loop(caller, monitor)
  end

  defp relay_loop(caller, monitor) do
    receive do
      {:mob_device, :did_become_active} ->
        send(caller, {:egit_network, :available})
        relay_loop(caller, monitor)

      {:DOWN, ^monitor, :process, _, _} ->
        :ok

      _other ->
        relay_loop(caller, monitor)
    end
  end
end
