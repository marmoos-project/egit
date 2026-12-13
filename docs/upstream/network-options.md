# PR for saleyn/egit: network options

Fork-only (28.9, [docs/upstream.md](../upstream.md) §3, "28.9 Network
options"). The text between the rules is the pull request to open on
saleyn/egit, from `marmoos-project/egit:up/network-options` into `main`,
title first. The branch is six commits on `upstream/main` (`384977b`): three
for the features, then the tests, the README, and a doc correction.

---

**Title:** Add the headers and progress options, and set_ssl_cert_locations/2

Two new options for `clone/3`, `fetch/3`, `pull/3` and `push/4`, and one
new function. Calls without the new options behave as before.

### The `headers` option

```erlang
Opts = #{headers => [<<"Authorization: Bearer ", Token/binary>>]},
Repo = git:clone(Url, Path, Opts),
ok   = git:fetch(Repo, <<"origin">>, Opts).
```

Extra HTTP headers, each a binary `<<"Name: value">>`, sent on every request
of the operation. They are passed to libgit2 as `custom_headers` in the
fetch or push options. This is for a server that authenticates with a token
in a header rather than with credentials.

- libgit2 checks the headers when it connects. It refuses a malformed one,
  and one it sets itself (`Host`, `User-Agent`, `Content-Type`...), and the
  operation fails with its message.
- Anything but a list of non-empty binaries is `badarg`.
- With `credentials` too, libgit2 only asks for them if the server answers
  401.

### The `progress` option

```erlang
Ref  = make_ref(),
Repo = git:clone(Url, Path, #{progress => {self(), Ref}}).
%% in the mailbox: {egit_progress, Ref, fetch, #{done => N, total => N, bytes => B}}
```

While the transfer runs, `Pid` receives
`{egit_progress, Ref, fetch | push, #{done, total, bytes}}`. `Ref` is any
term the caller picks to tell its operations apart.

- Clone, fetch and pull report `fetch`: the objects received out of
  `total` (libgit2's `transfer_progress` callback).
- Push reports `push`: the objects sent (`push_transfer_progress`).
- libgit2 calls these callbacks many times a second on a fast transfer, so
  an update is sent at most every 100 ms. The first one and the one where
  `done == total` are always sent, and the last one is sent before the call
  returns.
- Messages are built in their own environment (`enif_alloc_env`) and sent
  with `enif_send` from the NIF's thread. The callbacks never block and
  always return 0, so a slow or dead receiver can't abort the transfer.
- Without the option, no callback is installed and nothing is sent.
- `Pid` must be a local pid, and the value a 2-tuple; otherwise `badarg`.
- Local work around the transfer (the checkout after a clone, resolving
  deltas) is not reported.

### `set_ssl_cert_locations/2`

```erlang
ok = git:set_ssl_cert_locations("/etc/ssl/certs/ca-certificates.crt", nil).
```

A wrapper of `git_libgit2_opts(GIT_OPT_SET_SSL_CERT_LOCATIONS, File, Path)`:
the CA certificates used to verify HTTPS remotes, as a bundle file, a
directory of certificates, or both, with `nil` for the one not given. The
setting is process-wide. It is useful where the system store is not where
libgit2 looks, or to trust a private CA.

- Both `nil` is `badarg`.
- A file that can't be loaded raises the libgit2 error.
- Its effect depends on libgit2's TLS backend, and the doc says so:
  - **OpenSSL:** the certificates are added to the default store.
  - **mbedTLS:** they replace it, and a failed call leaves no CA
    certificates.

### Tests

The tests need an HTTP git server and don't reach any outside host.
libgit2's local transport sends no fetch progress on clone and no HTTP
headers at all, so a local path wouldn't test either option.

`test/git_http_server.erl` is that server. It runs `git http-backend` as a
CGI behind a small `gen_tcp` listener on 127.0.0.1, serving bare
repositories from a directory. It sends each request's headers to the test
process. rebar3 compiles `test/` for eunit only; it is not in the Hex
package's files. `git http-backend` is in the CI images, at
`/usr/lib/git-core/git-http-backend` in `erlang:27`.

The tests are in `src/git.erl`'s eunit section:

- `http_headers_test_`:
  - clone, fetch and push send the given headers on every request;
  - the push reaches the server;
  - a clone without the option sends no `Authorization`.
- `http_header_refused_test_`: a `Host` header fails the clone with
  libgit2's message.
- `http_progress_test_`:
  - clone, push and fetch each report their kind of progress;
  - the last message has `done == total`, and all of them are in the
    mailbox when the call returns;
  - a clone without the option sends nothing.
- `network_options_badarg_test_`:
  - `progress` that is a bare pid, a tuple without a pid, a 1-tuple, a
    list, or a tuple with another node's pid;
  - `headers` that is a binary, holds a string, an empty binary or an atom.
- `set_ssl_cert_locations_test`:
  - `badarg` on two `nil`s;
  - an error on a missing file;
  - `ok` on the system store (directory, then bundle), so that HTTPS
    later in the same VM still verifies.

Checks run on the branch:

- The new tests pass with OTP 29 and libgit2 1.9.1.
- They also pass in the `erlang:27` image, running the CI job's steps there
  (g++ 12, so the fmt fallback; libgit2 1.5.1).
- `make check` is clean on both, and the build without `HAVE_FORMAT` and
  `HAVE_SRCLOC` compiles.
- I couldn't run the full `make test` to the end here: github.com reset
  the TLS connections from this machine, so `clone_test_` failed and the
  tests that depend on its clone were cancelled. CI's run on this PR is the
  full one.

### Overlap with the other open PRs

The NIFs changed here look up their repository the way #15 replaces, and
add entries to the NIF table and `git_atoms.hpp` that the other PRs also
touch. Each PR is based on `main` on its own, and I'll rebase whichever
merges later. If the change proposed in #11 (reporting refs the server
refuses) is accepted, it builds on this branch's push callbacks.

---

Not yet opened. Once it is, its URL goes in docs/upstream.md §3, "28.9
Network options".
