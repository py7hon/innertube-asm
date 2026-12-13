@echo off
rem Build innertube-asm.exe with Visual Studio's linker (no CRT).
rem Run from "x64 Native Tools Command Prompt for VS", NASM also in PATH.
nasm -f win64 innertube-win.asm -o innertube-win.obj || exit /b 1
link innertube-win.obj /OUT:innertube-asm.exe /SUBSYSTEM:CONSOLE /MACHINE:X64 ^
  /ENTRY:main /NODEFAULTLIB kernel32.lib || exit /b 1
echo Built innertube-asm.exe
