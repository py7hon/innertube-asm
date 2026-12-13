# innertube-asm

Hand-written **NASM x86-64** InnerTube client and parser for Linux (System V AMD64 ABI) and Windows (x64).

All CLI parsing, JSON request construction, SSE2 response scanning, format selection, HLS playlist parsing, SHA-1 (`SAPISIDHASH`), and `WEB_REMIX` endpoint handling are implemented directly in assembly. TLS/HTTP transport uses `libcurl` on Linux and `WinHTTP` on Windows.

## Project Structure

```text
innertube.asm           Entry point, CLI, constants/BSS, module includes
gen-win.py              Windows source generator (MinGW / --msvc / --nocrt)
Makefile                Linux build, test, and benchmark targets
build-win.bat           Windows build script (auto-detects MinGW or MSVC + NASM)
build-msvc.bat          MSVC Native Tools Command Prompt build script
src/
  str.inc               SSE2 substring scanner (find_sub), JSON field extractors, body builder
  formats.inc           SSE2 adaptiveFormats scanner, base64url xtags decoder, stream selection
  hls.inc               HLS master/media playlist parser (#EXT-X-MEDIA, #EXTINF)
  api.inc               /player and /next requests, playability checks, visitorData cache
  ytm.inc               WEB_REMIX API endpoints, SAPISIDHASH auth, generic renderer scanner
  sha1.inc              SHA-1 implementation for SAPISIDHASH
  http_curl.inc         Linux HTTP/TLS transport (libcurl)
  http_winhttp.inc      Windows HTTP/TLS transport (WinHTTP, session reuse)
  win32_nocrt.inc       CRT-free KERNEL32-only runtime and DLL exports (--nocrt)
tests/
  test.py               Offline test suite (CLI and DLL)
  bench.py              Benchmark suite (CLI, --batch, in-process DLL, and live)
  fixture.json          Offline player response fixture
  refused.json          Offline LOGIN_REQUIRED response fixture
```

## Build

### Linux
Requires `nasm`, `gcc`, and `libcurl`:
```bash
make
make test
```

### Windows
Requires `nasm` and either MinGW-w64 (`gcc`) or MSVC (`link.exe` + Windows SDK):
```bat
build-win.bat
python tests\test.py
```

The `--nocrt` generator mode produces a self-contained `innertube-asm.exe` and `innertube.dll` importing only `KERNEL32.dll` (with `winhttp.dll` loaded lazily on network requests).

## Usage

### Player & Streams
```bash
innertube-asm <videoId>                    # best audio (Opus 251 -> 140 -> 139)
innertube-asm <videoId> --aac              # AAC only (140 -> 139)
innertube-asm <videoId> --ios              # IOS_PRODUCER client
innertube-asm <videoId> --video 720        # H.264 MP4 up to 720p + init/index byte ranges
innertube-asm <videoId> --hls              # HLS AAC itag 234 segments: start_ms<TAB>url
innertube-asm <videoId> --url-only         # stream URL only
innertube-asm <videoId> --visitor <data>   # explicit visitorData
innertube-asm <videoId> --no-cache         # disable .innertube-visitor / .innertube-version cache
innertube-asm --batch [--url-only]         # read video IDs from stdin in a single process
innertube-asm --album <playlistId>         # /next ANDROID_VR raw JSON
innertube-asm <videoId> --file resp.json   # parse response from file (offline)
```

### YouTube Music (`WEB_REMIX`)
Supports `--raw` (raw JSON output) and `--cookie-file <file>`. Parsed output emits `id<TAB>title<TAB>subtitle` per line, `# <shelf>` headers, and `# continuation=<token>` when paginated.

