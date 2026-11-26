@echo off
rem One-step start for STARS on Windows.
rem
rem Double-click this file, or run it from this folder:   start.bat
rem
rem The first time it: makes .env, starts Oracle in Docker, waits until Oracle is ready,
rem installs the packages, builds the database, and opens the app.
rem After that it only starts Oracle and the app. Your data stays.
setlocal
cd /d "%~dp0"

rem 1. Check the tools.
where docker >nul 2>nul || (echo Stopped: Docker is not installed. Install Docker Desktop, open it, then run this again. & pause & exit /b 1)
where node >nul 2>nul || (echo Stopped: Node.js is not installed. Install the LTS version from https://nodejs.org, then run this again. & pause & exit /b 1)
docker info >nul 2>nul || (echo Stopped: Docker is not running. Open Docker Desktop, wait until it says running, then run this again. & pause & exit /b 1)

rem 2. Settings file. The example passwords are fine on your own laptop.
if not exist .env (
  echo.
  echo ==^> Making your settings file ^(.env^)
  copy .env.example .env >nul
)
set PORT=3001
for /f "tokens=2 delims==" %%a in ('findstr /b "PORT=" .env') do set PORT=%%a

rem 3. Start Oracle and wait until it is healthy.
echo.
echo ==^> Starting Oracle in Docker (the first time downloads about 10 GB, please wait)
docker compose up -d || (echo Stopped: docker compose failed. See the message above. & pause & exit /b 1)
echo Waiting for Oracle to be ready. This takes 2 to 5 minutes...
:wait
set STATUS=
for /f %%s in ('docker inspect -f "{{.State.Health.Status}}" stars-oracle 2^>nul') do set STATUS=%%s
if not "%STATUS%"=="healthy" (
  timeout /t 10 /nobreak >nul
  goto wait
)
echo Oracle is ready.

rem 4. Packages.
if not exist node_modules (
  echo.
  echo ==^> Installing the app's packages
  call npm install || (echo Stopped: npm install failed. & pause & exit /b 1)
)

rem 5. Build the database, only the first time.
if not exist .stars-db-ready (
  echo.
  echo ==^> Building the STARS database ^(first time only^)
  call npm run setup-db || (echo Stopped: setup-db failed. See the message above. & pause & exit /b 1)
  echo done> .stars-db-ready
)

rem 6. Open the browser a few seconds after the app starts, then run the app.
echo.
echo ==^> Starting STARS at http://localhost:%PORT%  (press Ctrl+C to stop)
start "" /b cmd /c "timeout /t 5 /nobreak >nul & start http://localhost:%PORT%"
call npm start
pause
