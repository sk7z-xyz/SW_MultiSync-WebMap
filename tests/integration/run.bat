@echo off
rem Compatibility run (WebMap against the SW_MultiSync core). Builds test_addon from this checkout's WebMap sources
rem with the core headers (CORE_ROOT\src), builds the core's test_relay18, then runs the 19 baseline cases over the
rem reference captures and compares each --dump with plugin_baseline.sha256.
rem
rem Usage:  set CORE_ROOT=D:\IdeaProjects\SW_MultiSync_int
rem         set CAPTURE_DIR=D:\...\captures
rem         tests\integration\run.bat OUT_DIR        (OUT_DIR must not exist yet)
rem
rem The three addon_001* cases need the 2026-12-13 001227 capture, which is not in the reference set: they are
rem reported as SKIP. Any other missing capture is a FAIL. Exit 0 only if every case ran with exit 0, the 16 hashes
rem match, and no config file was written.
setlocal EnableExtensions
set "ROOT=%~dp0..\..\"
for %%I in ("%ROOT%") do set "ROOT=%%~fI\"

if "%CORE_ROOT%"=="" (echo CORE_ROOT is not set. Set it to the SW_MultiSync checkout, e.g. D:\IdeaProjects\SW_MultiSync_int & exit /b 2)
if not exist "%CORE_ROOT%\src\hook\relay18.h" (echo CORE_ROOT has no src\hook\relay18.h: %CORE_ROOT% & exit /b 2)
if not exist "%CORE_ROOT%\tools\rectest\test_relay18.cpp" (echo CORE_ROOT has no tools\rectest\test_relay18.cpp: %CORE_ROOT% & exit /b 2)
if "%CAPTURE_DIR%"=="" (echo CAPTURE_DIR is not set. Set it to the folder with the reference .swcap files & exit /b 2)
if not exist "%CAPTURE_DIR%\" (echo CAPTURE_DIR not found: %CAPTURE_DIR% & exit /b 2)
if "%~1"=="" (echo usage: run.bat OUT_DIR  ^(a folder that does not exist yet^) & exit /b 2)
set "OUT=%~f1"
if exist "%OUT%" (echo OUT_DIR already exists, give a new folder: %OUT% & exit /b 2)
set "CAP=%CAPTURE_DIR%"
set "CORE=%CORE_ROOT%"
set "FAIL=0"

mkdir "%OUT%" || exit /b 2
mkdir "%OUT%\obj" || exit /b 2
mkdir "%OUT%\dump" || exit /b 2
mkdir "%OUT%\work" || exit /b 2
set "STATUS=%OUT%\status.txt"
type nul > "%STATUS%"

set "VS=C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools"
if not exist "%VS%\VC\Auxiliary\Build\vcvars64.bat" set "VS=C:\Program Files\Microsoft Visual Studio\2022\Community"
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 (echo vcvars64 failed & exit /b 1)
set "CL_OPT=/nologo /std:c++17 /O2 /EHsc /W3 /utf-8 /D_CRT_SECURE_NO_WARNINGS"

echo === build test_addon (WebMap sources of this checkout, core headers) ===
cl %CL_OPT% /DSWPLUGIN_BUILD_DLL /DSWPLUGIN_GUI_BUILD_DLL /I "%CORE%\src\pluginapi" /I "%CORE%\src\common" /I "%CORE%\src\hook" /I "%ROOT%src" /I "%ROOT%src\include" /c /Fo:"%OUT%\obj\\" "%ROOT%src\webmap.cpp" "%ROOT%src\webmap_gui.cpp"
if errorlevel 1 (echo FAIL: compile of WebMap sources & exit /b 1)
cl %CL_OPT% /I "%CORE%\src\pluginapi" /I "%CORE%\src\common" /I "%CORE%\src\hook" /I "%ROOT%src" /I "%ROOT%src\include" /Fo:"%OUT%\obj\\" /Fe:"%OUT%\test_addon.exe" "%ROOT%tests\integration\test_addon.cpp" "%OUT%\obj\webmap.obj" "%OUT%\obj\webmap_gui.obj" /link kernel32.lib user32.lib gdi32.lib comctl32.lib ole32.lib advapi32.lib ws2_32.lib
if errorlevel 1 (echo FAIL: build of test_addon & exit /b 1)

echo === build test_relay18 (core) ===
cl %CL_OPT% /Fo:"%OUT%\obj\\" /Fe:"%OUT%\test_relay18.exe" "%CORE%\tools\rectest\test_relay18.cpp"
if errorlevel 1 (echo FAIL: build of test_relay18 & exit /b 1)

