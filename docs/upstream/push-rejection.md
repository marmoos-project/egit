# PR for saleyn/egit: refused pushes

Fork-only (28.10, [docs/upstream.md](../upstream.md) §3, "28.10 A refused
push"). The text between the rules is the pull request to open on
saleyn/egit, from `marmoos-project/egit:up/push-rejection` into `main`, title
first. The branch is two commits on `upstream/main` (`1cf619a`): the change,
then its tests. It takes the default form of
[saleyn/egit#11](https://github.com/saleyn/egit/issues/11); the issue's own
text is [push-refusal.md](push-refusal.md).

---

**Title:** push: return an error when the server refuses a ref

This is the change proposed in #11, in its default form. `push/1..4` returned
`ok` when the server refused a ref (a hook that declines, a protected branch),
because `git_remote_push` succeeds in that case. They now return:

```erlang
{error, {rejected, [{<<"refs/heads/main">>, <<"pre-receive hook declined">>}],
                   [<<"pushes to this repository are frozen">>]}}
```

- The first list holds the refused refs, each with the server's reason.
- The second holds the lines the server sent, which `git push` shows as
  `remote:`. As in a terminal, text redrawn over with `\r` is left out, and
  so are empty lines.
- If the server refuses only some refs, the result is still this error. The
  refs it accepted are updated.

### What changes for callers

**A refused push was `ok` and is now an error.** A caller that matches only
`{error, Bin} when is_binary(Bin)` needs a new clause. Nothing else changes:

- An accepted push returns `ok`, whatever the server's hooks print.
- A push that libgit2 itself fails (network, credentials, a non-fast-forward
  without force) returns `{error, Binary}`.

If you'd rather not change the default, I can put this behind an option of
`push/4`, for instance `report_rejections => true`.

### How

`push_nif` installs two more libgit2 callbacks, `push_update_reference` and
`sideband_progress`. They share one payload with the `progress` option's
callback, so `PushReport` (`git_network.hpp`) replaces
`TransferProgress::install_push`. The `push_rejection()` type is exported, and
the README and CREDENTIALS.md describe the result.

### Tests

They use the local HTTP server from #19, because libgit2's local transport
runs no server hooks. All three fail without the change.

- `http_push_rejected_test_`: a `pre-receive` hook refuses the push and the
  branch doesn't move; then a hook that prints a line and accepts gives `ok`.
- `http_push_partly_rejected_test_`: an `update` hook refuses one ref of two.
  The other is updated, and `progress` is still reported.
- `http_push_non_fast_forward_test_`: without force, a binary error from
  libgit2. With force, `rejected` while the server has
  `receive.denyNonFastForwards`, and `ok` once it doesn't.

`make check` and `make test` pass with OTP 29, and with OTP 27 in the
`erlang:27` image (g++ 12, libgit2 1.5.1).

---

Opened as [saleyn/egit#20](https://github.com/saleyn/egit/pull/20), merged on
2026-12-16.
