# Issue for saleyn/egit: a refused push returns `ok`

Fork-only (28.2, [docs/upstream.md](../upstream.md) §3, "28.10 A refused
push"). The text between the rules is the issue to open on saleyn/egit,
title first. The reproduction was run against `upstream/main` (`384977b`,
`rebar3 compile`, system libgit2 1.9.1), and the proposed result against
`up/push-rejection`.

---

**Title:** `git:push/1..4` return `ok` when the server refuses the push

`git:push/1..4` return `ok` when the server refuses a ref: a `pre-receive`
hook that declines, a non-fast-forward the server denies, a protected
branch. `git_remote_push` returns 0 in those cases, because libgit2 reports
each refused ref through the `push_update_reference` callback instead,
and egit doesn't install it. A caller can't tell a refused push from a
successful one.

### Reproduction

From an egit checkout, after `rebar3 compile`. `git daemon` serves the
repository through `git-receive-pack`, so the hook runs. libgit2's local
transport (a path or `file://` URL) runs no server hooks, so it can't show
the problem.

```sh
#!/bin/sh
set -e
EGIT=$PWD
T=$(mktemp -d) && cd "$T"

# A bare repository with one commit, and a pre-receive hook that refuses everything.
git init -q -b main seed
git -C seed -c user.name=a -c user.email=a@b commit -q --allow-empty -m first
git clone -q --bare seed srv/remote.git
printf '#!/bin/sh\necho "pushes to this repository are frozen"\nexit 1\n' \
  > srv/remote.git/hooks/pre-receive
chmod +x srv/remote.git/hooks/pre-receive

git daemon --reuseaddr --listen=127.0.0.1 --port=19418 --base-path=srv \
  --export-all --enable=receive-pack --detach --pid-file=daemon.pid srv
sleep 1

erl -noshell -pa "$EGIT/_build/default/lib/egit/ebin" -eval '
  R = git:clone("git://127.0.0.1:19418/remote.git", "work"),
  ok = file:write_file("work/a.txt", <<"a\n">>),
  git:add(R, "a.txt"),
  {ok, Sha} = git:commit(R, "second"),
  io:format("committed ~s~npush: ~p~n",
            [Sha, git:push(R, "origin", ["refs/heads/main:refs/heads/main"])]),
  halt().'
git ls-remote git://127.0.0.1:19418/remote.git refs/heads/main
kill "$(cat daemon.pid)"
```

Output:

```
committed f0bceb55a194c14925f7a21f613a9e29b54714b0
push: ok
1e1c56106daf1295863e45407062d224aad4a37f	refs/heads/main
```

The push returns `ok`, but the server's `main` is still the first commit.
`git push` against the same server reports
`! [remote rejected] main -> main (pre-receive hook declined)`, along with
the hook's `remote: pushes to this repository are frozen`.

### Why it matters

A caller that trusts `ok` believes its commits are on the server, and may
then act on that: drop a local branch, mark the work as synced, tell its
user it is saved. The commits that matter most are often the ones a hook
refuses (a policy check, a protected branch), and the hook's message is the
only explanation the user gets.

### Proposal

Install `push_update_reference` (and `sideband_progress`, for the server's
messages) in `push_nif`, and return an error when any ref was refused:

```erlang
-type push_rejection() :: {rejected, [{Ref :: binary(), Reason :: binary()}],
                                     Messages :: [binary()]}.

-spec push(repository(), binary()|string(), [binary()|string()], map()) ->
        ok | {error, binary() | push_rejection()}.
```

- `Refs` holds the refused refs, each with the server's reason (`<<"pre-receive hook declined">>`,
  `<<"non-fast-forward">>`…).
- `Messages` holds the lines the server sent on the side band, which `git push`
  shows as `remote:`.
- The refs the server accepted are updated as before. The result is an
  error as soon as one ref is refused, because the push as asked did not
  happen.
- A push libgit2 itself fails stays `{error, Binary}`, as today.

With that change, the reproduction above prints

```erlang
push: {error,{rejected,[{<<"refs/heads/main">>,
                         <<"pre-receive hook declined">>}],
                       [<<"pushes to this repository are frozen">>]}}
```

This changes what an existing caller gets for a refused push: `ok` becomes
an error. That is the point of the change, but a caller that matches only
`{error, Bin} when is_binary(Bin)` would need a new clause. Hence this issue
before a pull request.

### Alternative: opt-in

If changing the default is unwelcome, the same result can sit behind an
option in `push/4`'s map, for instance `report_rejections => true`. `ok`
would stay the default for a refused push, and only callers that ask would
get `{error, {rejected, Refs, Messages}}`.

I have the change written and will add eunit tests for it, with a
`git daemon` fixture like the reproduction. I can send the pull request in
whichever form you prefer.

---

Opened as [saleyn/egit#11](https://github.com/saleyn/egit/issues/11).
