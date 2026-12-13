@echo off
rem Windows ARM64 build: needs clang + lld-link + llvm-dlltool (LLVM for Windows ARM64)
rem https://github.com/llvm/llvm-project/releases (LLVM-*-win64.exe or woa64)
set CORE=data.s str.s formats.s hls.s sha1.s api.s ytm.s ffi.s
llvm-dlltool -m arm64 -d kernel32.def -l kernel32-arm64.lib
clang --target=aarch64-pc-windows-msvc -c %CORE% main.s win32_runtime.s http_winhttp.s
lld-link /machine:arm64 /subsystem:console /entry:mainCRTStartup /out:innertube-asm.exe data.obj str.obj formats.obj hls.obj sha1.obj api.obj ytm.obj ffi.obj main.obj win32_runtime.obj http_winhttp.obj kernel32-arm64.lib
lld-link /machine:arm64 /dll /entry:DllMain /def:innertube.def /out:innertube.dll data.obj str.obj formats.obj hls.obj sha1.obj api.obj ytm.obj ffi.obj win32_runtime.obj http_winhttp.obj kernel32-arm64.lib