```bash
innertube-asm --search "daft punk" [--filter songs|videos|albums|artists|playlists|community|podcasts|episodes]
innertube-asm --suggest "daft pu"
innertube-asm --home [--params <chipParams>]
innertube-asm --moods
innertube-asm --mood <params>
innertube-asm --charts
innertube-asm --new
innertube-asm --browse <browseId> [params]
innertube-asm --artist <channelId>
innertube-asm --album-page <browseId>
innertube-asm --playlist <playlistId>
innertube-asm --radio <videoId>
innertube-asm --related <videoId>
innertube-asm --lyrics <videoId>
innertube-asm --credits <videoId>
innertube-asm --continuation <endpoint> <token>
```

### Authenticated Mode (`--cookie-file`)
The cookie file should contain the `Cookie:` header value from an active `music.youtube.com` session (single line). Keep it private and never commit it.

```bash
innertube-asm --cookie-file cookie.txt --library playlists|albums|artists|podcasts|songs
innertube-asm --cookie-file cookie.txt --history
innertube-asm --cookie-file cookie.txt --uploads
innertube-asm --cookie-file cookie.txt --account
innertube-asm --cookie-file cookie.txt --like <videoId>          # also --dislike / --unlike
innertube-asm --cookie-file cookie.txt --subscribe <channelId>    # also --unsubscribe
innertube-asm --cookie-file cookie.txt --create-playlist "Title" [videoId]
innertube-asm --cookie-file cookie.txt --delete-playlist <playlistId>
innertube-asm --cookie-file cookie.txt --add-to <playlistId> <videoId>
innertube-asm --cookie-file cookie.txt --edit-playlist <playlistId> "New Title"
```

### Exit Codes
- `0` — success
- `2` — invalid arguments or ID
- `3` — refused by YouTube or no matching stream
- `4` — HTTP/transport error

### DLL Exports (`innertube.dll`, Win64 C ABI)
```c
// mode: 0 = Opus, 1 = AAC. Returns selected itag (>0), -1 if missing, -3 if refused.
int it_pick_audio(const char* json, uint64_t len, int mode, char* url_out, uint64_t cap);

// Returns 0 on success, -1 if missing, -3 if refused.
int it_pick_video(const char* json, uint64_t len, uint64_t max_h, char* url_out, uint64_t cap);
```

#### FFI Examples

**C**
```c
#include <windows.h>
#include <stdint.h>

typedef int (*pick_audio_fn)(const char*, uint64_t, int, char*, uint64_t);

HMODULE dll = LoadLibraryA("innertube.dll");
pick_audio_fn it_pick_audio = (pick_audio_fn)GetProcAddress(dll, "it_pick_audio");
char url[8192];
int itag = it_pick_audio(json, len, 0, url, sizeof(url));
```

**Python (`ctypes`)**
```python
import ctypes

lib = ctypes.CDLL("./innertube.dll")
lib.it_pick_audio.argtypes = [ctypes.c_char_p, ctypes.c_uint64, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint64]
lib.it_pick_audio.restype = ctypes.c_int

out = ctypes.create_string_buffer(8192)
itag = lib.it_pick_audio(json_bytes, len(json_bytes), 0, out, 8192)
if itag > 0:
    print(itag, out.value.decode())
```

**Rust (`libloading`)**
```rust
let lib = unsafe { libloading::Library::new("innertube.dll")? };
let pick_audio: libloading::Symbol<
    unsafe extern "C" fn(*const u8, u64, i32, *mut u8, u64) -> i32,
> = unsafe { lib.get(b"it_pick_audio")? };

let mut out = vec![0u8; 8192];
let itag = unsafe { pick_audio(json.as_ptr(), json.len() as u64, 0, out.as_mut_ptr(), 8192) };
```

**Go (`syscall`)**
```go
dll := syscall.NewLazyDLL("innertube.dll")
proc := dll.NewProc("it_pick_audio")
out := make([]byte, 8192)
r1, _, _ := proc.Call(
    uintptr(unsafe.Pointer(&jsonBytes[0])),
    uintptr(len(jsonBytes)),
    0,
    uintptr(unsafe.Pointer(&out[0])),
    8192,
)
itag := int32(r1)
```

## License

GPL-3.0. See `LICENSE`.
