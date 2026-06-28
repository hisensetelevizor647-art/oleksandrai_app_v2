Write-Host "Building OleksandrAi Android APK..." -ForegroundColor Cyan

flutter build apk --release

$apkPath = Get-ChildItem -Path "build\app\outputs\flutter-apk" -Filter "*.apk" -ErrorAction SilentlyContinue | Select-Object -First 1

if ($apkPath) {
    Write-Host "APK Location: $($apkPath.FullName)" -ForegroundColor Yellow
    $sha256 = (Get-FileHash -Path $apkPath.FullName -Algorithm SHA256).Hash
    Write-Host "SHA256: $sha256" -ForegroundColor Green
} else {
    Write-Host "APK not found" -ForegroundColor Red
}