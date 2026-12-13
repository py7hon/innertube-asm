@echo off
setlocal enabledelayedexpansion

set "NASM=nasm"
where nasm >nul 2>&1 || (
    if exist "%LOCALAPPDATA%\bin\NASM\nasm.exe" (
        set "NASM=%LOCALAPPDATA%\bin\NASM\nasm.exe"
    ) else (
        echo nasm not found in PATH or %LOCALAPPDATA%\bin\NASM
        exit /b 1
    )
)

where gcc >nul 2>&1
if %errorlevel%==0 (
    python gen-win.py --nocrt || exit /b 1
    "%NASM%" -f win64 innertube-win.asm -o innertube-win.o || exit /b 1
    gcc -nostdlib -s -Wl,-e,main innertube-win.o -o innertube-asm.exe -lkernel32 || exit /b 1
    gcc -nostdlib -s -shared -Wl,-e,DllMain innertube-win.o innertube.def -o innertube.dll -lkernel32 || exit /b 1
    del /q innertube-win.o >nul 2>&1
    echo Built innertube-asm.exe and innertube.dll (MinGW, CRT-free)
    exit /b 0
)

set "LINK="
set "KLIB="
for /f "delims=" %%p in ('dir /b /s "C:\Program Files\Microsoft Visual Studio\*\VC\Tools\MSVC\*\bin\Hostx64\x64\link.exe" 2^>nul') do set "LINK=%%p"
for /f "delims=" %%p in ('dir /b /s /ad "C:\Program Files (x86)\Windows Kits\10\Lib\10.*\um\x64" 2^>nul') do set "KLIB=%%p"

if defined LINK if defined KLIB (
    python gen-win.py --nocrt || exit /b 1
    "%NASM%" -f win64 innertube-win.asm -o innertube-win.o || exit /b 1
    "!LINK!" /NOLOGO innertube-win.o /OUT:innertube-asm.exe /ENTRY:main /NODEFAULTLIB /SUBSYSTEM:CONSOLE /LIBPATH:"!KLIB!" kernel32.lib || exit /b 1
    "!LINK!" /NOLOGO innertube-win.o /OUT:innertube.dll /DLL /ENTRY:DllMain /EXPORT:it_call /EXPORT:it_pick_audio /EXPORT:it_pick_video /NODEFAULTLIB /SUBSYSTEM:WINDOWS /LIBPATH:"!KLIB!" kernel32.lib || exit /b 1
    del /q innertube-win.o innertube.exp innertube.lib >nul 2>&1
    echo Built innertube-asm.exe and innertube.dll (CRT-free)
    exit /b 0
)

echo Neither MinGW gcc nor MSVC link.exe + Windows SDK found.
exit /b 1
