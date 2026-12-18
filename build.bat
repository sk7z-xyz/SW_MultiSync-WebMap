@echo off
rem Builds build\plugins\webmap.dll from this checkout. Needs MSVC x64 (BuildTools 18 or Community 2022).
setlocal
set "ROOT=%~dp0"
set "OUT=%ROOT%build"
set "VS=C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools"
if not exist "%VS%\VC\Auxiliary\Build\vcvars64.bat" set "VS=C:\Program Files\Microsoft Visual Studio\2022\Community"
if not exist "%VS%\VC\Auxiliary\Build\vcvars64.bat" for /f "usebackq delims=" %%I in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VS=%%I"
if not exist "%VS%\VC\Auxiliary\Build\vcvars64.bat" (echo MSVC x64 not found. Edit VS in build.bat to point at vcvars64.bat & exit /b 1)
rem vcvars64 tries vswhere.exe first; hide that noise.
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 (echo vcvars64 failed & exit /b 1)

if not exist "%OUT%\plugins" mkdir "%OUT%\plugins"
if not exist "%OUT%\obj" mkdir "%OUT%\obj"
rem Remove an older DLL first, so a failed build cannot leave a stale plugins\webmap.dll behind.
if exist "%OUT%\plugins\webmap.dll" del /q "%OUT%\plugins\webmap.dll"

echo === plugins\webmap.dll ===
cl /nologo /std:c++17 /O2 /LD /EHsc /W3 /utf-8 /D_CRT_SECURE_NO_WARNINGS /DSWPLUGIN_BUILD_DLL /DSWPLUGIN_GUI_BUILD_DLL ^
   /I "%ROOT%vendor\multisync" /I "%ROOT%src" /I "%ROOT%src\include" ^
   /Fe:"%OUT%\plugins\webmap.dll" /Fo:"%OUT%\obj\\" ^
   "%ROOT%src\webmap.cpp" "%ROOT%src\webmap_gui.cpp" ^
   /link /IMPLIB:"%OUT%\obj\webmap.lib" kernel32.lib user32.lib gdi32.lib comctl32.lib ole32.lib
if errorlevel 1 (echo build failed & exit /b 1)

echo === done: %OUT%\plugins\webmap.dll ===
exit /b 0
