@echo off
python gen-win.py --nocrt || exit /b 1
nasm -f win64 innertube-win.asm -o innertube-win.obj || exit /b 1
link /NOLOGO innertube-win.obj /OUT:innertube-asm.exe /SUBSYSTEM:CONSOLE /MACHINE:X64 /ENTRY:main /NODEFAULTLIB kernel32.lib || exit /b 1
link /NOLOGO innertube-win.obj /OUT:innertube.dll /DLL /SUBSYSTEM:WINDOWS /MACHINE:X64 /ENTRY:DllMain /EXPORT:it_pick_audio /EXPORT:it_pick_video /NODEFAULTLIB kernel32.lib || exit /b 1
del /q innertube-win.obj innertube.exp innertube.lib >nul 2>&1
echo Built innertube-asm.exe and innertube.dll
