@echo off
setlocal

echo ─────────────────────────────────────────────────────────
echo    INVENTROY - AUTOMATED LOCAL SETUP
echo ─────────────────────────────────────────────────────────
echo.

:: Check for Docker
docker --version >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Docker is not installed!
    echo Please install Docker Desktop from: https://www.docker.com/products/docker-desktop
    echo After installation, restart this script.
    pause
    exit /b 1
)

:: Check for .env
if not exist "backend\.env" (
    echo [INFO] Creating .env from template...
    copy "backend\.env.example" "backend\.env" >nul
    echo [SUCCESS] backend/.env created.
)

:: Start the stack
echo [INFO] Starting PostgreSQL and Backend via Docker...
docker compose up -d

echo.
echo ─────────────────────────────────────────────────────────
echo [SUCCESS] System is starting up!
echo.
echo - PostgreSQL: localhost:5432
echo - Backend API: http://localhost:3000
echo - Scanner PWA: Available on your network
echo.
echo Check logs with: docker compose logs -f
echo ─────────────────────────────────────────────────────────
pause
