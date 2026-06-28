@echo off
REM OleksandrAi Android Build Script for Windows
REM This script builds the APK and provides SHA256 for integrity checking

echo 🔨 Building OleksandrAi Android APK...
echo.

REM Check if Flutter is installed
where flutter >nul 2>nul
if %errorlevel% neq 0 (
    echo [31mFlutter not found. Please install Flutter first.[0m
    exit /b 1
)

echo [34mFlutter version:[0m
flutter --version
echo.

REM Get dependencies
echo [34mInstalling dependencies...[0m
flutter pub get
echo.

REM Build APK
echo [34mBuilding APK in release mode...[0m
flutter build apk --release
echo.

REM Find the APK (Windows equivalent)
for /f "delims=" %%i in ('dir /s /b build\app\outputs\flutter-apk\*.apk 2^>nul') do set APK_PATH=%%i

if "%APK_PATH%"=="" (
    echo [33mAPK build failed or not found[0m
    exit /b 1
)

for %%f in ("%APK_PATH%") do set APK_NAME=%%~nxf
for %%A in ("%APK_PATH%") do set APK_SIZE=%%~zA

REM Create output directory
set OUTPUT_DIR=build_output
if not exist "%OUTPUT_DIR%" mkdir "%OUTPUT_DIR%"

REM Copy APK to output directory
copy "%APK_PATH%" "%OUTPUT_DIR%\" >nul

REM Generate build info
echo OleksandrAi Android APK Build Information > "%OUTPUT_DIR%\build_info.txt"
echo ============================================= >> "%OUTPUT_DIR%\build_info.txt"
echo. >> "%OUTPUT_DIR%\build_info.txt"
echo APK Name: %APK_NAME% >> "%OUTPUT_DIR%\build_info.txt"
echo Size: %APK_SIZE% bytes >> "%OUTPUT_DIR%\build_info.txt"
echo Build Date: %date% %time% >> "%OUTPUT_DIR%\build_info.txt"
echo Platform: Android >> "%OUTPUT_DIR%\build_info.txt"
echo Mode: Release >> "%OUTPUT_DIR%\build_info.txt"
echo. >> "%OUTPUT_DIR%\build_info.txt"
echo File Location: %OUTPUT_DIR%\%APK_NAME% >> "%OUTPUT_DIR%\build_info.txt"
echo. >> "%OUTPUT_DIR%\build_info.txt"
echo SHA256 Verification: >> "%OUTPUT_DIR%\build_info.txt"
echo Run: certutil -hashfile "%APK_NAME%" SHA256 >> "%OUTPUT_DIR%\build_info.txt"

echo [32m✅ Build completed successfully![0m
echo.
echo 📦 Build Information:
echo    APK: %APK_NAME%
echo    Size: %APK_SIZE% bytes
echo    Location: %OUTPUT_DIR%\%APK_NAME%
echo.
echo 📋 Build info saved to: %OUTPUT_DIR%\build_info.txt
echo.
echo 🔍 To verify APK integrity:
echo    certutil -hashfile "%OUTPUT_DIR%\%APK_NAME%" SHA256
echo.