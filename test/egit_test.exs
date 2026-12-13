defmodule EgitTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  defp commit_file(repo, name, content) do
    File.write!(Path.join(Egit.workdir(repo), name), content)
    {:ok, _} = Egit.add(repo, name)
    {:ok, {:ok, sha}} = Egit.commit(repo, "add #{name}")
    sha
  end

  defp configure(repo) do
    {:ok, :ok} = Egit.run(repo, :config_set, ["user.name", "egit test"])
    {:ok, :ok} = Egit.run(repo, :config_set, ["user.email", "egit@example.invalid"])
  end

  describe "local operations" do
    @describetag :nif

    test "init, add, commit, status, log", %{tmp_dir: dir} do
      {:ok, repo} = Egit.init(Path.join(dir, "work"))
      configure(repo)

      sha = commit_file(repo, "README.md", "hello\n")

      assert {:ok, status} = Egit.status(repo)
      assert status == %{}
      assert {:ok, [^sha]} = Egit.run(repo, :rev_list, [["HEAD"], []])
      assert :ok = Egit.close(repo)
      refute Process.alive?(repo)
    end

    test "open of a missing repository is an error, not a crash", %{tmp_dir: dir} do
      assert {:error, {:git, message}} = Egit.open(Path.join(dir, "nope"))
      assert message =~ "Failed to open git repo"
    end

    test "close is idempotent", %{tmp_dir: dir} do
      {:ok, repo} = Egit.init(Path.join(dir, "work"))
      assert :ok = Egit.close(repo)
      assert :ok = Egit.close(repo)
    end
  end

  describe "gitlinks" do
    @describetag :nif

    # A submodule recorded without being checked out: the target is a sibling
    # repository, and the gitlink's path is an empty directory.
    setup %{tmp_dir: dir} do
      {:ok, target} = Egit.init(Path.join(dir, "ship"))
      configure(target)
      sha = commit_file(target, "meta.md", "ship\n")

      {:ok, repo} = Egit.init(Path.join(dir, "voyage"))
      configure(repo)
      commit_file(repo, ".gitmodules", ~s([submodule "ship"]\n\tpath = ship\n\turl = ../ship\n))
      File.mkdir_p!(Path.join(dir, "voyage/ship"))

      %{repo: repo, target: target, sha: sha}
    end

    defp tree(repo) do
      {:ok, %{type: :tree, commits: entries}} = Egit.run(repo, :cat_file, ["HEAD:"])
      entries
    end

    test "a gitlink to a commit of another repository round-trips", %{repo: repo, sha: sha} do
      assert {:ok, :ok} = Egit.run(repo, :index_add_gitlink, ["ship", sha])
      assert {:ok, {:ok, _}} = Egit.commit(repo, "link ship")

      assert {"ship", "commit", ^sha, 0o160000} = List.keyfind(tree(repo), "ship", 0)
      assert {:ok, %{}} == Egit.status(repo)
    end

    test "a gitlink is replaced, and removed with remove/2", %{
      repo: repo,
      target: target,
      sha: sha
    } do
      {:ok, :ok} = Egit.run(repo, :index_add_gitlink, ["ship", sha])
      {:ok, {:ok, _}} = Egit.commit(repo, "link ship")

      sha2 = commit_file(target, "meta.md", "ship 2\n")
      assert {:ok, :ok} = Egit.run(repo, :index_add_gitlink, ["ship", sha2])
      {:ok, {:ok, _}} = Egit.commit(repo, "move ship")
      assert {"ship", "commit", ^sha2, 0o160000} = List.keyfind(tree(repo), "ship", 0)

      assert {:ok, :ok} = Egit.run(repo, :remove, ["ship"])
      {:ok, {:ok, _}} = Egit.commit(repo, "unlink ship")
      refute List.keyfind(tree(repo), "ship", 0)
    end

    test "without its empty directory, a gitlink shows as deleted", %{
      tmp_dir: dir,
      repo: repo,
      sha: sha
    } do
      {:ok, :ok} = Egit.run(repo, :index_add_gitlink, ["ship", sha])
      {:ok, {:ok, _}} = Egit.commit(repo, "link ship")

      File.rmdir!(Path.join(dir, "voyage/ship"))
      assert {:ok, %{worktree: [deleted: "ship"]}} = Egit.status(repo)
    end

    test "an invalid commit id is an error", %{repo: repo, sha: sha} do
      assert {:ok, {:error, "Invalid commit id abc"}} =
               Egit.run(repo, :index_add_gitlink, ["ship", "abc"])

      assert {:ok, {:error, message}} =
               Egit.run(repo, :index_add_gitlink, ["ship", String.duplicate("z", 40)])

      assert message =~ "Invalid commit id"
      assert {:ok, {:error, _}} = Egit.run(repo, :index_add_gitlink, ["ship", sha <> "0"])
    end
  end

  describe "packs, refs and commits without a git server" do
    @describetag :nif

    # A writer and a holder, each with its own clone of a common origin: the
    # writer's commits reach the holder only as a pack.
    setup %{tmp_dir: dir} do
      {:ok, origin} = Egit.init(Path.join(dir, "origin"))
      configure(origin)
      base = commit_file(origin, "a.txt", "a\n")
      url = "file://" <> Path.join(dir, "origin")

      [writer, holder] =
        for {name, who} <- [{"writer", "Writer"}, {"holder", "Holder"}] do
          {:ok, repo} = Egit.clone(url, Path.join(dir, name))
          assert_receive {:egit, ^repo, {:clone, :ok}}, 10_000
          {:ok, :ok} = Egit.run(repo, :config_set, ["user.name", who])
          {:ok, :ok} = Egit.run(repo, :config_set, ["user.email", "#{name}@example.invalid"])
          repo
        end

      %{writer: writer, holder: holder, base: base, pack: Path.join(dir, "sent.pack")}
    end

    defp pack_dir(repo), do: Path.join([Egit.workdir(repo), ".git", "objects", "pack"])

    # The writer's commits from `base` to `want`, indexed into the holder.
    defp send(writer, holder, want, base, pack) do
      assert {:ok, {:ok, %{objects: n}}} =
               Egit.run(writer, :pack_build, [[want], [base], pack])

      assert {:ok, {:ok, %{objects: ^n, received: ^n}}} =
               Egit.run(holder, :pack_index, [pack])

      n
    end

    defp author(repo, sha) do
      {:ok, %{author: author, time: time}} =
        Egit.run(repo, :commit_lookup, [sha, [:author, :time]])

      {author, time}
    end

    test "a pack built by the writer is indexed by the holder, which then resolves it",
         %{writer: writer, holder: holder, base: base, pack: pack} do
      commit_file(writer, "b.txt", "b\n")
      sha = commit_file(writer, "c.txt", "c\n")

      assert {:ok, {:error, _}} = Egit.run(holder, :rev_parse, [sha <> "^{commit}"])

      # Two commits, their two trees and the two new blobs.
      before = File.ls!(pack_dir(holder))
      assert send(writer, holder, sha, base, pack) == 6
      assert [_, _] = File.ls!(pack_dir(holder)) -- before
      assert {:ok, {:ok, ^sha}} = Egit.run(holder, :rev_parse, [sha <> "^{commit}"])
      assert {:ok, %{data: "c\n"}} = Egit.run(holder, :cat_file, [sha <> ":c.txt"])
    end

    test "a have the writer never saw is skipped", %{writer: writer, holder: holder, pack: pack} do
      sha = commit_file(writer, "b.txt", "b\n")
      unknown = commit_file(holder, "h.txt", "h\n")
      {:ok, {:ok, base}} = Egit.run(writer, :rev_parse, ["HEAD~1"])

      assert {:ok, {:ok, %{objects: 3}}} =
               Egit.run(writer, :pack_build, [[sha], [base, unknown], pack])
    end

    test "a truncated or corrupt pack is an error and leaves nothing behind",
         %{writer: writer, holder: holder, base: base, pack: pack} do
      sha = commit_file(writer, "b.txt", "b\n")
      {:ok, {:ok, _}} = Egit.run(writer, :pack_build, [[sha], [base], pack])
      bytes = File.read!(pack)
      before = File.ls!(pack_dir(holder))

      for broken <- [
            binary_part(bytes, 0, div(byte_size(bytes), 2)),
            binary_part(bytes, 0, 12) <> :binary.copy(<<0xFF>>, byte_size(bytes) - 12),
            "not a pack"
          ] do
        File.write!(pack, broken)
        assert {:ok, {:error, _}} = Egit.run(holder, :pack_index, [pack])
        assert File.ls!(pack_dir(holder)) == before
      end

      assert {:ok, {:error, _}} = Egit.run(holder, :pack_index, [pack <> ".missing"])
    end

    test "a ref is set and deleted without a checkout",
         %{writer: writer, holder: holder, base: base, pack: pack} do
      sha = commit_file(writer, "b.txt", "b\n")
      send(writer, holder, sha, base, pack)
      ref = "refs/remotes/peer/writer/main"

      assert {:ok, :ok} = Egit.run(holder, :ref_set, [ref, sha, false])
      assert {:ok, {:ok, ^sha}} = Egit.run(holder, :rev_parse, [ref])
      assert {:ok, {:ok, ^base}} = Egit.run(holder, :rev_parse, ["HEAD"])
      assert {:ok, %{}} == Egit.status(holder)
      refute File.exists?(Path.join(Egit.workdir(holder), "b.txt"))

      # An existing ref moves only when forced.
      assert {:ok, {:error, _}} = Egit.run(holder, :ref_set, [ref, base, false])
      assert {:ok, :ok} = Egit.run(holder, :ref_set, [ref, base, true])
      assert {:ok, {:ok, ^base}} = Egit.run(holder, :rev_parse, [ref])

      assert {:ok, :ok} = Egit.run(holder, :ref_delete, [ref])
      assert {:ok, {:error, _}} = Egit.run(holder, :rev_parse, [ref])
      assert {:ok, {:error, _}} = Egit.run(holder, :ref_delete, [ref])

      # An object the repository does not hold, or a malformed id.
      missing = String.duplicate("1", 40)
      assert {:ok, {:error, _}} = Egit.run(holder, :ref_set, [ref, missing, false])
      assert {:ok, {:error, "Invalid object id abc"}} = Egit.run(holder, :ref_set, [ref, "abc", false])
    end

    test "cherry-picks committed with the writer as author, the holder as committer",
         %{writer: writer, holder: holder, base: base, pack: pack} do
      first = commit_file(writer, "b.txt", "b\n")
      second = commit_file(writer, "c.txt", "c\n")
      send(writer, holder, second, base, pack)

      for sha <- [first, second] do
        {{name, email}, time} = author(writer, sha)
        {:ok, %{time_offset: offset}} = Egit.run(writer, :commit_lookup, [sha, [:time_offset]])

        assert {:ok, :ok} = Egit.run(holder, :cherry_pick, [sha])

        assert {:ok, {:ok, new}} =
                 Egit.run(holder, :commit, ["integrate", [author: {name, email, time, offset}]])

        assert new != sha

        assert {:ok, %{author: {"Writer", "writer@example.invalid"}, time: ^time}} =
                 Egit.run(holder, :commit_lookup, [new, [:author, :time]])

        assert {:ok, %{committer: {"Holder", "holder@example.invalid"}}} =
                 Egit.run(holder, :commit_lookup, [new, [:committer]])
      end

      assert {:ok, %{data: "c\n"}} = Egit.run(holder, :cat_file, ["HEAD:c.txt"])
      assert {:ok, %{}} == Egit.status(holder)
      refute File.exists?(Path.join([Egit.workdir(holder), ".git", "CHERRY_PICK_HEAD"]))
    end

    test "commit/3 takes both signatures, and rejects a malformed one", %{holder: holder} do
      File.write!(Path.join(Egit.workdir(holder), "d.txt"), "d\n")
      {:ok, _} = Egit.add(holder, "d.txt")

      for bad <- [[author: {"x"}], [author: {"x", "y", :now}], [author: {"x", "y", 0, 30}], [other: {"x", "y"}]] do
        assert {:error, _} = Egit.run(holder, :commit, ["d", bad])
      end

      assert {:ok, {:ok, sha}} =
               Egit.run(holder, :commit, [
                 "d",
                 [author: {~c"A", "a@x.invalid", 1_700_000_000}, committer: {"C", "c@x.invalid"}]
               ])

      assert {:ok, %{author: {"A", "a@x.invalid"}, committer: {"C", "c@x.invalid"}, time: t}} =
               Egit.run(holder, :commit_lookup, [sha, [:author, :committer, :time]])

      # time is the committer's: now, not the author's.
      assert t > 1_700_000_000
    end

    test "allow_empty commits HEAD's tree with only a message", %{holder: holder, base: base} do
      assert {:ok, {:ok, nil}} = Egit.run(holder, :commit, ["nothing", []])
      assert {:ok, {:ok, nil}} = Egit.run(holder, :commit, ["nothing", [allow_empty: false]])
      assert {:error, _} = Egit.run(holder, :commit, ["bad", [allow_empty: :yes]])

      assert {:ok, {:ok, sha}} =
               Egit.run(holder, :commit, ["token to b\n\nGitStore-Token: b\n", [allow_empty: true]])

      assert {:ok, {:ok, ^sha}} = Egit.run(holder, :rev_parse, ["HEAD"])
      assert {:ok, {:ok, ^base}} = Egit.run(holder, :rev_parse, ["HEAD~1"])
      {:ok, {:ok, tree}} = Egit.run(holder, :rev_parse, ["HEAD^{tree}"])
      assert {:ok, {:ok, ^tree}} = Egit.run(holder, :rev_parse, ["HEAD~1^{tree}"])

      assert {:ok, %{message: "token to b\n\nGitStore-Token: b\n"}} =
               Egit.run(holder, :commit_lookup, [sha, [:message]])
    end

    test "a commit takes the index another process changed", %{holder: holder} do
      dir = Egit.workdir(holder)
      # The index is loaded and cached by the repository.
      assert {:ok, {:ok, nil}} = Egit.run(holder, :commit, ["nothing", []])

      File.write!(Path.join(dir, "cli.txt"), "cli\n")
      {_out, 0} = System.cmd("git", ["add", "cli.txt"], cd: dir)
      {_out, 0} = System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "cli"], cd: dir)

      assert {:ok, {:ok, _sha}} = Egit.run(holder, :commit, ["empty", [allow_empty: true]])
      assert {:ok, %{data: "cli\n"}} = Egit.run(holder, :cat_file, ["HEAD:cli.txt"])

      File.write!(Path.join(dir, "egit.txt"), "egit\n")
      {:ok, _} = Egit.add(holder, "egit.txt")
      assert {:ok, {:ok, _sha}} = Egit.run(holder, :commit, ["egit", []])
      assert {:ok, %{data: "cli\n"}} = Egit.run(holder, :cat_file, ["HEAD:cli.txt"])
      assert {:ok, %{}} == Egit.status(holder)
    end

    test "a linked worktree checks out another branch", %{holder: holder, base: base, tmp_dir: dir} do
      {:ok, :ok} = Egit.run(holder, :branch_create, ["writer/a", []])
      path = Path.join(dir, "holder-writer")

      assert {:ok, :ok} = Egit.run(holder, :worktree_add, ["writer-a", path, "writer/a"])
      assert File.read!(Path.join(path, ".git")) =~ "gitdir: "
      assert File.read!(Path.join(path, "a.txt")) == "a\n"

      {:ok, worktree} = Egit.open(path)
      File.write!(Path.join(path, "w.txt"), "w\n")
      {:ok, _} = Egit.add(worktree, "w.txt")
      assert {:ok, {:ok, sha}} = Egit.run(worktree, :commit, ["on the writer branch"])

      assert {:ok, {:ok, ^sha}} = Egit.run(holder, :rev_parse, ["refs/heads/writer/a"])
      assert {:ok, {:ok, ^base}} = Egit.run(holder, :rev_parse, ["HEAD"])
      refute File.exists?(Path.join(Egit.workdir(holder), "w.txt"))

      # A branch checked out elsewhere, or a missing one, cannot be added.
      assert {:ok, {:error, _}} = Egit.run(holder, :worktree_add, ["again", path <> "2", "writer/a"])
      assert {:ok, {:error, _}} = Egit.run(holder, :worktree_add, ["none", path <> "3", "nope"])
    end

    test "a config key is deleted", %{holder: holder} do
      key = "gitstore.consensus.holder"
      assert {:ok, {:error, :not_found}} = Egit.run(holder, :config_delete, [key])
      assert {:ok, :ok} = Egit.run(holder, :config_set, [key, "device-a"])
      assert {:ok, {:ok, "device-a"}} = Egit.run(holder, :config_get, [key])
      assert {:ok, :ok} = Egit.run(holder, :config_delete, [key])
      assert {:ok, {:error, :not_found}} = Egit.run(holder, :config_get, [key])
      refute File.read!(Path.join([Egit.workdir(holder), ".git", "config"])) =~ "device-a"
    end

    test "a cherry-pick conflict lists its paths",
         %{writer: writer, holder: holder, base: base, pack: pack} do
      commit_file(holder, "a.txt", "holder\n")
      sha = commit_file(writer, "a.txt", "writer\n")
      send(writer, holder, sha, base, pack)

      assert {:ok, {:conflict, ["a.txt"]}} = Egit.run(holder, :cherry_pick, [sha])
    end
  end

  describe "forced push" do
    @describetag :nif

    test "a rewritten branch is pushed to a bare repository with a + refspec",
         %{tmp_dir: dir} do
      bare = Path.join(dir, "bare.git")
      {:ok, origin} = Egit.init(bare, [:bare])
      Egit.close(origin)

      {:ok, repo} = Egit.init(Path.join(dir, "work"))
      configure(repo)
      first = commit_file(repo, "a.txt", "a\n")
      commit_file(repo, "b.txt", "b\n")
      {:ok, :ok} = Egit.run(repo, :remote_add, ["origin", bare])

      :ok = Egit.push(repo, "origin", ["refs/heads/master:refs/heads/x"])
      assert_receive {:egit, ^repo, {:push, :ok}}, 10_000

      # Rewrite: drop the last commit, commit something else.
      {:ok, :ok} = Egit.run(repo, :reset, [:hard, first])
      rewritten = commit_file(repo, "c.txt", "c\n")

      :ok = Egit.push(repo, "origin", ["refs/heads/master:refs/heads/x"])
      assert_receive {:egit, ^repo, {:push, {:error, _}}}, 10_000

      :ok = Egit.push(repo, "origin", ["+refs/heads/master:refs/heads/x"])
      assert_receive {:egit, ^repo, {:push, :ok}}, 10_000

      {:ok, bare_repo} = Egit.open(bare)
      assert {:ok, {:ok, ^rewritten}} = Egit.run(bare_repo, :rev_parse, ["refs/heads/x"])
    end
  end

  describe "network operations" do
    @describetag :nif

    setup %{tmp_dir: dir} do
      {:ok, origin} = Egit.init(Path.join(dir, "origin"))
      configure(origin)
      sha = commit_file(origin, "a.txt", "a\n")
      %{origin: origin, url: "file://" <> Path.join(dir, "origin"), sha: sha}
    end

    test "clone reports through the caller's mailbox", %{tmp_dir: dir, url: url, sha: sha} do
      {:ok, repo} = Egit.clone(url, Path.join(dir, "clone"))

      assert_receive {:egit, ^repo, {:clone, :ok}}, 10_000
      assert {:ok, [^sha]} = Egit.run(repo, :rev_list, [["HEAD"], []])
    end

    test "fetch after a new upstream commit", %{tmp_dir: dir, url: url, origin: origin} do
      {:ok, repo} = Egit.clone(url, Path.join(dir, "clone"))
      assert_receive {:egit, ^repo, {:clone, :ok}}, 10_000

      new_sha = commit_file(origin, "b.txt", "b\n")
      :ok = Egit.fetch(repo)

      assert_receive {:egit, ^repo, {:fetch, :ok}}, 10_000
      assert {:ok, {:ok, ^new_sha}} = Egit.run(repo, :rev_parse, ["origin/master"])
    end

    test "a failed clone reports and stops the repository", %{tmp_dir: dir} do
      {:ok, repo} = Egit.clone("file://" <> Path.join(dir, "missing"), Path.join(dir, "clone"))
      ref = Process.monitor(repo)

      assert_receive {:egit, ^repo, {:clone, {:error, {:git, _}}}}, 10_000
      assert_receive {:DOWN, ^ref, :process, ^repo, :normal}
    end
  end

  describe "over HTTP (git http-backend)" do
    @describetag :nif

    # A bare repository with a commit on main, served over HTTP, whose
    # update hook refuses any change to main.
    setup %{tmp_dir: dir} do
      root = Path.join(dir, "srv")
      origin = Path.join(root, "origin.git")
      seed = Path.join(dir, "seed")

      git!(["init", "--quiet", "--bare", "--initial-branch=main", origin])
      git!(["-C", origin, "config", "http.receivepack", "true"])
      git!(["init", "--quiet", "--initial-branch=main", seed])
      File.write!(Path.join(seed, "a.txt"), "a\n")
      git!(["-C", seed, "add", "a.txt"])
      git!(["-C", seed, "commit", "--quiet", "-m", "a"])
      git!(["-C", seed, "push", "--quiet", origin, "main"])

      hook = Path.join([origin, "hooks", "update"])

      File.write!(hook, """
      #!/bin/sh
      if [ "$1" = refs/heads/main ]; then
        echo "main is read-only" >&2
        exit 1
      fi
      """)

      File.chmod!(hook, 0o755)

      port = Egit.Test.GitHttpServer.start(root)
      %{url: "http://127.0.0.1:#{port}/origin.git", origin: origin}
    end

    @headers ["Authorization: Bearer t0ken", "X-Marmoos-Device: test"]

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

    # The headers of every request received so far.
    defp requests(acc \\ []) do
      receive do
        {:git_http, _method, _path, headers} -> requests([headers | acc])
      after
        0 -> Enum.reverse(acc)
      end
    end

    defp clone!(dir, url, opts) do
      {:ok, repo} = Egit.clone(url, Path.join(dir, "clone"), opts)
      assert_receive {:egit, ^repo, {:clone, :ok}}, 10_000
      configure(repo)
      repo
    end

    test "clone, fetch and push send the headers", %{tmp_dir: dir, url: url} do
      opts = %{headers: @headers}
      repo = clone!(dir, url, opts)
      assert [_ | _] = clone_requests = requests()

      :ok = Egit.fetch(repo, "origin", opts)
      assert_receive {:egit, ^repo, {:fetch, :ok}}, 10_000
      assert [_ | _] = fetch_requests = requests()

      commit_file(repo, "b.txt", "b\n")
      :ok = Egit.push(repo, "origin", ["refs/heads/main:refs/heads/topic"], opts)
      assert_receive {:egit, ^repo, {:push, :ok}}, 10_000
      assert [_ | _] = push_requests = requests()

      for headers <- clone_requests ++ fetch_requests ++ push_requests do
        assert headers["authorization"] == "Bearer t0ken"
        assert headers["x-marmoos-device"] == "test"
      end
    end

    test "without headers, none is sent", %{tmp_dir: dir, url: url} do
      clone!(dir, url, %{})
      assert Enum.all?(requests(), &(not Map.has_key?(&1, "authorization")))
    end

    # The progress messages for `ref` received so far, in order. egit sends
    # them from the repository's process before its result.
    defp progress(ref, acc \\ []) do
      receive do
        {:egit_progress, ^ref, op, counts} -> progress(ref, [{op, counts} | acc])
      after
        0 -> Enum.reverse(acc)
      end
    end

    defp assert_complete(messages, op) do
      assert [_ | _] = messages
      assert Enum.all?(messages, &match?({^op, %{done: _, total: _, bytes: _}}, &1))
      assert Enum.any?(messages, fn {_, counts} -> counts.total > 0 end)
      {_, last} = List.last(messages)
      assert last.done == last.total
    end

    test "clone, fetch and push report their progress", %{tmp_dir: dir, url: url} do
      ref = make_ref()
      opts = %{progress: {self(), ref}}

      repo = clone!(dir, url, opts)
      assert_complete(progress(ref), :fetch)

      {:ok, other} = Egit.clone(url, Path.join(dir, "other"))
      assert_receive {:egit, ^other, {:clone, :ok}}, 10_000

      commit_file(repo, "b.txt", "b\n")
      :ok = Egit.push(repo, "origin", ["refs/heads/main:refs/heads/topic"], opts)
      assert_receive {:egit, ^repo, {:push, :ok}}, 10_000
      assert_complete(progress(ref), :push)

      :ok = Egit.fetch(other, "origin", opts)
      assert_receive {:egit, ^other, {:fetch, :ok}}, 10_000
      assert_complete(progress(ref), :fetch)
    end

    test "without progress, no message is sent", %{tmp_dir: dir, url: url} do
      repo = clone!(dir, url, %{})
      commit_file(repo, "b.txt", "b\n")
      :ok = Egit.push(repo, "origin", ["refs/heads/main:refs/heads/topic"])
      assert_receive {:egit, ^repo, {:push, :ok}}, 10_000

      refute_received {:egit_progress, _, _, _}
    end

    test "progress must be a local pid and a ref", %{tmp_dir: dir, url: url} do
      for progress <- [self(), {:me, make_ref()}, {self()}, [self(), make_ref()]] do
        assert_raise ArgumentError, fn ->
          :git.clone(url, Path.join(dir, "bad"), %{progress: progress})
        end
      end
    end

    test "a push the server refuses per ref: each ref, its reason, the remote lines",
         %{tmp_dir: dir, url: url, origin: origin} do
      repo = clone!(dir, url, %{})
      sha = commit_file(repo, "b.txt", "b\n")

      # With progress too: its callback does not replace the report's.
      :ok =
        Egit.push(
          repo,
          "origin",
          ["refs/heads/main:refs/heads/main", "refs/heads/main:refs/heads/topic"],
          %{progress: {self(), make_ref()}}
        )

      assert_receive {:egit, ^repo, {:push, {:error, {:rejected, refs, messages}}}}, 10_000
      assert refs == [{"refs/heads/main", "hook declined"}]
      assert "main is read-only" in messages

      # The other ref went through: the refusal is per ref.
      assert git!(["-C", origin, "rev-parse", "refs/heads/topic"]) == sha <> "\n"
    end

    test "headers must be a list of non-empty binaries", %{tmp_dir: dir, url: url} do
      for headers <- ["Authorization: Bearer t", [~c"X: y"], [""], [:x]] do
        assert_raise ArgumentError, fn ->
          :git.clone(url, Path.join(dir, "bad"), %{headers: headers})
        end
      end
    end

    test "libgit2 refuses a header it sets itself", %{tmp_dir: dir, url: url} do
      {:ok, repo} = Egit.clone(url, Path.join(dir, "clone"), %{headers: ["Host: elsewhere"]})
      assert_receive {:egit, ^repo, {:clone, {:error, {:git, message}}}}, 10_000
      assert message =~ "Host"
    end
  end

  describe "classify/1" do
    test "unreachable hosts are network errors" do
      assert {:network, _} =
               Egit.classify(
                 "Failed to clone git repo https://github.com/x.git: failed to resolve " <>
                   "address for github.com: No address associated with hostname [git.cpp:204]"
               )

      assert {:network, _} = Egit.classify("failed to connect to example.com: Connection refused")
    end

    test "refused certificates" do
      assert {:certificate, _} =
               Egit.classify(
                 "the SSL certificate is invalid: 0x01 - The certificate validity has expired"
               )
    end

    test "anything else is a git error" do
      assert {:git, "reference 'refs/heads/x' not found"} =
               Egit.classify("reference 'refs/heads/x' not found")
    end
  end
end
