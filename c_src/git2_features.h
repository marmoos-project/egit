/*
 * libgit2 build configuration for the Mob plugin build (priv/mob_plugin.exs),
 * standing in for the header libgit2's CMake generates. Taken from a CMake
 * configure of libgit2 v1.9.7 for Android arm64, API 28, with:
 *
 *   -DUSE_THREADS=ON -DUSE_SSH=OFF -DUSE_HTTPS=mbedTLS -DUSE_NTLMCLIENT=OFF
 *   -DUSE_GSSAPI=OFF -DUSE_AUTH_NEGOTIATE=OFF -DUSE_AUTH_NTLM=OFF
 *   -DREGEX_BACKEND=regcomp -DUSE_SHA1=CollisionDetection -DUSE_SHA256=Builtin
 *   -DUSE_BUNDLED_ZLIB=OFF -DUSE_HTTP_PARSER=builtin
 *
 * Only change: GIT_ARCH_64 / GIT_ARCH_32 follow the pointer size, so one header
 * serves every Android ABI. `mix egit.gen_sources` reports the defines that
 * drift from libgit2's CMake output after a libgit2 bump.
 *
 * iOS (device and simulator, PLAN.md Phase 2) differs where libgit2's CMake
 * would on Darwin: HTTPS through SecureTransport (-DUSE_HTTPS=SecureTransport,
 * the system TLS and trust store; links Security and CoreFoundation), stat's
 * st_mtimespec instead of st_mtim, and getloadavg(3) rather than
 * getentropy(3), which Darwin declares in <sys/random.h>, not <unistd.h>
 * where CMake looks for it. The rest is the same.
 */
#ifndef INCLUDE_features_h__
#define INCLUDE_features_h__

#if !defined(__ANDROID__) && !defined(__APPLE__)
#error "egit's Mob build supports Android and iOS only"
#endif

#define GIT_THREADS 1

#if __SIZEOF_POINTER__ == 8
#define GIT_ARCH_64 1
#else
#define GIT_ARCH_32 1
#endif

#define GIT_USE_NSEC 1
#if defined(__APPLE__)
#define GIT_USE_STAT_MTIMESPEC 1
#else
#define GIT_USE_STAT_MTIM 1
#endif
#define GIT_USE_FUTIMENS 1

#define GIT_REGEX_REGCOMP

/* HTTPS through mbedTLS (vendor/mbedtls) on Android, SecureTransport on iOS;
 * no SSH, no NTLM / GSSAPI. */
#define GIT_HTTPS 1
#if defined(__APPLE__)
#define GIT_SECURE_TRANSPORT 1
#else
#define GIT_MBEDTLS 1
#endif

#define GIT_HTTPPARSER_BUILTIN 1

#define GIT_SHA1_COLLISIONDETECT 1
#define GIT_SHA256_BUILTIN 1

#define GIT_COMPRESSION_ZLIB 1

#if defined(__APPLE__)
#define GIT_RAND_GETLOADAVG 1
#else
/* getentropy(3) is in bionic from API 28, Mob's minimum. */
#define GIT_RAND_GETENTROPY 1
#endif

#define GIT_IO_POLL 1
#define GIT_IO_SELECT 1

#endif
