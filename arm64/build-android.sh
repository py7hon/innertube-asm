#!/bin/sh
# Android arm64 (Termux) build with Android NDK clang.
# Usage: NDK=/path/to/android-ndk ./build-android.sh
# On device: pkg install curl   (libcurl is dlopen'ed at runtime)
set -e
CLANG="${NDK:?set NDK}/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android24-clang"
CORE="data.s str.s formats.s hls.s sha1.s api.s ytm.s ffi.s"
$CLANG -O2 -s $CORE stdio_init.s main.s http_curl.s http_curl_dlopen.s -o innertube-asm-android-arm64 -ldl
$CLANG -O2 -s -shared -fPIC -Wl,-Bsymbolic $CORE stdio_init.s http_curl.s http_curl_dlopen.s -o libinnertube-android-arm64.so -ldl
