# Issue for saleyn/egit: Mob support

Fork-only (28.4, [docs/upstream.md](../upstream.md) §5, "28.13 Upstream PR,
or egit_mob"). The text between the rules is the issue to open on
saleyn/egit, title first. It refers to saleyn/egit#12 (the Mix build and
the Elixir API). The fallback deadline (four weeks, global plan §6) counts
from the date it is opened.

---

**Title:** Offer: building egit as a Mob plugin for Android and iOS, or a companion package

Following #12: I build egit as a plugin for [Mob](https://hexdocs.pm/mob),
which runs Elixir apps natively on Android and iOS. A Mob app then gets git
with no system libgit2. I'd like to know whether you would take this in the
tree, or would rather it lived in a companion package. Both are described
below, with what each costs you.

### What it gives

mob_dev, Mob's build tool, cross-compiles `c_src/git.cpp` together with
libgit2 1.9.7 and mbedTLS 3.6.7 into one static archive per target, and
links it into the app as the static NIF `git`. `src/git.erl` is unchanged
and loads it as usual.

- **Android:** built for each ABI the app targets (arm64, arm32,
  x86_64). HTTPS goes through mbedTLS, with the system CA store compiled in
  as libgit2's default (`/system/etc/security/cacerts`). The updatable
  store of Android 14+ is set at startup through `set_ssl_cert_locations/2`,
  a new function in a pull request I'll send separately. Checked on arm64,
  on a Pixel 7 (Android 17):
  - a clone over HTTPS works, with either store;
  - self-signed and expired certificates are refused.

  `libgit.a` is 4.8 MB for arm64.
- **iOS:** device and simulator, with HTTPS through SecureTransport and the
  system trust store. The configuration is written (`git2_features.h`, the
  `Security` and `CoreFoundation` frameworks), but it hasn't been built yet.
  The first iOS build is coming, and I'd report on it here.

### The files

All of them are additions. No existing file changes.

| File | What it is |
|---|---|
| `priv/mob_plugin.exs` | The plugin manifest: sources, include paths, flags, frameworks |
| `priv/mob_plugin.pub`, `priv/mob_plugin.sig` | The plugin's public key and signature (see the costs) |
| `vendor/libgit2`, `vendor/mbedtls` | Submodules at the `v1.9.7` and `mbedtls-3.6.7` tags, over HTTPS |
| `c_src/git2_features.h` | libgit2's feature defines, which its CMake would generate, for every target ABI |
| `c_src/egit_mbedtls_config.h` | mbedTLS's default configuration, plus threading |
| `c_src/experimental.h` | libgit2's other generated header (SHA-256 support off) |
| `c_src/libgit2_sources.exs` | The libgit2 C sources to compile |
| `lib/mix/tasks/egit.gen_sources.ex` | `mix egit.gen_sources`: regenerates the source list from libgit2's CMake, and checks `git2_features.h` against it |
| `lib/egit_mob/` | The Mob implementation of the `Egit.Network` hook proposed in #12, and the Android CA store set at startup |

The two generated headers sit in `c_src/` rather than in their own
directory, because the plugin signature covers the directory of every
compiled source, not the include paths.

### Why nothing changes for current users

- rebar3 and Hex never read these files.
- `vendor/` is not in the Hex package's `files`.
- A git dependency fetches submodules only when asked (`submodules: true`
  in Mix), so `{:egit, github: …}` users don't download libgit2 or mbedTLS.
- The host Makefile compiles only `c_src/*.cpp`, and nothing it compiles
  includes the new headers.
- The Mix build of #12 is unchanged by it: a Mob app sets
  `host_nif: :test`, so it builds the host NIF only for its own tests, and
  ships the cross-compiled one.

### What it would cost you

- **The signature.** A Mob app refuses a plugin whose files don't match its
  signature, and the signature covers `c_src/` and `vendor/`. So:
  - every change to `c_src/` needs `mix mob.plugin.sign`, with a key you
    hold, and each app trusts that key;
  - or the plugin ships unsigned, and each app lists `:egit` in
    `:acknowledge_unsafe_plugins`. Nothing is required of you then, but
    every app has to opt in by hand.
- **Two submodules to bump**, with `git2_features.h` merged by hand on each
  libgit2 bump. `mix egit.gen_sources --check` lists the defines that
  changed, but the merge itself is manual. A wrong define compiles and
  fails at runtime, for instance with the wrong hash backend or no HTTPS.
- **No CI for device builds.** They need the Android NDK or Xcode, and a
  device or emulator to be meaningful. I'd keep checking them.
- **Hex.** Hex can't carry submodules, so Mob support would come only
  through a git dependency, unless the package shipped the vendored sources.
  That would make it much larger, and libgit2's (GPLv2 with linking
  exception) and mbedTLS's (Apache-2.0) notices would then have to be
  carried.

### The alternative: a companion package

The same files can live in a separate package, say `egit_mob`, that depends
on `egit`:

- its manifest compiles egit's own `c_src/git.cpp` through mob_dev's
  `{:dep, :egit, "c_src/git.cpp"}` sources, with its own `vendor/` and
  headers;
- its signature covers only its own files, so a `c_src/` change here needs
  no re-signing.

What it needs from this repository is small:

- stable file names in `c_src/` (`git.cpp` and the `.hpp` files beside it);
- the `host_nif` setting of #12. Otherwise a Mob app building egit with
  rebar3 compiles a host NIF into `priv/` and packages it;
- optionally, a line in the README pointing Mob users to it.

### The question

In the tree, or as a companion package? Either way, I'll do the work and
keep the device builds checked.

---

Opened as [saleyn/egit#13](https://github.com/saleyn/egit/issues/13) on 2026-12-13.
