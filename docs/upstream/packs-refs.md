# PR for saleyn/egit: packs, refs and worktrees

Fork-only (28.8, [docs/upstream.md](../upstream.md) §3, "28.8 Packs, refs
and worktrees"). The text between the rules is the pull request to open on
saleyn/egit, from `marmoos-project/egit:up/packs-refs` into `main`, title
first. The branch is four commits on `upstream/main` (`384977b`): three for
the functions, then the tests.

---

**Title:** Add pack_build/4, pack_index/2, ref_set/4, ref_delete/2 and worktree_add/4

Five new functions, in three commits, plus a commit of eunit tests. No
existing function changes.

Together, the pack and ref functions move history between repositories
without a git server: one repository writes a pack of what the other lacks,
the pack travels by any means (a custom transport, a message queue, a file),
and the other indexes it and points a ref at it. That is what `git fetch`
does over its own protocol, split into steps the caller controls.

### `pack_build/4`

```erlang
-spec pack_build(repository(), Wants :: [binary()|string()], Haves :: [binary()|string()],
                 Path :: binary()|string()) ->
        {ok, #{objects := non_neg_integer()}} | {error, binary()}.
```

Writes a pack of the objects reachable from the `Wants` commits and not
from the `Haves` ones to the file at `Path`, as `git pack-objects --revs`
does. It uses `git_packbuilder_insert_walk` on a revwalk.

- Every want must be in the repository.
- A have it doesn't hold is skipped, since a receiver may hold commits this
  repository never saw.
- The pack is self-contained (not thin).

### `pack_index/2`

```erlang
-spec pack_index(repository(), Path :: binary()|string()) ->
        {ok, #{objects := non_neg_integer(), received := non_neg_integer()}} | {error, binary()}.
```

Indexes the pack at `Path` into the repository with `git_indexer`: the
pack and its `.idx` are written to `objects/pack`, after which its objects
resolve.

- The file at `Path` is left as it is.
- No ref changes.
- A truncated or corrupt pack is `{error, Reason}`, and leaves nothing in
  `objects/pack`.

### `ref_set/4` and `ref_delete/2`

```erlang
-spec ref_set(repository(), Ref :: binary()|string(), OID :: binary()|string(), Force :: boolean()) ->
        ok | {error, binary()}.
-spec ref_delete(repository(), Ref :: binary()|string()) -> ok | {error, binary()}.
```

Point a reference (a full name, such as `refs/remotes/peer/main`) at an
object, or delete it, as `git update-ref` and `git update-ref -d` do.

- HEAD, the index and the working tree are not touched, even when `Ref` is
  the current branch. That is what sets the ref to an indexed pack's
  commit, or a remote-tracking ref, without a checkout.
- Without `Force`, an existing ref is an error.
- The object must be in the repository.

### `worktree_add/4`

```erlang
-spec worktree_add(repository(), Name :: binary()|string(), Path :: binary()|string(),
                   Branch :: binary()|string()) -> ok | {error, binary()}.
```

Adds a linked worktree at `Path`, named `Name` (its directory under
`.git/worktrees/`), with the existing local branch `Branch` checked out, as
`git worktree add <Path> <Branch>` does.

- The worktree is then opened with `open/1` as a repository of its own, and
  its commits go to `Branch`.
- `Path` must not exist, or be an empty directory.
- `Branch` must not be checked out elsewhere.

Removing or pruning worktrees is not part of this PR.

### libgit2 versions

All the calls used have been in libgit2 since 0.28:
- `git_packbuilder_insert_walk` and `git_packbuilder_write_buf`;
- `git_indexer_new` with `git_indexer_options`;
- `git_reference_create`;
- `git_worktree_add` with `git_worktree_add_options.ref`.

So they build against Debian's `libgit2-dev` in every CI image (1.5.1 in
`erlang:27`), and need no version guard. I ran the CI job's steps in the
`erlang:27` image (g++ 12, so the fmt fallback; libgit2 1.5.1). It builds,
`make check` is clean, and every test passes except the two that reach
github.com, which failed there on the network (an SSL error before any
data).

### Tests

The last commit adds five eunit tests. They need no network: two clones of
a local origin, the writer's commits reaching the holder only as packs.

- `pack_transfer_test`:
  - a pack of two commits (6 objects) built by the writer and indexed by the
    holder;
  - its two files in `objects/pack`, the commits and a blob read back;
  - `rev_list` from a ref set to the new head.
- `pack_build_unknown_have_test`: a have only the holder has is skipped.
- `pack_index_broken_test`: a truncated, a corrupt and a missing pack are
  errors, and leave `objects/pack` unchanged.
- `ref_set_delete_test`:
  - a ref set without changing HEAD or the status;
  - refused without force when it exists, moved with force;
  - deleted, and refused when missing;
  - the current branch moved with force: HEAD follows, the working tree
    doesn't;
  - a missing object or malformed id refused.
- `worktree_add_test`:
  - the branch checked out at the new path;
  - a commit there moves the branch and not HEAD;
  - refused for a branch checked out elsewhere, or a missing one.

On the branch:
- `make test` passes, 122 tests: the existing 117 and these five (OTP 29,
  libgit2 1.9.1);
- `make check` is clean;
- the new tests pass on a build without `HAVE_FORMAT` and `HAVE_SRCLOC`.

### Overlap with the other open PRs

The new NIFs look up their repository the way #15 replaces, and add entries
to the NIF table and `git_atoms.hpp` that the other PRs also touch. Each PR
is based on `main` on its own. I'll rebase whichever merges later.

---

Once open, its URL goes in docs/upstream.md §3, "28.8 Packs, refs and
worktrees".
