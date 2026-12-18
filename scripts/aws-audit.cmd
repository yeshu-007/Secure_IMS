@echo off
setlocal
pushd "%~dp0.." || exit /b 1
set "phase="
if /i "%~1"=="before" set "phase=before"
if /i "%~1"=="after" set "phase=after"
if /i "%~1"=="--validate" set "phase=--validate"
if "%~1"=="" (
  choice /c BA /m "B for baseline or A after actual AWS changes"
  if errorlevel 2 (set "phase=after") else (set "phase=before")
)
if not defined phase (
  echo Usage: aws-audit.cmd before OR aws-audit.cmd after
  popd
  exit /b 2
)
python scripts\audit-aws.py %phase%
set "result=%errorlevel%"
if not "%result%"=="0" echo Audit incomplete. Check the messages above.
popd
if "%~1"=="" pause
exit /b %result%
