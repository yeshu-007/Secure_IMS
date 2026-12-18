@echo off
setlocal
echo This signs out ALL local AWS CLI SSO profiles. It does not remove cloud resources.
choice /c YN /m "Sign out now"
if not "%errorlevel%"=="1" exit /b 0
aws sso logout
set "result=%errorlevel%"
if "%result%"=="0" echo AWS CLI SSO signed out.
pause
exit /b %result%
