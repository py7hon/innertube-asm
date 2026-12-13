# innertube-asm ARM64 (AArch64)

Hand-written AArch64 assembly port of innertube-asm (x86-64 NASM original
in the parent directory). Same CLI, same output formats, same exit codes
(0/2/3/4), same FFI (`it_call` / `it_pick_audio` / `it_pick_video`, see
`../innertube.h`). NEON replaces the SSE2 scanner paths (`find_sub`,
string-skip in `scan_objects`). ~9,100 lines of GNU-as assembly; the only
C involved is libc/libcurl/WinHTTP underneath, exactly like the x86 build.

## Targets & binaries

| Target | Binary | Size | Transport |
|---|---|---|---|
| Linux aarch64 | `innertube-asm-aarch64` | ~68 KB | libcurl (glibc) |
| Linux aarch64 | `libinnertube-aarch64.so` | ~68 KB | libcurl |
| Android arm64 (Termux) | `innertube-asm-android-arm64` | ~42 KB | libcurl dlopen'ed |
| Android arm64 | `libinnertube-android-arm64.so` | ~49 KB | libcurl dlopen'ed |
| Windows ARM64 | `innertube-asm-arm64.exe` | ~44 KB | WinHTTP, KERNEL32-only |
| Windows ARM64 | `innertube-arm64.dll` | ~44 KB | WinHTTP, KERNEL32-only |

Feature parity with x86 v0.5.1 + FFI: player (251>140>139, original-track
xtags), --aac/--ios/--video/--hls/--url-only/--batch/--album/--file,
visitor cache + LOGIN_REQUIRED retry, search (8 filters), suggest, home,
moods, mood, charts, new, browse, artist, album-page, playlist, radio,
related, lyrics, credits, continuation, --raw, and authenticated
--cookie-file modes (library/history/uploads/account/like/dislike/unlike/
subscribe/unsubscribe/create/delete/add-to/edit playlist, SAPISIDHASH
with SHA1 in AArch64 asm).

## Run

Linux (Raspberry Pi OS 64-bit, Debian/Ubuntu arm64, …):
```sh
sudo apt install libcurl4
./innertube-asm-aarch64 --search "daft punk" --filter songs
```

Android / Termux:
```sh
pkg install curl        # libcurl is dlopen'ed at runtime
chmod +x innertube-asm-android-arm64
./innertube-asm-android-arm64 --search "daft punk"
```

Windows ARM64 (Snapdragon laptops, Windows on Arm):
```bat
innertube-asm-arm64.exe --search "daft punk" --filter songs
```
Imports only kernel32.dll; winhttp.dll is loaded at runtime.

## Build from source

Linux: `make linux` (aarch64-linux-gnu-gcc cross or native gcc; -lcurl).
Shared lib needs `-Wl,-Bsymbolic` (already in the Makefile).
Android: `NDK=/path/to/android-ndk ./build-android.sh`.
Windows: `build-arm64-win.bat` (clang + lld-link + llvm-dlltool from LLVM).

## Verification status (honest)

- Linux aarch64: **tested under qemu-aarch64-static** — fixture
  (itag 251/size 222 original-track, AAC 140/333, video 720p30
  init_end=500 index 501-1000), refused fixture exit 3, --selftest SHA1
  vectors, batch, FFI harness (it_pick_audio/video, it_call errors), and
  **live** search/player/home/lyrics against YouTube (with a test build
  whose curl timeout was raised to 60 s, because QEMU+proxy latency
  exceeds the shipped 8 s timeout; the shipped binary keeps 8 s parity
  with x86). Not yet run on real ARM hardware.
- Android arm64: cross-built with NDK r27c clang (bionic, API 24),
  **not run** — no device/emulator/linker64 available in the build VM.
  Same core code as the QEMU-tested Linux build; only the transport
  shim (dlopen libcurl) and libc differ.
- Windows ARM64: cross-built with clang/lld-link, PE32+ Aarch64,
  imports kernel32.dll only, DLL exports it_call/it_pick_audio/
  it_pick_video. **Not run** on Windows on Arm yet — first run is a
  test build, same as the x86 Windows port was.

## Layout

`data.s` strings/globals · `str.s` NEON find_sub + JSON extractors ·
`formats.s` scan/pick · `hls.s` · `sha1.s` · `api.s` player/visitor ·
`ytm.s` WEB_REMIX layer · `ffi.s` it_call + output sink · `main.s` CLI ·
`http_curl.s` libcurl transport · `http_curl_dlopen.s` Android shim ·
`stdio_init.s` ELF stdio globals · `win32_runtime.s` KERNEL32-only
libc surface + entry · `http_winhttp.s` WinHTTP transport ·
`ABI.md` internal ABI notes.