pushd "%OUT%\work"
echo === cases ===
call :addon addon_211 session_20261213_211258_679 ""
call :addon addon_202 session_20261213_202807 ""
call :addon addon_001 session_20261213_001227_459 ""
call :addon addon_001_corrupt session_20261213_001227_459 "--corrupt"
call :addon addon_001_fl1 session_20261213_001227_459 "--fl1"
call :addon addon_211_off session_20261213_211258_679 "--off-at 210000"
call :addon addon_202_off session_20261213_202807 "--off-at 100000"
call :addon addon_211_stop session_20261213_211258_679 "--stop-at 210000"
call :addon addon_202_stop session_20261213_202807 "--stop-at 100000"
call :addon addon_211_badquat session_20261213_211258_679 "--badquat"
call :addon addon_211_other0 session_20261213_211258_679 "--other0"
call :relay 211258_679 session_20261213_211258_679
call :relay 202807 session_20261213_202807
call :relay 120251 session_20261210_120251
call :relay 225156 session_20261212_225156
popd

rem Nothing may write a config file: every case used a --ini-dir folder that does not exist.
set "INI="
for /f "delims=" %%F in ('dir /s /b "%OUT%\*.ini" 2^>nul') do set "INI=%%F"
if defined INI (echo FAIL: a config file was written: %INI% & set /a FAIL+=1)

echo === baseline hashes ===
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0check_baseline.ps1" -Baseline "%~dp0plugin_baseline.sha256" -DumpDir "%OUT%\dump"
set "CMP=%errorlevel%"
if not "%CMP%"=="0" (echo FAIL: baseline comparison, exit %CMP% & set /a FAIL+=1)

if not "%FAIL%"=="0" (echo === run.bat: %FAIL% failures. Results in %OUT% & exit /b 1)
echo === run.bat: all 16 compared cases match, 3 skipped ===
exit /b 0


rem ---- one test_addon case: %1 name, %2 capture base name, %3 extra arguments (quoted, may be empty)
:addon
set "NAME=%~1"
if "%NAME:~0,9%"=="addon_001" (echo SKIP %NAME%: capture not in the reference set & echo %NAME% skipped>> "%STATUS%" & exit /b 0)
set "CAPF=%CAP%\%~2.swcap"
if not exist "%CAPF%" (echo FAIL %NAME%: capture missing: %CAPF% & echo %NAME% missing>> "%STATUS%" & set /a FAIL+=1 & exit /b 0)
echo --- %NAME%
"%OUT%\test_addon.exe" "%CAPF%" --ini-dir "%OUT%\cfg_%NAME%" %~3 --dump "%OUT%\dump\%NAME%.dump" > "%OUT%\dump\%NAME%.txt" 2>&1
set "RC=%errorlevel%"
type "%OUT%\dump\%NAME%.txt"
(echo %NAME% exit=%RC%)>> "%STATUS%"
if not "%RC%"=="0" (echo FAIL %NAME%: exit %RC% & set /a FAIL+=1)
exit /b 0

rem ---- one test_relay18 case: %1 label (on, off), %2 capture base name
:relay
set "CAPF=%CAP%\%~2.swcap"
if not exist "%CAPF%" (echo FAIL relay_%~1: capture missing: %CAPF% & set /a FAIL+=1 & exit /b 0)
echo --- relay_%~1_on
"%OUT%\test_relay18.exe" "%CAPF%" --dump "%OUT%\dump\relay_%~1_on.dump" > "%OUT%\dump\relay_%~1_on.txt" 2>&1
set "RC=%errorlevel%"
type "%OUT%\dump\relay_%~1_on.txt"
(echo relay_%~1_on exit=%RC%)>> "%STATUS%"
if not "%RC%"=="0" (echo FAIL relay_%~1_on: exit %RC% & set /a FAIL+=1)
echo --- relay_%~1_off
"%OUT%\test_relay18.exe" "%CAPF%" --off --dump "%OUT%\dump\relay_%~1_off.dump" > "%OUT%\dump\relay_%~1_off.txt" 2>&1
set "RC=%errorlevel%"
type "%OUT%\dump\relay_%~1_off.txt"
(echo relay_%~1_off exit=%RC%)>> "%STATUS%"
if not "%RC%"=="0" (echo FAIL relay_%~1_off: exit %RC% & set /a FAIL+=1)
exit /b 0
