@echo off
setlocal
pushd "%~dp0.." || exit /b 1
python scripts\run-docker-comparison.py --validate
if errorlevel 1 goto fail
if /i "%~1"=="--validate" goto done
docker info --format "{{.ServerVersion}}"
if errorlevel 1 (
  echo Open Docker Desktop and wait for the Linux engine. Run docker info in your own terminal.
  goto fail
)
python scripts\run-docker-comparison.py
if errorlevel 1 goto fail
echo Review findings under security-reports\before and security-reports\after.
:done
popd
if "%~1"=="" pause
exit /b 0
:fail
echo Checks incomplete. Review the errors above and any docker\rerun-exit-codes.json reports.
popd
if "%~1"=="" pause
exit /b 1
