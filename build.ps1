# OleksandrAi Android Build Script for PowerShell
# This script builds the APK and provides SHA256 for integrity checking

Write-Host "🔨 Building OleksandrAi Android APK..." -ForegroundColor Cyan
Write-Host ""

# Check if Flutter is installed
$flutterPath = Get-Command flutter -ErrorAction SilentlyContinue
if (-not $flutterPath) {
    Write-Host "Flutter not found. Please install Flutter first." -ForegroundColor Yellow
    exit 1
}

Write-Host "Flutter version:" -ForegroundColor Blue
flutter --version
Write-Host ""

# Get dependencies
Write-Host "Installing dependencies..." -ForegroundColor Blue
flutter pub get
Write-Host ""

# Build APK
Write-Host "Building APK in release mode..." -ForegroundColor Blue
flutter build apk --release
Write-Host ""

# Find the APK
$apkPath = Get-ChildItem -Path "build\app\outputs\flutter-apk" -Filter "*.apk" | Select-Object -First 1

if (-not $apkPath) {
    Write-Host "APK build failed or not found" -ForegroundColor Yellow
    exit 1
}

$apkName = $apkPath.Name
$apkSize = "{0:N2} KB" -f ($apkPath.Length / 1KB)

# Create output directory
$outputDir = "build_output"
if (-not (Test-Path $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir | Out-Null
}

# Copy APK to output directory
Copy-Item $apkPath.FullName -Destination "$outputDir\$apkName"

# Get SHA256
$sha256 = (Get-FileHash -Path "$outputDir\$apkName" -Algorithm SHA256).Hash

# Generate build info
$buildInfo = @"
OleksandrAi Android APK Build Information
=============================================

APK Name: $apkName
Size: $apkSize
SHA256: $sha256
Build Date: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss UTC")
Platform: Android
Mode: Release

File Location: $outputDir\$apkName

SHA256 Verification:
Get-FileHash -Path "$apkName" -Algorithm SHA256
"@

$buildInfoFile = "$outputDir\build_info.txt"
$buildInfo | Out-File -FilePath $buildInfoFile -Encoding UTF8

Write-Host "✅ Build completed successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "📦 Build Information:"
Write-Host "   APK: $apkName"
Write-Host "   Size: $apkSize"
Write-Host "   SHA256: $sha256"
Write-Host "   Location: $outputDir\$apkName"
Write-Host ""
Write-Host "📋 Build info saved to: $outputDir\build_info.txt"
Write-Host ""
Write-Host "🔍 To verify APK integrity:"
Write-Host "   Get-FileHash -Path ""$outputDir\$apkName"" -Algorithm SHA256"
Write-Host ""