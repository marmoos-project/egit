defmodule EgitNetworkTest do
  # The network hook is the application's environment: not async.
  use ExUnit.Case, async: false

  @moduletag :tmp_dir

  defmodule Hook do
    @moduledoc false
    # An Egit.Network whose availability the test sets, and which tells the
    # test who subscribes and unsubscribes.
    @behaviour Egit.Network

    def set(available?), do: :persistent_term.put({__MODULE__, :available}, available?)

    @impl true
    def available?, do: :persistent_term.get({__MODULE__, :available}, true)

    @impl true
    def subscribe do
      send(:persistent_term.get({__MODULE__, :owner}), {:hook, :subscribe, self()})
      :ok
    end

    @impl true
    def unsubscribe do
      send(:persistent_term.get({__MODULE__, :owner}), {:hook, :unsubscribe, self()})
      :ok
    end
  end

  setup do
    previous = Application.get_env(:egit, :network)
    Application.put_env(:egit, :network, Hook)
    :persistent_term.put({Hook, :owner}, self())
    Hook.set(true)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:egit, :network, previous),
        else: Application.delete_env(:egit, :network)
    end)

    %{previous: previous}
  end

  defp git!(args) do
    env = [
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_AUTHOR_NAME", "egit test"},
      {"GIT_AUTHOR_EMAIL", "egit@example.invalid"},
      {"GIT_COMMITTER_NAME", "egit test"},
      {"GIT_COMMITTER_EMAIL", "egit@example.invalid"}
    ]

    {out, 0} = System.cmd("git", args, env: env, stderr_to_stdout: true)
    out
  end

  # A clone of a local origin, whose remote then points at a port nothing
  # listens on: fetch fails with "failed to connect", a network error.
  defp unreachable_clone(dir) do
    origin = Path.join(dir, "origin")
    git!(["init", "--quiet", origin])
    File.write!(Path.join(origin, "a.txt"), "a\n")
    git!(["-C", origin, "add", "a.txt"])
    git!(["-C", origin, "commit", "--quiet", "-m", "a"])

    {:ok, repo} = Egit.clone("file://" <> origin, Path.join(dir, "clone"))
    assert_receive {:egit, ^repo, {:clone, :ok}}, 10_000

    git!([
      "-C",
      Path.join(dir, "clone"),
      "remote",
      "set-url",
      "origin",
      "http://127.0.0.1:1/x.git"
    ])

    {repo, origin}
  end

  @tag :nif
  test "unavailable: deferred, then run again once available", %{tmp_dir: dir} do
    {repo, origin} = unreachable_clone(dir)
    Hook.set(false)

    :ok = Egit.fetch(repo)
    assert_receive {:egit, ^repo, {:fetch, :deferred}}, 10_000
    assert_receive {:hook, :subscribe, ^repo}

    # Reachable again, and the network back.
    git!(["-C", Path.join(dir, "clone"), "remote", "set-url", "origin", "file://" <> origin])
    Hook.set(true)
    send(repo, {:egit_network, :available})

    refute_receive {:egit, ^repo, _}, 500
    assert_receive {:egit, ^repo, {:fetch, :ok}}, 10_000
    assert_receive {:hook, :unsubscribe, ^repo}
  end

  @tag :nif
  test "a second failure after the retry is reported", %{tmp_dir: dir} do
    {repo, _origin} = unreachable_clone(dir)
    Hook.set(false)

    :ok = Egit.fetch(repo)
    assert_receive {:egit, ^repo, {:fetch, :deferred}}, 10_000

    Hook.set(true)
    send(repo, {:egit_network, :available})
    assert_receive {:egit, ^repo, {:fetch, {:error, {:network, _}}}}, 10_000
  end

  @tag :nif
  test "available: the failure is reported at once", %{tmp_dir: dir} do
    {repo, _origin} = unreachable_clone(dir)

    :ok = Egit.fetch(repo)
    assert_receive {:egit, ^repo, {:fetch, {:error, {:network, _}}}}, 10_000
    refute_received {:hook, :subscribe, _}
  end

  @tag :nif
  test "without a network module, the failure is reported at once", %{tmp_dir: dir} do
    {repo, _origin} = unreachable_clone(dir)
    Application.delete_env(:egit, :network)

    :ok = Egit.fetch(repo)
    assert_receive {:egit, ^repo, {:fetch, {:error, {:network, _}}}}, 10_000
  end

  test "egit's application sets EgitMob.Network as the hook", %{previous: previous} do
    assert previous == EgitMob.Network
  end

  describe "EgitMob.Network without Mob" do
    test "the network is available and subscribe fails" do
      assert EgitMob.Network.available?()
      assert {:error, _} = EgitMob.Network.subscribe()
      assert :ok = EgitMob.Network.unsubscribe()
    end
  end
end
