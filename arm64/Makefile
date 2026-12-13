# innertube-asm ARM64 builds. Core = hand-written AArch64 asm (.s).
CORE = data.s str.s formats.s hls.s sha1.s api.s ytm.s ffi.s
LINUX_CC ?= aarch64-linux-gnu-gcc
CFLAGS = -O2 -s

all: linux

linux: innertube-asm-aarch64 libinnertube-aarch64.so

innertube-asm-aarch64: $(CORE) main.s http_curl.s
	$(LINUX_CC) $(CFLAGS) $(CORE) stdio_init.s main.s http_curl.s -o $@ -lcurl

libinnertube-aarch64.so: $(CORE) http_curl.s
	$(LINUX_CC) $(CFLAGS) -shared -fPIC -Wl,-Bsymbolic $(CORE) stdio_init.s http_curl.s -o $@ -lcurl

# Android arm64 (Termux): needs NDK clang; libcurl dlopen'ed at runtime
# (pkg install curl in Termux). Set NDK_CLANG to aarch64-linux-android24-clang.
android: innertube-asm-android-arm64
innertube-asm-android-arm64: $(CORE) main.s http_curl.s http_curl_dlopen.s
	$(NDK_CLANG) $(CFLAGS) $(CORE) stdio_init.s main.s http_curl.s http_curl_dlopen.s -o $@ -ldl

# Windows ARM64: clang + lld-link, KERNEL32-only, WinHTTP via LoadLibrary.
WIN_CLANG ?= clang
windows: innertube-asm-arm64.exe innertube-arm64.dll
kernel32-arm64.lib: kernel32.def
	llvm-dlltool -m arm64 -d kernel32.def -l $@
WIN_CORE_OBJ = data.obj str.obj formats.obj hls.obj sha1.obj api.obj ytm.obj ffi.obj win32_runtime.obj http_winhttp.obj
innertube-asm-arm64.exe: $(CORE) main.s win32_runtime.s http_winhttp.s kernel32-arm64.lib
	for f in $(CORE) main.s win32_runtime.s http_winhttp.s; do $(WIN_CLANG) --target=aarch64-pc-windows-msvc -c $$f -o $${f%.s}.obj || exit 1; done
	lld-link /machine:arm64 /subsystem:console /entry:mainCRTStartup /out:$@ $(WIN_CORE_OBJ) main.obj kernel32-arm64.lib
innertube-arm64.dll: $(CORE) win32_runtime.s http_winhttp.s kernel32-arm64.lib innertube.def
	for f in $(CORE) win32_runtime.s http_winhttp.s dll_main_stub.s; do $(WIN_CLANG) --target=aarch64-pc-windows-msvc -c $$f -o $${f%.s}.obj || exit 1; done
	lld-link /machine:arm64 /dll /entry:DllMain /def:innertube.def /out:$@ $(WIN_CORE_OBJ) dll_main_stub.obj kernel32-arm64.lib

clean:
	rm -f *.obj innertube-asm-aarch64 libinnertube-aarch64.so innertube-asm-android-arm64 innertube-asm-arm64.exe innertube-arm64.dll kernel32-arm64.lib
