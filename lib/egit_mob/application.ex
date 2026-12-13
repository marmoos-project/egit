defmodule EgitMob.Application do
  @moduledoc false
  # egit's application callback in this build (mix.exs `mod:`), started by
  # Mob at boot like every activated plugin's application
  # (Mob.Plugins.start/1), or by Egit's first call on a host. It sets up the
  # Mob side, then starts `Egit.Application`'s supervisor.
  #
  # Why the `mod:` rather than a call from `Egit.Application`: egit's
  # Elixir layer then names nothing of Mob, and the Mob part is one
  # directory plus this line of mix.exs. A Mix project is one OTP
  # application, so this cannot be an application of its own while it lives
  # in egit; as a separate package it becomes one, with this module as its
  # callback.
  use Application

  require Logger

  # Android 14+ keeps the system CA store in an updatable APEX module; the
  # path libgit2 is built with (/system/etc/security/cacerts, see
  # priv/mob_plugin.exs) can lag behind it.
  @apex_cacerts "/apex/com.android.conscrypt/cacerts"

  @impl Application
  def start(type, args) do
    # An app that configured its own hook keeps it.
    if Application.get_env(:egit, :network) == nil do
      Application.put_env(:egit, :network, EgitMob.Network)
    end

    use_apex_cacerts()
    Egit.Application.start(type, args)
  end

  defp use_apex_cacerts do
    if File.dir?(@apex_cacerts) do
      try do
        :ok = :git.set_ssl_cert_locations(nil, @apex_cacerts)
      catch
        # No NIF (host build): nothing to configure.
        :error, {:not_loaded, _} ->
          :ok

        kind, reason ->
          Logger.warning(
            "[egit] keeping the built-in CA store, #{@apex_cacerts} failed: " <>
              Exception.format_banner(kind, reason)
          )
      end
    end

    :ok
  end
end
