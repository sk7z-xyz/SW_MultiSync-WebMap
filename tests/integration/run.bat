@echo off
rem Compatibility run (WebMap against the SW_MultiSync core). Builds test_addon from this checkout's WebMap sources
rem with the core headers (CORE_ROOT\src), builds the core's test_relay18, then runs the 19 baseline cases over the
rem reference captures and compares each --dump with plugin_baseline.sha256. It also builds the core's swhook.dll
rem (CORE_ROOT\src\hook\dllmain.cpp) and this checkout's plugins\webmap.dll (build.bat), and runs the WebMap settings
rem checks W1-W5 (test_webmap_config.cpp) against them in case folders under OUT_DIR\webmap.
rem
rem Usage:  set CORE_ROOT=D:\IdeaProjects\SW_MultiSync_int
rem         set CAPTURE_DIR=D:\...\captures
rem         tests\integration\run.bat OUT_DIR        (OUT_DIR must not exist yet)
rem
rem The three addon_001* cases need the 2026-12-13 001227 capture, which is not in the reference set: they are
rem reported as SKIP. Any other missing capture is a FAIL. Exit 0 only if every case ran with exit 0, the 16 hashes
rem match, no config file was written, and the WebMap checks W1-W5 pass.
setlocal EnableExtensions
set "ROOT=%~dp0..\..\"
for %%I in ("%ROOT%") do set "ROOT=%%~fI\"

if "%CORE_ROOT%"=="" (echo CORE_ROOT is not set. Set it to the SW_MultiSync checkout, e.g. D:\IdeaProjects\SW_MultiSync_int & exit /b 2)
if not exist "%CORE_ROOT%\src\hook\relay18.h" (echo CORE_ROOT has no src\hook\relay18.h: %CORE_ROOT% & exit /b 2)
if not exist "%CORE_ROOT%\tools\rectest\test_relay18.cpp" (echo CORE_ROOT has no tools\rectest\test_relay18.cpp: %CORE_ROOT% & exit /b 2)
if not exist "%CORE_ROOT%\src\hook\dllmain.cpp" (echo CORE_ROOT has no src\hook\dllmain.cpp: %CORE_ROOT% & exit /b 2)
if "%CAPTURE_DIR%"=="" (echo CAPTURE_DIR is not set. Set it to the folder with the reference .swcap files & exit /b 2)
if not exist "%CAPTURE_DIR%\" (echo CAPTURE_DIR not found: %CAPTURE_DIR% & exit /b 2)
if "%~1"=="" (echo usage: run.bat OUT_DIR  ^(a folder that does not exist yet^) & exit /b 2)
set "OUT=%~f1"
if exist "%OUT%" (echo OUT_DIR already exists, give a new folder: %OUT% & exit /b 2)
set "CAP=%CAPTURE_DIR%"
set "CORE=%CORE_ROOT%"

rem The shipped webmap.dll (build.bat) is compiled with vendor\multisync, while the checks below compile against
rem CORE_ROOT\src. Both must be the same headers, so compare git blob IDs (they ignore CRLF in a working tree).
call :same_blob src/pluginapi/swplugin.h vendor/multisync/swplugin.h || goto :drift
call :same_blob src/pluginapi/swplugin_gui.h vendor/multisync/swplugin_gui.h || goto :drift
call :same_blob src/common/json.h vendor/multisync/json.h || goto :drift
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

echo === build swhook.dll (core hook, into OUT_DIR only) ===
cl %CL_OPT% /c /Fo:"%OUT%\obj\core_dllmain.obj" "%CORE%\src\hook\dllmain.cpp"
set "RC=%errorlevel%"
if %RC% neq 0 (echo FAIL: compile of core dllmain.cpp & exit /b 1)
link /NOLOGO /DLL /OUT:"%OUT%\swhook.dll" /IMPLIB:"%OUT%\obj\swhook.lib" "%OUT%\obj\core_dllmain.obj" kernel32.lib user32.lib ws2_32.lib ole32.lib
set "RC=%errorlevel%"
if %RC% neq 0 (echo FAIL: link of swhook.dll & exit /b 1)

