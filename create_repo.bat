@echo off
set TOKEN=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
set REPO_NAME=oleksandrai_app_v2
set REPO_DESC=OleksandrAi Android application v2 with AI assistant, voice mode, and multi-language support

echo 🚀 Creating GitHub repository...

REM Get username using curl
curl -s -H "Authorization: token %TOKEN%" https://api.github.com/user > user_info.json
for /f "tokens=2 delims=," %%a in ('findstr "login" user_info.json') do set USERNAME=%%a
set USERNAME=%USERNAME:"=%
set USERNAME=%USERNAME:,=%
echo 👤 Username: %USERNAME%

REM Create repository
curl -X POST -H "Authorization: token %TOKEN%" -H "Accept: application/vnd.github.v3+json" https://api.github.com/user/repos -d "{\"name\":\"%REPO_NAME%\",\"description\":\"%REPO_DESC%\",\"private\":false,\"auto_init\":false}"

echo.
echo 📤 Pushing code to GitHub...

REM Set remote
git remote set-url origin https://%USERNAME%:%TOKEN%@github.com/%USERNAME%/%REPO_NAME%.git

REM Add and commit
git add .
git commit -m "Initial commit: OleksandrAi Android v2 - AI assistant with voice mode, multi-language support, and modern UI"

REM Push
git branch -M main
git push -u origin main

echo ✅ Code pushed successfully!
echo 🎯 GitHub Actions will start building APK automatically
echo 🔗 Repository: https://github.com/%USERNAME%/%REPO_NAME%
echo 🔗 Actions: https://github.com/%USERNAME%/%REPO_NAME%/actions

del user_info.json