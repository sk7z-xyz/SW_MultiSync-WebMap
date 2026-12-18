@echo off
rem Product tests for WebMap: the screen test (test_webmap_gui) and the server/screen version check
rem (test_plugin_versions) on build\plugins\webmap.dll. Builds first. Exit 0 only if every step passes.
setlocal
set "ROOT=%~dp0"
set "OUT=%ROOT%build\tests"
set "DLL=%ROOT%build\plugins\webmap.dll"
set "VS=C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools"
if not exist "%VS%\VC\Auxiliary\Build\vcvars64.bat" set "VS=C:\Program Files\Microsoft Visual Studio\2022\Community"
if not exist "%VS%\VC\Auxiliary\Build\vcvars64.bat" for /f "usebackq delims=" %%I in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VS=%%I"
if not exist "%VS%\VC\Auxiliary\Build\vcvars64.bat" (echo MSVC x64 not found. Edit VS in test.bat & exit /b 1)
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 (echo vcvars64 failed & exit /b 1)

call "%ROOT%build.bat"
if errorlevel 1 (echo build.bat failed & exit /b 1)

if not exist "%OUT%\obj" mkdir "%OUT%\obj"
set "CL_OPT=/nologo /std:c++17 /O2 /EHsc /W3 /utf-8 /D_CRT_SECURE_NO_WARNINGS"
set "INC=/I "%ROOT%vendor\multisync" /I "%ROOT%src" /I "%ROOT%src\include""
set "FAIL=0"

echo === test_webmap_gui (screen) ===
cl %CL_OPT% /DSWPLUGIN_BUILD_DLL /DSWPLUGIN_GUI_BUILD_DLL %INC% /c /Fo:"%OUT%\obj\webmap_gui_screen.obj" "%ROOT%src\webmap_gui.cpp"
if errorlevel 1 (echo compile failed: webmap_gui.cpp & exit /b 1)
cl %CL_OPT% %INC% /Fo:"%OUT%\obj\test_webmap_gui.obj" /Fe:"%OUT%\test_webmap_gui.exe" "%ROOT%tests\test_webmap_gui.cpp" "%OUT%\obj\webmap_gui_screen.obj" /link user32.lib gdi32.lib comctl32.lib
if errorlevel 1 (echo compile failed: test_webmap_gui.cpp & exit /b 1)
"%OUT%\test_webmap_gui.exe" > "%OUT%\test_webmap_gui.txt" 2>&1
set "RC=%errorlevel%"
type "%OUT%\test_webmap_gui.txt"
findstr /c:"RESULT: ok" "%OUT%\test_webmap_gui.txt" >nul || set "RC=1"
if not "%RC%"=="0" (echo FAIL: test_webmap_gui & set /a FAIL+=1)

echo === test_plugin_versions (server and screen version) ===
cl %CL_OPT% %INC% /Fo:"%OUT%\obj\test_plugin_versions.obj" /Fe:"%OUT%\test_plugin_versions.exe" "%ROOT%tests\test_plugin_versions.cpp"
if errorlevel 1 (echo compile failed: test_plugin_versions.cpp & exit /b 1)
"%OUT%\test_plugin_versions.exe" "%DLL%" > "%OUT%\test_plugin_versions.txt" 2>&1
set "RC=%errorlevel%"
type "%OUT%\test_plugin_versions.txt"
findstr /c:"RESULT: ok" "%OUT%\test_plugin_versions.txt" >nul || set "RC=1"
if not "%RC%"=="0" (echo FAIL: test_plugin_versions & set /a FAIL+=1)

if not "%FAIL%"=="0" (echo === test.bat: %FAIL% steps failed & exit /b 1)
echo === test.bat: all steps passed ===
exit /b 0
