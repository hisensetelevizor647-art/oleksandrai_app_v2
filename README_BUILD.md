# OleksandrAi Android Build Instructions

## GitHub Workflow Setup

1. **Push to GitHub** - The workflow will automatically build APK on push
2. **Download artifact** - Get APK from GitHub Actions artifacts
3. **Update site** - Place APK in oleksandrai_update_site/apks/

## Local Build Instructions

### Windows:
```bash
build.bat
```

### Mac/Linux:
```bash
chmod +x build.sh
./build.sh
```

## Manual Build Commands

```bash
# Install dependencies
flutter pub get

# Build APK
flutter build apk --release

# Find APK location
# Windows: build\app\outputs\flutter-apk\
# Mac/Linux: build/app/outputs/flutter-apk/

# Get SHA256 (Windows)
certutil -hashfile build\app\outputs\flutter-apk\*.apk SHA256

# Get SHA256 (Mac/Linux)
sha256sum build/app/outputs/flutter-apk/*.apk
```

## Version Indexing

Current version: `1.2.0+26051402`

To update version:
1. Change in `pubspec.yaml`: `version: X.Y.Z+VERSIONCODE`
2. Update `oleksandrai_update_site/version_data.txt`
3. Build and test APK
4. Deploy to site

## Output Location

After build, APK will be in:
- **Windows**: `build\app\outputs\flutter-apk\app-release.apk`
- **Mac/Linux**: `build/app/outputs/flutter-apk/app-release.apk`

## GitHub Workflow Features

- ✅ Automatic build on push to main
- ✅ APK as downloadable artifact
- ✅ SHA256 hash for integrity
- ✅ Build info metadata
- ✅ 30-day artifact retention

## Site Update Process

1. Build new APK
2. Copy to `oleksandrai_update_site/apks/oleksandrai_app_v2_X.Y.Z.apk`
3. Update `oleksandrai_update_site/version_data.txt`
4. Deploy to Netlify