echo === build test_webmap_config (WebMap settings checks) ===
cl %CL_OPT% /I "%CORE%\src\common" /Fo:"%OUT%\obj\\" /Fe:"%OUT%\test_webmap_config.exe" "%ROOT%tests\integration\test_webmap_config.cpp" /link ws2_32.lib
set "RC=%errorlevel%"
if %RC% neq 0 (echo FAIL: build of test_webmap_config & exit /b 1)

echo === build plugins\webmap.dll (build.bat of this checkout) ===
call "%ROOT%build.bat"
set "RC=%errorlevel%"
if %RC% neq 0 (echo FAIL: build.bat & exit /b 1)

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

echo === WebMap settings checks W1-W5 (core swhook.dll, plugins\webmap.dll of this checkout) ===
mkdir "%OUT%\webmap" || exit /b 2
call :webmap legacy 28431
call :webmap drone_zero 28432

echo === baseline hashes ===
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0check_baseline.ps1" -Baseline "%~dp0plugin_baseline.sha256" -DumpDir "%OUT%\dump"
set "CMP=%errorlevel%"
if not "%CMP%"=="0" (echo FAIL: baseline comparison, exit %CMP% & set /a FAIL+=1)

if not "%FAIL%"=="0" (echo === run.bat: %FAIL% failures. Results in %OUT% & exit /b 1)
echo === run.bat: all 16 compared cases match, 3 skipped, WebMap checks W1-W5 ok ===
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

rem ---- one WebMap settings case: %1 legacy or drone_zero, %2 IPC port (28400-28499)
:webmap
set "WC=%OUT%\webmap\%~1"
mkdir "%WC%\plugins"
set "RC=%errorlevel%"
if %RC% neq 0 (echo FAIL webmap_%~1: cannot create %WC% & set /a FAIL+=1 & exit /b 0)
copy /y "%OUT%\swhook.dll" "%WC%\swhook.dll" >nul
copy /y "%ROOT%build\plugins\webmap.dll" "%WC%\plugins\webmap.dll" >nul
>"%WC%\swhook.ini" echo ipcPort=%~2
>>"%WC%\swhook.ini" echo pluginsEnabled=1
>>"%WC%\swhook.ini" echo capture=0
>>"%WC%\swhook.ini" echo log=0
if "%~1"=="legacy" (
>>"%WC%\swhook.ini" echo addonTank=1
>>"%WC%\swhook.ini" echo [mod.webmap]
>>"%WC%\swhook.ini" echo addonTank=1
)
echo --- webmap_%~1
pushd "%WC%"
"%OUT%\test_webmap_config.exe" "%WC%\swhook.dll" %~2 %~1 "%WC%\swhook.ini" > "%OUT%\webmap\%~1.txt" 2>&1
set "RC=%errorlevel%"
popd
type "%OUT%\webmap\%~1.txt"
(echo webmap_%~1 exit=%RC%)>> "%STATUS%"
if %RC% neq 0 (echo FAIL webmap_%~1: exit %RC% & set /a FAIL+=1)
findstr /c:"RESULT: ok" "%OUT%\webmap\%~1.txt" >nul
set "RC=%errorlevel%"
if %RC% neq 0 (echo FAIL webmap_%~1: no RESULT: ok line & set /a FAIL+=1)
exit /b 0

:drift
echo FAIL: vendor\multisync does not match CORE_ROOT\src (git blob IDs differ, or git failed). Update the copies and SOURCE.md first.
exit /b 1

rem ROOT ends with a backslash, so "%ROOT%." keeps git -C from reading \" as an escaped quote.
rem ---- %1 = path in CORE_ROOT, %2 = path in this repository. Exit code 0 when both git blob IDs are equal.
:same_blob
set "HA="
set "HB="
for /f "usebackq delims=" %%H in (`git -C "%CORE%" hash-object --path="%~1" "%CORE%\%~1" 2^>nul`) do set "HA=%%H"
for /f "usebackq delims=" %%H in (`git -C "%ROOT%." hash-object --path="%~2" "%ROOT%%~2" 2^>nul`) do set "HB=%%H"
if "%HA%"=="" exit /b 1
if "%HA%"=="%HB%" exit /b 0
echo   %~1: CORE %HA% / vendor %HB%
exit /b 1
