# PR for saleyn/egit: commit/3, config_delete/2, index_add_gitlink/3

Fork-only (28.7, [docs/upstream.md](../upstream.md) §3, "28.7 Commits and
the index"). The text between the rules is the pull request to open on
saleyn/egit, from `marmoos-project/egit:up/commits-index` into `main`, title
first. The branch is four commits on `upstream/main` (`384977b`): one per
function, then the tests.

---

**Title:** Add commit/3 (author, committer, allow_empty), config_delete/2 and index_add_gitlink/3

Three new functions, one commit each, plus a commit of eunit tests. No
existing function changes: `commit/2` behaves as before, and is
`commit/3` with no options.

### `commit/3`

```erlang
-spec commit(repository(), binary()|string(), [commit_sign_opt()]) ->
        {ok, OID::binary()|nil} | {error, binary()|atom()}.
```

`commit/3` commits staged changes, as `commit/2` does. Its options:

- `{author, Signature}` sets the commit's author.
- `{committer, Signature}` sets the commit's committer.
- `{allow_empty, true}` commits even when nothing is staged, as
  `git commit --allow-empty` does: the commit has HEAD's tree and carries
  only its message. Without it, nothing staged is `{ok, nil}`, as with
  `commit/2`.

Either signature defaults to the repository's (`user.name`, `user.email`)
at the current time. The new exported type is

```erlang
-type signature() :: {Name, Email} | {Name, Email, Time} | {Name, Email, Time, OffsetSeconds}.
```

- `Time` is in seconds since the epoch, now when absent.
- `OffsetSeconds` is the offset from UTC, 0 when absent. It must be a whole
  number of minutes, as git stores it.

These are the values `commit_lookup/3` already returns as `time` and
`time_offset`. So to replay another writer's commit as theirs, pass its
author with its `time` and `time_offset`.

A malformed signature or option raises `badarg` on that option.

### `config_delete/2`

```erlang
-spec config_delete(cfg_source(), binary()|string()) -> ok | {error, binary()|atom()}.
```

Deletes a configuration key, from the same sources as `config_set/3`.
Deleting a key that isn't set returns `{error, not_found}`, the result
`config_get/2` gives for it.

### `index_add_gitlink/3`

```erlang
-spec index_add_gitlink(repository(), Path :: string()|binary(), CommitOID :: string()|binary()) ->
        ok | {error, term()}.
```

Stages a gitlink at `Path`, pointing at `CommitOID` (a full hex id) of
another repository, and writes the index. A gitlink is a submodule entry,
mode 160000.

- The working tree is neither read nor written, and the commit need not
  exist in this repository, so a submodule can be recorded without being
  checked out.
- Its `.gitmodules` section is the caller's to write and stage.
- An entry already at `Path` is replaced, and `remove/2` drops it.
- An empty directory should be kept at `Path`, as git does for a submodule
  that isn't checked out. Without it, `status/1` reports the path as
  deleted.

### Tests

The last commit adds four eunit tests, which need no network:

- `commit_signatures_test`:
  - author and committer read back with `commit_lookup/3`;
  - the author's time and offset, read with `git log`;
  - the committer's time is now;
  - with only an author given, the committer is the repository's;
  - `badarg` on a malformed signature, an offset that isn't a whole number
    of minutes, or an unknown option.
- `commit_allow_empty_test`:
  - `{ok, nil}` without the option, or with it `false`;
  - with it `true`, a commit with HEAD's tree and the given message;
  - `badarg` on a value that isn't a boolean.
- `config_delete_test`: `{error, not_found}` before the key is set and after
  it is deleted, and the key gone from `.git/config`.
- `index_add_gitlink_test`:
  - mode 160000 in `list_index/2` and in the committed tree, for a commit
    this repository doesn't have;
  - replaced by a second call;
  - dropped by `remove/2`;
  - invalid ids refused.

On the branch:
- `make test` passes, 121 tests: the existing 117 and these four;
- `make check` is clean;
- the new tests pass on a build without `HAVE_FORMAT` and `HAVE_SRCLOC`.

### Overlap with the other open PRs

`lg2_commit` (`git_commit.hpp`) is also changed by #16, and
`index_add_gitlink_nif` looks up its repository the way #15 replaces. Each
PR is based on `main` on its own. I'll rebase whichever merges later: onto
#16's index read and cherry-pick cleanup, and onto #15's `RepoRef` for the
new NIF.

---

Once open, its URL goes in docs/upstream.md §3, "28.7 Commits and the index".
