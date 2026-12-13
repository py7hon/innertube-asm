@echo off
setlocal enabledelayedexpansion

set "NASM=nasm"
where nasm >nul 2>&1
if not %errorlevel%==0 (
    if exist "%LOCALAPPDATA%\bin\NASM\nasm.exe" (
        set "NASM=%LOCALAPPDATA%\bin\NASM\nasm.exe"
    ) else (
        echo nasm not found in PATH or %LOCALAPPDATA%\bin\NASM
        exit /b 1
    )
)

set "MSVC_LINK="
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if exist "%VSWHERE%" (
    for /f "delims=" %%p in ('"%VSWHERE%" -latest -products * -find VC\Tools\MSVC\*\bin\Hostx64\x64\link.exe 2^>nul') do set "MSVC_LINK=%%p"
)

set "KLIB="
for /d %%d in ("C:\Program Files (x86)\Windows Kits\10\Lib\10.*") do (
    if exist "%%d\um\x64\kernel32.lib" set "KLIB=%%d\um\x64"
)

if defined MSVC_LINK if defined KLIB (
    python gen-win.py --nocrt || exit /b 1
    "%NASM%" -f win64 innertube-win.asm -o innertube-win.o || exit /b 1
    "!MSVC_LINK!" /NOLOGO innertube-win.o /OUT:innertube-asm.exe /ENTRY:main /NODEFAULTLIB /SUBSYSTEM:CONSOLE /LIBPATH:"!KLIB!" kernel32.lib || exit /b 1
    "!MSVC_LINK!" /NOLOGO innertube-win.o /OUT:innertube.dll /DLL /ENTRY:DllMain /EXPORT:it_pick_audio /EXPORT:it_pick_video /NODEFAULTLIB /SUBSYSTEM:WINDOWS /LIBPATH:"!KLIB!" kernel32.lib || exit /b 1
    del /q innertube-win.o innertube.exp innertube.lib >nul 2>&1
    echo Built innertube-asm.exe and innertube.dll (CRT-free)
    exit /b 0
)

where gcc >nul 2>&1
if %errorlevel%==0 (
    set "GEN_FLAG="
    gcc -dM -E -x c nul 2>nul | findstr /c:"#define _UCRT" >nul 2>&1
    if !errorlevel!==0 set "GEN_FLAG=--msvc"
    python gen-win.py !GEN_FLAG! || exit /b 1
    "%NASM%" -f win64 innertube-win.asm -o innertube-win.o || exit /b 1
    gcc innertube-win.o -o innertube-asm.exe -lwinhttp || exit /b 1
    del /q innertube-win.o >nul 2>&1
    echo Built innertube-asm.exe (MinGW)
    exit /b 0
)

echo Neither MSVC link.exe + Windows SDK nor MinGW gcc found.
exit /b 1
