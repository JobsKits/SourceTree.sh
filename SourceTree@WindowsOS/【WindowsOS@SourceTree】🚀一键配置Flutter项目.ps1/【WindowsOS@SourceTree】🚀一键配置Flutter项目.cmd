@echo off
setlocal DisableDelayedExpansion
set "JOBS_ENGINE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%JOBS_ENGINE%" goto missing
if not exist "%~dpn0.ps1" goto missing
"%JOBS_ENGINE%" -NoLogo -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dpn0.ps1" %*
set "JOBS_EXIT=%ERRORLEVEL%"
goto done
:missing
>&2 echo Windows PowerShell or the setup launcher is missing.
set "JOBS_EXIT=1"
:done
if "%~1"=="" if not "%JOBS_EXIT%"=="0" pause
exit /b %JOBS_EXIT%
